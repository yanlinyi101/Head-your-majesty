"""Fit the approved split models to the gameplay skeleton. Run Blender -b -P this_file -- ram|crab|frog."""

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = Path.cwd()
SPECIES = sys.argv[-1]
SOURCE = ROOT / "art-library/characters" / SPECIES / "source"
ASSETS = ROOT / "assets/characters"
TITLE = SPECIES.capitalize()
# Source-space landmarks for the neck, shoulder, waist and the paired leg cut.
SETTINGS = {
    "ram": (0.536, (0.142, 0.018, 0.493), 0.367, 0.124),
    "frog": (0.564, (0.149, -0.013, 0.505), 0.357, 0.116),
    "crab": (0.489, (0.224, -0.026, 0.482), 0.30, 0.083),
}
neck, shoulder, waist, leg_cut = SETTINGS[SPECIES]
HAND = {
    "ram": (0.242, 0.060, 0.348),
    "frog": (0.261, 0.045, 0.380),
    "crab": (0.383, 0.159, 0.307),
}


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def mesh_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(paint)
    mesh.materials.append(joint)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def bind(obj, weights):
    groups = {}
    for v in obj.data.vertices:
        for name, amount in weights(v.co):
            if amount <= 0.000001:
                continue
            if name not in groups:
                groups[name] = obj.vertex_groups.new(name=name)
            groups[name].add([v.index], amount, "REPLACE")
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    obj.modifiers.new("Puppet skin", "ARMATURE").object = rig


def bisect(bm, height, clear_above=False):
    return bmesh.ops.bisect_plane(
        bm,
        geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
        dist=1e-7,
        plane_co=(0, 0, height),
        plane_no=(0, 0, 1),
        clear_outer=clear_above,
    )


def dome(bm, face, depth):
    # Replace the cut patch with overlapping curved geometry; keep the original outer loop and UVs.
    rim = list(face.verts)
    center = sum((v.co for v in rim), Vector()) / len(rim)
    normal = face.normal.normalized()
    bmesh.ops.delete(bm, geom=[face], context="FACES_ONLY")
    ring = rim
    for angle in (0.35, 0.72, 1.10):
        inner = [
            bm.verts.new(
                center
                + (v.co - center) * math.cos(angle)
                + normal * (depth * math.sin(angle))
            )
            for v in rim
        ]
        for i in range(len(rim)):
            surface = bm.faces.new((ring[i - 1], ring[i], inner[i], inner[i - 1]))
            surface.material_index = 1
            surface.smooth = True
        ring = inner
    tip = bm.verts.new(center + normal * depth)
    for i in range(len(rim)):
        face = bm.faces.new((ring[i - 1], ring[i], tip))
        face.material_index = 1
        face.smooth = True


def source_bmesh(role):
    obj = originals[role]
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(obj.matrix_world)
    bm.normal_update()
    return bm


def lower_xyz(p):
    x, y, z = p
    crab = SPECIES == "crab"
    width = 1.90 if crab else 2.44
    depth = 1.85 if crab else 2.26
    tuck = smooth(0.21 if crab else 0.26, waist, z)
    back = smooth(0.12, 0.20, -y) if SPECIES == "ram" else 0.0
    tail_drop = 0.32 * smooth(0.085, 0.16, -y) if SPECIES == "ram" else 0.0
    return Vector(
        (
            x * width * (1.0 - 0.28 * tuck),
            0.055 + y * depth * (1.0 - 0.32 * tuck) - 0.16 * back,
            -1.0 + z * (3.75 if crab else 2.91) - tail_drop,
        )
    )


def lower_weights(p):
    # Both sides of every equipment cut evaluate the same field on the welded surface.
    leg = 1.0 - smooth(-0.76, -0.22, p.z)
    if SPECIES == "ram":
        leg *= 1.0 - smooth(0.28, 0.48, -p.y)
    right = smooth(-0.12, 0.12, p.x)
    return [
        ("Torso", 1.0 - leg),
        ("Hind.L", leg * (1.0 - right)),
        ("Hind.R", leg * right),
    ]


