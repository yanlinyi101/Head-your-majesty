"""Run in Blender from the project root to rebuild the jester fit."""

from math import atan2, cos, hypot, radians, sin, tau
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector


ROOT = Path.cwd()
CAT = ROOT / "assets/characters/blue-golden-cat.glb"
RAW_CAT = ROOT / "art-library/characters/blue-golden-cat/source/blue-golden-cat.glb"
JESTER = ROOT / "art-library/characters/jester-tunic/source/jester-tunic.glb"
OUTPUT = ROOT / "assets/characters/jester-tunic.glb"
BLEND = ROOT / "art-library/characters/jester-tunic/source/jester-fit.blend"


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def build_neck_joint(tunic):
    # Follow the existing pleated collar, which dips towards the two front buttons.
    center_y = 0.0975
    count = 96
    rim = []
    for i in range(count):
        angle = tau * i / count
        samples = []
        for step in range(48, 90):
            radius = step * 0.004
            start = Vector((radius * cos(angle), center_y + radius * sin(angle), 0.8))
            hit, point, _, _ = tunic.ray_cast(start, Vector((0, 0, -1)))
            if hit:
                samples.append((point.z, radius))
        rim.append(max(samples))

    vertices, faces, materials = [], [], []
    for i in range(count):
        a = tau * i / count
        z, r = (sum(rim[j % count][k] for j in range(i - 2, i + 3)) / 5 for k in (0, 1))
        # The rounded outer lip overlaps the old cut. The recessed seat and the
        # bevelled solid tenon share its inner edge, forming one opaque surface.
        profile = [(r + 0.023, r + 0.023, 0.48)]
        profile += [(r + dr, r + dr, z + dz) for dr, dz in [
            (0.032, -0.006), (0.025, 0.013), (0.012, 0.024),
            (-0.004, 0.025), (-0.017, 0.016), (-0.023, 0.004), (-0.023, -0.013),
        ]]
        profile += [(r * 0.76, r * 0.76, (z - 0.018 + 0.552) / 2),
                    (0.158, 0.121, 0.553), (0.155, 0.118, 0.558),
                    (0.153, 0.116, 0.570), (0.153, 0.116, 0.645),
                    (0.150, 0.113, 0.655), (0.139, 0.102, 0.666), (0.133, 0.096, 0.668)]
        vertices.extend((rx * cos(a), center_y + ry * sin(a), height) for rx, ry, height in profile)
    rings = len(profile)
    for i in range(count):
        p, q = i * rings, ((i + 1) % count) * rings
        for row in range(rings - 1):
            faces.append((p + row, q + row, q + row + 1, p + row + 1))
            materials.append(0 if row < 7 else 1 if row < 10 else 2)
    faces.append(tuple(i * rings + rings - 1 for i in range(count)))
    materials.append(2)
    faces.append(tuple(i * rings for i in reversed(range(count))))
    materials.append(1)
    mesh = bpy.data.meshes.new("Bound collar and tenon")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    joint = bpy.data.objects.new("JesterNeckJoint", mesh)
    bpy.context.collection.objects.link(joint)
    joint.parent = tunic
    for name, color in [("Bound flax linen", (0.62, 0.43, 0.25)),
                        ("Recessed walnut seat", (0.14, 0.064, 0.029)),
                        ("Beech tenon", (1, 1, 1))]:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        shader = mat.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = (*color, 1)
        shader.inputs["Roughness"].default_value = 0.82
        mesh.materials.append(mat)
    def pack_color_map(mat, name, rgb):
        height, width = rgb.shape[:2]
        pixels = np.ones((height, width, 4), dtype=np.float32)
        pixels[:, :, :3] = rgb
        image = bpy.data.images.new(name, width=width, height=height, alpha=False)
        image.pixels.foreach_set(pixels.ravel())
        image.pack()
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.image = image
        mat.node_tree.links.new(texture.outputs["Color"], mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])

    y, x = np.mgrid[0:192, 0:192] / 192
    grain = np.sin(tau * (10 * y + 0.30 * np.sin(tau * x) + 0.13 * np.cos(tau * (x + y))))
    streaks = 0.93 + 0.06 * grain - 0.07 * np.maximum(grain, 0) ** 8
    pack_color_map(mesh.materials[2], "Turned beech grain", streaks[:, :, None] * [0.78, 0.57, 0.36])
    weave = 0.96 + 0.025 * np.sin(tau * 12 * x) * np.cos(tau * 15 * y)
    needle = np.exp(-((y - 0.54 - 0.025 * np.sin(tau * x)) / 0.045) ** 2)
    stitch = np.clip((np.cos(tau * x) + 0.35) * 2.0, 0, 1)
    linen = weave[:, :, None] * [0.81, 0.68, 0.51]
    linen += (needle * (0.24 * stitch - 0.10))[:, :, None]
    pack_color_map(mesh.materials[0], "Linen weave and running stitch", linen)
    uv = mesh.uv_layers.new(name="NeckUV")
    for face, material_id in zip(mesh.polygons, materials):
        face.material_index = material_id
        face.use_smooth = len(face.vertices) == 4
        for loop_id in face.loop_indices:
            vertex = mesh.loops[loop_id].vertex_index
            if material_id == 0:
                segment, row = divmod(vertex, rings)
                if segment == 0 and face.index // (rings - 1) == count - 1:
                    segment = count
                uv.data[loop_id].uv = (segment * 32 / count, row / 7)
            else:
                v = mesh.vertices[vertex].co
                uv.data[loop_id].uv = (0.5 + 2 * v.x, 0.5 + 2.2 * (v.y - center_y) + 0.7 * (v.z - 0.66))
    return joint


