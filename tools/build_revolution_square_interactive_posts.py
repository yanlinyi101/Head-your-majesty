"""Build the small, reusable painted-wood interaction post for Revolution Square.

The source blend contains one editable post at the origin.  Godot places two
instances of the exported GLB so the shared column body can be reused without
duplicating mesh data in the art scene.
"""

from __future__ import annotations

import json
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-library" / "environment" / "revolution-square" / "source" / "revolution-square-interactive-post.blend"
V2_SOURCE = ROOT / "art-library" / "environment" / "revolution-square" / "source" / "revolution-square-v2.blend"
OUTPUT = ROOT / "assets" / "environment" / "revolution-square" / "props" / "interactive-post.glb"
MANIFEST = ROOT / "artifacts" / "revolution-square-interactive-post" / "manifest.json"


def material(name: str, color: tuple[float, float, float, float], roughness: float = 0.86):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    if shader is not None:
        shader.inputs["Base Color"].default_value = color
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Metallic"].default_value = 0.0
    return mat


def load_v2_materials() -> dict[str, bpy.types.Material]:
    names = [
        "Wood_PaintedWarm", "Wood_DarkEdges", "Wood_LightTrim", "Trim_OldGold",
        "Cloth_Navy", "Cloth_Ivory", "Cloth_RevolutionRed",
    ]
    loaded: dict[str, bpy.types.Material] = {}
    if not V2_SOURCE.is_file():
        return loaded
    with bpy.data.libraries.load(str(V2_SOURCE), link=False) as (data_from, data_to):
        data_to.materials = [name for name in names if name in data_from.materials]
    for mat in data_to.materials:
        if mat is not None:
            loaded[mat.name] = mat
    return loaded


def link_to(obj: bpy.types.Object, collection: bpy.types.Collection, parent: bpy.types.Object):
    for old in list(obj.users_collection):
        old.objects.unlink(obj)
    collection.objects.link(obj)
    obj.parent = parent
    return obj


def painted_cube(
    name: str,
    location: tuple[float, float, float],
    size: tuple[float, float, float],
    mat: bpy.types.Material,
    collection: bpy.types.Collection,
    parent: bpy.types.Object,
    bevel: float,
) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cube_add(location=location)
    obj = link_to(bpy.context.object, collection, parent)
    obj.name = name
    obj.scale = (size[0] * 0.5, size[1] * 0.5, size[2] * 0.5)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    if bevel > 0.0:
        modifier = obj.modifiers.new("Rounded painted edge", "BEVEL")
        modifier.width = bevel
        modifier.segments = 3
        modifier.limit_method = "ANGLE"
    return obj