def rounded_part(role, label, fit, weights, depth, shoulder_center=None):
    bm = source_bmesh(role)
    for face in list(bm.faces):
        if face.material_index == 1 and face.calc_area() > 0.00012:
            dome(bm, face, depth)
    for v in bm.verts:
        v.co = fit(v.co)
    fixed = []
    if shoulder_center is not None:
        # Fixed rounded wood under the entire cuff, including at full overhead reach.
        ball = bmesh.ops.create_uvsphere(
            bm,
            u_segments=32,
            v_segments=18,
            radius=1.0,
            matrix=Matrix.Translation(shoulder_center)
            @ Matrix.Diagonal((0.132, 0.155, 0.153, 1)),
        )
        bm.verts.index_update()
        fixed = [v.index for v in ball["verts"]]
        for v in ball["verts"]:
            for face in v.link_faces:
                face.material_index = 1
                face.smooth = True
    bm.normal_update()
    obj = mesh_object(TITLE + "_" + label, bm)
    bind(obj, weights)
    if fixed:
        for group in obj.vertex_groups:
            group.remove(fixed)
        torso = obj.vertex_groups.get("Torso") or obj.vertex_groups.new(name="Torso")
        torso.add(fixed, 1.0, "REPLACE")
    return obj


def build_lower():
    # Reconstruct the continuous skin before fitting and smoothing it, dropping the inspection caps.
    objects = []
    for role in ("Torso", "Hind.L", "Hind.R"):
        bm = source_bmesh(role)
        bmesh.ops.delete(
            bm, geom=[f for f in bm.faces if f.material_index == 1], context="FACES"
        )
        objects.append(mesh_object("lower-work", bm))
    activate(objects[0])
    for obj in objects:
        obj.select_set(True)
    bpy.ops.object.join()
    base = objects[0]
    bm = bmesh.new()
    bm.from_mesh(base.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-5)
    bisect(bm, waist, True)
    for face in bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])[
        "faces"
    ]:
        face.material_index = 1
    bisect(bm, leg_cut)
    ownership = bm.faces.layers.int.new("hind_side")
    for face in bm.faces:
        center = face.calc_center_median()
        if center.z < leg_cut - 1e-7:
            face[ownership] = -1 if center.x < 0 else 1
    for v in bm.verts:
        v.co = lower_xyz(v.co)
    # A separately equipped leg carries its own half of the hip. Only the
    # medial face needs a closure, leaving the visible outer thigh untouched.
    for side, sign in [("left", -1), ("right", 1)]:
        half = bm.copy()
        bmesh.ops.bisect_plane(
            half,
            geom=list(half.verts) + list(half.edges) + list(half.faces),
            dist=1e-7,
            plane_co=(sign * 0.013, 0, 0),
            plane_no=(sign, 0, 0),
            clear_inner=True,
        )
        caps = bmesh.ops.holes_fill(
            half, edges=[e for e in half.edges if e.is_boundary]
        )["faces"]
        half.normal_update()
        for face in caps:
            face.material_index = 1
            dome(half, face, 0.012)
        if SPECIES == "ram":
            for v in half.verts:
                v.co.y = max(v.co.y, -0.32) + min(0.0, v.co.y + 0.32) * 0.24
        solo = mesh_object(TITLE + "_solo_" + side, half)
        for f in solo.data.polygons:
            f.use_smooth = True
        bind(solo, lower_weights)
    bm.to_mesh(base.data)
    bm.free()
    mesh = base.data
    mesh.update()
    for f in mesh.polygons:
        f.use_smooth = True
    normals = [v.normal.copy() for v in mesh.vertices]
    mesh.normals_split_custom_set_from_vertices(normals)
    bind(base, lower_weights)
    # Separate only after assigning normals and weights. Shared rim positions survive limb stretch.
    activate(base)
    for side, sign in [("left", -1), ("right", 1)]:
        before = set(bpy.data.objects)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="FACE")
        bpy.ops.mesh.select_all(action="DESELECT")
        editable = bmesh.from_edit_mesh(mesh)
        ownership = editable.faces.layers.int["hind_side"]
        for face in editable.faces:
            if face[ownership] == sign:
                face.select_set(True)
        bmesh.update_edit_mesh(mesh)
        bpy.ops.mesh.separate(type="SELECTED")
        bpy.ops.object.mode_set(mode="OBJECT")
        (part,) = set(bpy.data.objects) - before
        part.name = TITLE + "_hind_" + side
        activate(base)
    base.name = TITLE + "_Pelvis"


