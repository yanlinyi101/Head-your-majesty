"""Split, fit and bind the bald eagle in Blender. Run from the project root."""

from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector


ROOT = Path.cwd()
LIBRARY = ROOT / "art-library/characters/bald-eagle/source"
CHARACTERS = ROOT / "assets/characters"


def cap_material(name, color):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = 0.9
    return material


def split_part(name, bone, cuts, fit, cap, shoulder=None):
    bm = welded.copy()
    for point, normal in cuts:
        bmesh.ops.bisect_plane(
            bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
            dist=0.00001, plane_co=point, plane_no=normal, clear_outer=True,
        )
    for face in bmesh.ops.holes_fill(bm, edges=[edge for edge in bm.edges if edge.is_boundary])["faces"]:
        face.material_index = 1
    for vertex in bm.verts:
        vertex.co = fit(vertex.co)
    if shoulder is not None:
        # A rounded wooden joint covers the sleeve seat as the wing swings up.
        joint = bmesh.ops.create_uvsphere(
            bm, u_segments=16, v_segments=10, radius=1.0,
            matrix=Matrix.Translation(shoulder + Vector((0, 0.03, 0)))
            @ Matrix.Diagonal((0.17, 0.145, 0.15, 1.0)),
        )
        for vertex in joint["verts"]:
            for face in vertex.link_faces:
                face.material_index = 1
                face.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    mesh = bpy.data.meshes.new(name)
    mesh.materials.append(feathers)
    mesh.materials.append(cap)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    group = obj.vertex_groups.new(name=bone)
    group.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    modifier = obj.modifiers.new("Puppet rig", "ARMATURE")
    modifier.object = rig
    mesh.calc_loop_triangles()
    print(f"{name}: {len(mesh.loop_triangles)} triangles -> {bone}", flush=True)


def fit_head(v):
    height = (v.z - 0.58) * 2.55
    # Tuck the cut under the collar, leaving the face and tuft at full width.
    taper = 0.72 + min(1.0, max(0.0, height / 0.38)) * 0.28
    return (v.x * 2.42 * taper, (v.y - 0.015) * 2.25 * taper + 0.08, 0.53 + height)


def fit_wing(v, sign, bone):
    return bone + Vector(((v.x - sign * 0.182) * 1.90, v.y * 1.38 + 0.025, (v.z - 0.52) * 1.50))


def fit_foot(v, sign, bone):
    z = -1.0 + min(v.z, 0.065) * 1.65 + max(0.0, v.z - 0.065) * 6.05
    # Splay the feet under the hips while keeping the talons short and broad.
    splay = max(0.0, 1.0 - v.z / 0.18) * 0.12 * sign
    return (bone.x + (v.x - sign * 0.127) * 1.65 + splay, bone.y + v.y * 1.56, z)


def fit_hips(v):
    # Tuck the upper edge under the back hem without flattening the tail.
    tuck = min(1.0, max(0.0, (v.z - 0.25) / 0.15))
    depth = 2.12 - (0.42 * tuck if v.y > -0.30 else 0.0)
    return (v.x * (1.89 - 0.23 * tuck), v.y * depth + 0.07, (v.z - 0.112) * 2.03 - 0.67)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(CHARACTERS / "blue-golden-cat.glb"))
rig, = [obj for obj in bpy.data.objects if obj.type == "ARMATURE"]
for obj in list(bpy.data.objects):
    if obj != rig:
        bpy.data.objects.remove(obj, do_unlink=True)
rig.name = "EagleRig"
bpy.data.orphans_purge(do_recursive=True)

bpy.ops.import_scene.gltf(filepath=str(LIBRARY / "bald-eagle.glb"))
original, = [obj for obj in bpy.context.selected_objects if obj.type == "MESH"]
feathers = original.data.materials[0]
shader = next(node for node in feathers.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
for name, value in [("Metallic", 0.0), ("Roughness", 0.78)]:
    socket = shader.inputs[name]
    for link in list(socket.links):
        feathers.node_tree.links.remove(link)
    socket.default_value = value
for image in bpy.data.images:
    if max(image.size) > 2048:
        image.scale(2048, 2048)
        image.pack()

welded = bmesh.new()
welded.from_mesh(original.data)
# The source faces -Y in Blender. The cat and tunic face +Y.
orientation = Matrix.Diagonal((-1, -1, 1, 1)) @ original.matrix_world
bmesh.ops.transform(welded, matrix=orientation, verts=list(welded.verts))
bmesh.ops.remove_doubles(welded, verts=list(welded.verts), dist=0.00002)
welded.to_mesh(original.data)
welded.free()

bpy.context.view_layer.objects.active = original
decimate = original.modifiers.new("Playtest geometry", "DECIMATE")
decimate.ratio = 110000 / len(original.data.polygons)
bpy.ops.object.modifier_apply(modifier=decimate.name)
welded = bmesh.new()
welded.from_mesh(original.data)

ivory = cap_material("Ivory wood at neck seam", (0.72, 0.64, 0.53))
charcoal = cap_material("Charcoal wood at feather seams", (0.044, 0.039, 0.039))
split_part("Eagle_Head", "Head", [((0, 0, 0.58), (0, 0, -1))], fit_head, ivory)
for sign, side in [(-1, "L"), (1, "R")]:
    shoulder = rig.matrix_world @ rig.data.bones[f"Fore.{side}"].head_local
    split_part(f"Eagle_Front_{side}", f"Fore.{side}", [
        ((sign * 0.222, 0, 0.43), (-sign, 0, -0.12)),
        ((0, 0, 0.615), (0, 0, 1)),
    ], lambda v: fit_wing(v, sign, shoulder), charcoal, shoulder=shoulder)
    hip = rig.matrix_world @ rig.data.bones[f"Hind.{side}"].head_local
    split_part(f"Eagle_Hind_{side}", f"Hind.{side}", [
        ((0, 0, 0), (-sign, 0, 0)),
        ((0, 0, 0.18), (0, 0, 1)),
        ((sign * 0.242, 0, 0), (sign, 0, 0)),
    ], lambda v: fit_foot(v, sign, hip), charcoal)

split_part("EagleLowerBody", "Torso", [
    ((0, 0, 0.112), (0, 0, -1)),
    ((0, 0, 0.36), (0, 0.20, 1)),
    ((-0.245, 0, 0), (-1, 0, 0)),
    ((0.245, 0, 0), (1, 0, 0)),
], fit_hips, charcoal)
welded.free()
bpy.data.objects.remove(original, do_unlink=True)
bpy.data.orphans_purge(do_recursive=True)

bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
rig.show_in_front = True
bpy.ops.export_scene.gltf(filepath=str(CHARACTERS / "bald-eagle.glb"), export_format="GLB")
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(LIBRARY / "bald-eagle-fit.blend"))