def make_post() -> dict[str, object]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.length_unit = "METERS"
    scene["asset_role"] = "revolution-square-interactive-post"
    scene["asset_note"] = "Editable matte painted wood post; upper sign and lower tricolor flag share the shaft."

    collection = bpy.data.collections.new("INTERACTIVE_POST")
    scene.collection.children.link(collection)
    root = bpy.data.objects.new("InteractivePost", None)
    root.empty_display_type = "PLAIN_AXES"
    root.empty_display_size = 0.35
    root["asset_role"] = "shared interaction post"
    root["mesh_reuse"] = "Godot instances reuse this GLB mesh and materials"
    collection.objects.link(root)

    column_root = bpy.data.objects.new("Column", None)
    column_root.empty_display_type = "PLAIN_AXES"
    collection.objects.link(column_root)
    column_root.parent = root
    sign_root = bpy.data.objects.new("Sign", None)
    sign_root.empty_display_type = "PLAIN_AXES"
    collection.objects.link(sign_root)
    sign_root.parent = root
    flag_root = bpy.data.objects.new("Flag", None)
    flag_root.empty_display_type = "PLAIN_AXES"
    collection.objects.link(flag_root)
    flag_root.parent = root

    reused = load_v2_materials()
    wood = reused.get("Wood_PaintedWarm") or material("RevolutionSquare_MattePaintedWood", (0.58, 0.24, 0.08, 1.0))
    wood_dark = reused.get("Wood_DarkEdges") or material("RevolutionSquare_PaintedWoodDark", (0.27, 0.075, 0.025, 1.0))
    sign_cream = reused.get("Wood_LightTrim") or material("RevolutionSquare_SignCream", (0.91, 0.78, 0.53, 1.0))
    navy = reused.get("Cloth_Navy") or material("RevolutionSquare_FlagNavy", (0.04, 0.15, 0.36, 1.0))
    ivory = reused.get("Cloth_Ivory") or material("RevolutionSquare_FlagIvory", (0.94, 0.85, 0.66, 1.0))
    red = reused.get("Cloth_RevolutionRed") or material("RevolutionSquare_FlagRed", (0.70, 0.08, 0.055, 1.0))
    gold = reused.get("Trim_OldGold") or material("RevolutionSquare_SignGold", (0.82, 0.46, 0.08, 1.0))

    # The broad shaft and the narrower foot make the post read as a soft toy
    # prop while leaving a clean, flat surface for the hook ray.
    painted_cube("InteractivePost_Foot", (0.0, 0.0, 0.28), (0.56, 0.56, 0.56), wood_dark, collection, column_root, 0.10)
    painted_cube("InteractivePost_FootCap", (0.0, 0.0, 0.58), (0.52, 0.52, 0.14), wood, collection, column_root, 0.06)
    painted_cube("InteractivePost_Shaft", (0.0, 0.0, 1.58), (0.72, 0.72, 2.02), wood, collection, column_root, 0.10)
    painted_cube("InteractivePost_ShaftInset", (0.0, -0.373, 1.62), (0.42, 0.035, 1.55), wood_dark, collection, column_root, 0.025)
    painted_cube("InteractivePost_Cap", (0.0, 0.0, 2.62), (0.86, 0.86, 0.18), wood_dark, collection, column_root, 0.07)

    # A compact board is mounted on the same shaft.  The three inset blocks
    # keep it readable at play distance without introducing text dependencies.
    painted_cube("InteractivePost_SignBoard", (0.0, -0.02, 2.98), (1.30, 0.16, 0.52), sign_cream, collection, sign_root, 0.06)
    painted_cube("InteractivePost_SignTrim", (0.0, -0.115, 3.00), (1.04, 0.025, 0.06), red, collection, sign_root, 0.015)
    painted_cube("InteractivePost_SignMarkNavy", (-0.26, -0.125, 3.01), (0.16, 0.025, 0.16), navy, collection, sign_root, 0.02)
    painted_cube("InteractivePost_SignMarkGold", (0.0, -0.125, 3.01), (0.16, 0.025, 0.16), gold, collection, sign_root, 0.02)
    painted_cube("InteractivePost_SignMarkRed", (0.26, -0.125, 3.01), (0.16, 0.025, 0.16), red, collection, sign_root, 0.02)
    painted_cube("InteractivePost_SignBracket", (0.0, 0.0, 2.72), (0.16, 0.22, 0.28), wood_dark, collection, sign_root, 0.035)

    # Short horizontal tricolor flag attached to the same post, below the sign.
    painted_cube("InteractivePost_FlagArm", (0.48, -0.02, 1.72), (0.76, 0.10, 0.10), wood_dark, collection, flag_root, 0.03)
    for index, (x, flag_material) in enumerate(((0.66, navy), (0.94, ivory), (1.22, red))):
        painted_cube("InteractivePost_Flag_%s" % ("Navy" if index == 0 else "Ivory" if index == 1 else "Red"),
                     (x, -0.03, 1.53), (0.27, 0.055, 0.46), flag_material, collection, flag_root, 0.025)
    painted_cube("InteractivePost_FlagTip", (1.37, -0.03, 1.53), (0.10, 0.055, 0.25), red, collection, flag_root, 0.02)

    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    column_root.select_set(True)
    sign_root.select_set(True)
    flag_root.select_set(True)
    for obj in collection.objects:
        if obj.type == "MESH":
            obj.select_set(True)
    bpy.context.view_layer.objects.active = root

    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
    bpy.ops.export_scene.gltf(
        filepath=str(OUTPUT),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
    )

    mesh_objects = [obj for obj in collection.objects if obj.type == "MESH"]
    vertices = sum(len(obj.data.vertices) for obj in mesh_objects)
    for obj in mesh_objects:
        obj.data.calc_loop_triangles()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    triangles = 0
    for obj in mesh_objects:
        evaluated = obj.evaluated_get(depsgraph)
        evaluated_mesh = evaluated.to_mesh()
        evaluated_mesh.calc_loop_triangles()
        triangles += len(evaluated_mesh.loop_triangles)
        evaluated.to_mesh_clear()
    points = [obj.matrix_world @ vertex.co for obj in mesh_objects for vertex in obj.data.vertices]
    low = Vector((min(point[axis] for point in points) for axis in range(3)))
    high = Vector((max(point[axis] for point in points) for axis in range(3)))
    manifest = {
        "source": str(SOURCE.relative_to(ROOT)).replace("\\", "/"),
        "runtime_glb": str(OUTPUT.relative_to(ROOT)).replace("\\", "/"),
        "root": root.name,
        "dimensions_m": [round(value, 4) for value in (high - low)],
        "bounds_m": {"min": [round(value, 4) for value in low], "max": [round(value, 4) for value in high]},
        "mesh_objects": len(mesh_objects),
        "vertices": vertices,
        "triangles": triangles,
        "materials": [mat.name for mat in (wood, wood_dark, sign_cream, navy, ivory, red, gold)],
        "visual_contract": "beveled matte painted wood shaft, narrowed foot, shared sign board and short tricolor flag",
    }
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(manifest, ensure_ascii=False))
    return manifest


if __name__ == "__main__":
    make_post()