def smooth(low, high, value):
    t = max(0.0, min(1.0, (value - low) / (high - low)))
    return t * t * (3.0 - 2.0 * t)


# Blender world coordinates, from the centre of the rump to the painted tip.
TAIL = [Vector((0, y, z)) for y, z in [
    (-0.32, -0.44), (-0.54, -0.42), (-0.77, -0.31),
    (-0.98, -0.10), (-1.04, 0.13), (-1.03, 0.36),
]]
TAIL_BONES = [f"Tail{i + 1}" for i in range(len(TAIL) - 1)]
# Cross-sections perpendicular to this diagonal run from the rump to the tip.
TAIL_CENTERS = [((a.z - a.y) + (b.z - b.y)) * 0.5 for a, b in zip(TAIL, TAIL[1:])]


def add_tail(rig):
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    bones = rig.data.edit_bones
    for bone in list(bones):
        if bone.name not in ("Torso", "Hind.L", "Hind.R"):
            bones.remove(bone)
    local = rig.matrix_world.inverted()
    for i, name in enumerate(TAIL_BONES):
        bone = bones.new(name)
        bone.head, bone.tail = local @ TAIL[i], local @ TAIL[i + 1]
        bone.parent = bones[TAIL_BONES[i - 1] if i else "Torso"]
        bone.use_connect = i > 0
    bpy.ops.object.mode_set(mode="OBJECT")