bpy.ops.wm.open_mainfile(filepath=str(SOURCE / (SPECIES + "-split.blend")))
originals = {
    o.name.split("_", 1)[1]: o for o in bpy.context.scene.objects if o.type == "MESH"
}
paint = originals["Head"].data.materials[0]
joint = originals["Head"].data.materials[1]
joint.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = {
    "ram": (0.72, 0.41, 0.17, 1),
    "frog": (0.27, 0.36, 0.035, 1),
    "crab": (0.52, 0.10, 0.035, 1),
}[SPECIES]
shader = next(n for n in paint.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
for key, value in [("Metallic", 0.0), ("Roughness", 0.78)]:
    slot = shader.inputs[key]
    for link in list(slot.links):
        paint.node_tree.links.remove(link)
    slot.default_value = value
for image in bpy.data.images:
    if max(image.size) > 2048:
        image.scale(2048, 2048)
        image.pack()

bpy.ops.import_scene.gltf(filepath=str(ASSETS / "blue-golden-cat.glb"))
(rig,) = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
for o in list(bpy.context.scene.objects):
    if o != rig and o not in originals.values():
        bpy.data.objects.remove(o, do_unlink=True)
rig.name = TITLE + "Rig"
activate(rig)
bpy.ops.object.mode_set(mode="EDIT")
for sign, side in [(-1, "L"), (1, "R")]:
    start = Vector((sign * 0.49, 0.068, 0.375))
    end = Vector((sign * 0.701, 0.142, -0.052))
    for prefix, origin in [("Sleeve", start), ("Grip", end)]:
        b = rig.data.edit_bones.new(prefix + "." + side)
        b.head = rig.matrix_world.inverted() @ origin
        b.tail = rig.matrix_world.inverted() @ (
            origin + (end - start).normalized() * 0.22
        )
        b.parent = rig.data.edit_bones["Torso"]
bpy.ops.object.mode_set(mode="OBJECT")
head_scale = {"ram": 2.36, "frog": 2.53, "crab": 2.64}[SPECIES]
rounded_part(
    "Head",
    "Head",
    lambda p: Vector(
        (p.x * head_scale, 0.075 + p.y * head_scale, 0.545 + (p.z - neck) * head_scale)
    ),
    lambda p: [("Head", 1.0)],
    0.041,
)
for side, sign, bone_side in [("left", -1, "L"), ("right", 1, "R")]:
    bone = "Fore." + bone_side
    upper = "Sleeve." + bone_side
    hand = "Grip." + bone_side
    pivot = rig.matrix_world @ rig.data.bones[upper].head_local
    tip = rig.matrix_world @ rig.data.bones[hand].head_local
    landmark = Vector((sign * shoulder[0], shoulder[1], shoulder[2]))
    hx, hy, hz = HAND[SPECIES]
    raw_axis = Vector((sign * hx, hy, hz)) - landmark
    axis = (tip - pivot).normalized()
    rotate = raw_axis.normalized().rotation_difference(axis)
    scale = (tip - pivot).length / raw_axis.length

    def fit_arm(p):
        offset = rotate @ ((p - landmark) * scale)
        along = offset.dot(axis)
        radial = offset - axis * along
        # Tuck the original broad, slanted body cut inside the socket. The
        # textured wrist and distal hand retain the source proportions.
        shoulder_blend = 1.0 - smooth(0.035, 0.23, along)
        radius = 0.09 + (1.0 - shoulder_blend) * 0.12
        if radial.length > radius:
            radial *= 1.0 - shoulder_blend * (1.0 - radius / radial.length)
        if along < 0:
            along = max(-0.055, along * 0.24)
        return pivot + axis * along + radial

    def arm_weights(p):
        along = (p - pivot).dot(axis)
        distal = smooth(0.18, 0.32, along)
        return [(upper, 1.0 - distal), (hand, distal)]

    rounded_part(bone, "fore_" + side, fit_arm, arm_weights, 0.047, pivot)
build_lower()
for obj in originals.values():
    bpy.data.objects.remove(obj, do_unlink=True)
bpy.data.orphans_purge(do_recursive=True)
bpy.context.preferences.filepaths.save_version = 0
activate(rig)
bpy.ops.export_scene.gltf(
    filepath=str(ASSETS / (SPECIES + ".glb")),
    export_format="GLB",
    export_all_vertex_colors=False,
)
for obj in bpy.context.scene.objects:
    if "_solo_" in obj.name:
        obj.hide_set(True)
        obj.hide_render = True
bpy.ops.wm.save_as_mainfile(
    filepath=str(SOURCE / (SPECIES + "-fit.blend")), compress=True
)