def fit_lower_body(obj, rig):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    # Keep the complete curved tail above the waist, including its original tip.
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > 0.50], context="VERTS")
    def clearance(v):
        return 0.22 * smooth(0.19, 0.25, v.x) * smooth(0.10, 0.16, v.y)
    for v in bm.verts:
        v.co.z -= clearance(v.co)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.000004)
    cut = bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                                 plane_co=(0, 0, 0.29), plane_no=(0, 0, 1), clear_outer=True)
    bmesh.ops.holes_fill(bm, edges=[e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge) and e.is_boundary])
    for v in bm.verts:
        v.co.z += clearance(v.co)
    bm.to_mesh(obj.data)
    bm.free()
    activate(obj)
    decimate = obj.modifiers.new("Lower body detail", "DECIMATE")
    decimate.ratio = min(1.0, 48000 / len(obj.data.polygons))
    bpy.ops.object.modifier_apply(modifier=decimate.name)

    # Cut through the two separate upper thighs while they still share a single
    # surface. Coincident rim vertices inherit the same normals and skin weights.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    cut_height = 0.117
    bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                           dist=1e-7, plane_co=(0, 0, cut_height), plane_no=(0, 0, 1))
    bm.to_mesh(obj.data)
    bm.free()
    mesh = obj.data
    material = mesh.materials[0]
    names = ["CatLowerBody", "CatPawL", "CatPawR"]
    for name in names[1:]:
        mesh.materials.append(material.copy())
    slot_materials = list(mesh.materials)
    for face in mesh.polygons:
        face.use_smooth = True
        if face.center.z < cut_height:
            face.material_index = 1 if face.center.x > -0.047 else 2
    groups = {name: obj.vertex_groups.new(name=name) for name in ["Torso", "Hind.L", "Hind.R", *TAIL_BONES]}
    for v in mesh.vertices:
        x, y, z = v.co
        x, y = x + 0.047, y + 0.042
        angle = atan2(x, y)
        radius = hypot(x, y)
        sweep = radians(52.5)
        angle -= sweep * (1 + cos(angle - sweep)) * 0.5 * smooth(0.10, 0.20, z) * smooth(-0.05, 0.14, y)
        v.co = (-2.58 * radius * sin(angle), 0.075 - 2.58 * radius * cos(angle), z * 2.84 - 1.0)
        v.co.x -= 0.035 * smooth(0.26, 0.52, -v.co.y)
        # Soft transitions start in the pelvis and reach full limb weight below the thigh.
        leg = (1 - smooth(0.075, 0.24, z)) * (1 - smooth(0.12, 0.25, y))
        left = smooth(-0.075, 0.075, x)
        tail = smooth(0.28, 0.56, -v.co.y) * smooth(0.075, 0.16, y)
        weights = {"Torso": (1 - leg) * (1 - tail),
                   "Hind.L": leg * left * (1 - tail), "Hind.R": leg * (1 - left) * (1 - tail)}
        if tail:
            height = v.co.z - v.co.y
            i = sum(height > c for c in TAIL_CENTERS[1:-1])
            fraction = smooth(TAIL_CENTERS[i], TAIL_CENTERS[i + 1], height)
            weights[TAIL_BONES[i]] = tail * (1 - fraction)
            weights[TAIL_BONES[i + 1]] = tail * fraction
        strongest = sorted(weights.items(), key=lambda item: -item[1])[:4]
        total = sum(weight for _, weight in strongest)
        for name, weight in strongest:
            if weight > 0.00001:
                groups[name].add([v.index], weight / total, "REPLACE")
    mesh.update()
    # Replace raw scan split normals after shaping. Preserve them across equipment cuts.
    mesh.normals_split_custom_set_from_vertices([v.normal.copy() for v in mesh.vertices])
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    obj.modifiers.new("Hips, paws and tail", "ARMATURE").object = rig
    activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = list(bpy.context.selected_objects)
    for part in parts:
        slot = part.data.polygons[0].material_index
        source = part.data.materials[slot]
        part.name = names[slot_materials.index(source)]
        part.data.materials[slot] = material
        if part.name in names[1:]:
            # Retract the cat paw into a rounded socket when an eagle leg is fitted.
            # Preserve the seam ring exactly in both shapes.
            part.shape_key_add(name="Basis")
            socket = part.shape_key_add(name="HipSocket")
            rim_z = cut_height * 2.84 - 1.0
            rim = [v.co for v in part.data.vertices if abs(v.co.z - rim_z) < 1e-5]
            center = sum(rim, Vector((0, 0, 0))) / len(rim)
            for v in socket.data:
                t = max(0.0, min(1.0, (rim_z - v.co.z) / (rim_z + 1.0)))
                taper = 1.0 - smooth(0, 1, t)
                v.co.x = center.x + (v.co.x - center.x) * taper
                v.co.y = center.y + (v.co.y - center.y) * taper
                v.co.z = rim_z - 0.10 * sin(t * 1.57)
    return parts


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(CAT))
rig, = [o for o in bpy.context.selected_objects if o.type == "ARMATURE"]
for obj in list(bpy.context.scene.objects):
    if obj != rig:
        bpy.data.objects.remove(obj, do_unlink=True)
rig.name = "CatLowerRig"
add_tail(rig)
bpy.data.orphans_purge(do_recursive=True)
bpy.ops.import_scene.gltf(filepath=str(RAW_CAT))
raw, = [o for o in bpy.context.selected_objects if o.type == "MESH"]
parts = fit_lower_body(raw, rig)

existing = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=str(JESTER))
tunic, = [obj for obj in set(bpy.data.objects) - existing if obj.type == "MESH"]
tunic.name = "JesterTunic"
activate(tunic)
decimate = tunic.modifiers.new("Playtest geometry", "DECIMATE")
decimate.ratio = 32000 / len(tunic.data.polygons)
bpy.ops.object.modifier_apply(modifier=decimate.name)
tunic.scale = (1.13, 1.04, 0.96)
tunic.location = Vector((0.0, 0.07, -0.27))
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for vertex in tunic.data.vertices:
    # Align the Tripo front with the cat's +Y forward axis in Blender.
    vertex.co.x = -vertex.co.x
    vertex.co.y = 0.14 - vertex.co.y
    hem = max(0.0, min(1.0, (0.12 - vertex.co.z) / 0.39))
    vertex.co.x *= 1.0 + 0.24 * hem
    vertex.co.y = 0.07 + (vertex.co.y - 0.07) * (1.0 + 0.38 * hem)

for image in bpy.data.images:
    width, height = image.size
    largest = max(width, height)
    if largest > 2048:
        image.scale(round(width * 2048 / largest), round(height * 2048 / largest))
        image.pack()

tunic.data.update()
bpy.context.view_layer.update()
neck_joint = build_neck_joint(tunic)
activate(tunic)
for obj in [neck_joint, rig, *parts]:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", use_selection=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(BLEND))
print("Jester fit:", [(obj.name, len(obj.data.polygons)) for obj in parts + [tunic]])
