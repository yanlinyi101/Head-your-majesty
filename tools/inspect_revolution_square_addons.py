"""Inspect the five Tripo GLBs intended for the Revolution Square scene.

This script deliberately does not touch the existing Revolution Square blend or
any shipped game asset.  Each source GLB is imported into a fresh Blender
factory scene, measured, and rendered from Blender's front (-Y) and back (+Y)
directions.  The output is a small, reviewable inspection package under
``artifacts/revolution-square-addons-2026-11-26``.

Run from the project root with Blender 4.5 or newer::

    blender --background --python tools/inspect_revolution_square_addons.py -- --all

The source files remain in Downloads.  A future integration pass can use the
manifest's measured bounds and the existing README anchor table to place the
verified assets; this script intentionally does not modify the source scene.
"""

from __future__ import annotations

import json
import math
import os
import sys
from pathlib import Path
from typing import Any

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[1]
DOWNLOADS = Path(os.environ.get("USERPROFILE", str(Path.home()))) / "Downloads"
ARTIFACT_DIR = ROOT / "artifacts" / "revolution-square-addons-2026-11-26"

INPUT_NAMES = [
    "boy character 3d model.glb",
    "57f984e7-f306-4d12-b276-51560ffa113d.glb",
    "8a15a0cf-6c1f-4b26-8148-c5d5e8a6779d.glb",
    "dc21c729-ef81-4157-a3dd-193a78968cb9.glb",
    "76bbf517-8394-48ca-bc84-9dbb8b9f2d5f.glb",
]


def log(message: str) -> None:
    print(f"[inspect-revolution-square-addons] {message}", flush=True)


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 600
    scene.render.resolution_y = 600
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    if scene.world is None:
        scene.world = bpy.data.worlds.new("InspectionWorld")
    scene.world.color = (0.035, 0.045, 0.065)


def bounds_for_meshes(objects: list[bpy.types.Object]) -> dict[str, Any]:
    points: list[Vector] = []
    for obj in objects:
        if obj.type != "MESH" or not obj.data.vertices:
            continue
        points.extend(obj.matrix_world @ vertex.co for vertex in obj.data.vertices)
    if not points:
        return {
            "min": [0.0, 0.0, 0.0],
            "max": [0.0, 0.0, 0.0],
            "center": [0.0, 0.0, 0.0],
            "size": [0.0, 0.0, 0.0],
        }
    min_v = Vector((min(point[i] for point in points) for i in range(3)))
    max_v = Vector((max(point[i] for point in points) for i in range(3)))
    center = (min_v + max_v) * 0.5
    size = max_v - min_v
    return {
        "min": [round(value, 6) for value in min_v],
        "max": [round(value, 6) for value in max_v],
        "center": [round(value, 6) for value in center],
        "size": [round(value, 6) for value in size],
    }


def image_record(image: bpy.types.Image) -> dict[str, Any]:
    packed = bool(image.packed_file)
    filepath = image.filepath or ""
    return {
        "name": image.name,
        "size": [int(image.size[0]), int(image.size[1])],
        "channels": int(image.channels),
        "packed": packed,
        "filepath": filepath,
        "source": image.source,
    }


def material_record(material: bpy.types.Material) -> dict[str, Any]:
    basecolor_texture_names: list[str] = []
    if material.use_nodes and material.node_tree:
        for node in material.node_tree.nodes:
            if node.type != "TEX_IMAGE" or not node.image:
                continue
            # A texture connected to Principled Base Color is the strongest
            # evidence that it is the material's albedo/base-color atlas.
            connected_to_basecolor = any(
                socket.name == "Base Color"
                for output in node.outputs
                for link in output.links
                for socket in [link.to_socket]
            )
            if connected_to_basecolor or node.image.name not in basecolor_texture_names:
                basecolor_texture_names.append(node.image.name)
    return {
        "name": material.name,
        "use_nodes": bool(material.use_nodes),
        "basecolor_images": basecolor_texture_names,
    }


def setup_camera_and_lights(bounds: dict[str, Any], view: str) -> bpy.types.Camera:
    min_v = Vector(bounds["min"])
    max_v = Vector(bounds["max"])
    center = Vector(bounds["center"])
    size = Vector(bounds["size"])
    max_dim = max(size.x, size.y, size.z, 0.1)
    camera_data = bpy.data.cameras.new(f"InspectionCamera_{view}")
    camera = bpy.data.objects.new(f"InspectionCamera_{view}", camera_data)
    bpy.context.collection.objects.link(camera)
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = max_dim * 1.28
    camera_data.lens = 50
    offset = max_dim * 1.8
    if view == "front":
        camera.location = (center.x, min_v.y - offset, center.z)
    else:
        camera.location = (center.x, max_v.y + offset, center.z)
    direction = center - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = camera

    def area(name: str, location: tuple[float, float, float], energy: float, size_value: float) -> None:
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.shape = "DISK"
        data.size = size_value
        obj = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(obj)
        obj.location = location
        obj.rotation_euler = (center - obj.location).to_track_quat("-Z", "Y").to_euler()

    area("Key", (center.x - max_dim, center.y - max_dim * 1.8, center.z + max_dim * 1.4), 1100, max_dim)
    area("Fill", (center.x + max_dim * 1.5, center.y - max_dim, center.z + max_dim * 0.5), 700, max_dim)
    area("Rim", (center.x, center.y + max_dim * 1.8, center.z + max_dim), 900, max_dim)
    return camera


def render_view(asset_dir: Path, bounds: dict[str, Any], view: str) -> str:
    reset_for_render = [obj for obj in bpy.context.scene.objects if obj.type in {"CAMERA", "LIGHT"}]
    for obj in reset_for_render:
        bpy.data.objects.remove(obj, do_unlink=True)
    setup_camera_and_lights(bounds, view)
    path = asset_dir / f"{view}.png"
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    return str(path.relative_to(ROOT)).replace("\\", "/")


def import_and_inspect(source_path: Path, ordinal: int) -> dict[str, Any]:
    reset_scene()
    log(f"[{ordinal}/5] importing {source_path.name}")
    bpy.ops.import_scene.gltf(filepath=str(source_path))
    objects = list(bpy.context.scene.objects)
    mesh_objects = [obj for obj in objects if obj.type == "MESH"]
    skeletons = [obj for obj in objects if obj.type == "ARMATURE"]
    bounds = bounds_for_meshes(mesh_objects)

    triangles = 0
    vertices = 0
    object_records: list[dict[str, Any]] = []
    for obj in mesh_objects:
        vertices += len(obj.data.vertices)
        obj.data.calc_loop_triangles()
        triangles += len(obj.data.loop_triangles)
        object_records.append(
            {
                "name": obj.name,
                "vertices": len(obj.data.vertices),
                "polygons": len(obj.data.polygons),
                "triangles": len(obj.data.loop_triangles),
                "location": [round(value, 6) for value in obj.location],
                "scale": [round(value, 6) for value in obj.scale],
            }
        )
    images = [image_record(image) for image in bpy.data.images]
    materials = [material_record(material) for material in bpy.data.materials]
    asset_key = f"{ordinal:02d}-{source_path.stem.replace(' ', '_')}"
    asset_dir = ARTIFACT_DIR / asset_key
    asset_dir.mkdir(parents=True, exist_ok=True)
    views = {
        "front_minus_y": render_view(asset_dir, bounds, "front"),
        "back_plus_y": render_view(asset_dir, bounds, "back"),
    }
    record: dict[str, Any] = {
        "source_filename": source_path.name,
        "source_absolute_path": str(source_path),
        "source_size_bytes": source_path.stat().st_size,
        "source_mtime": source_path.stat().st_mtime,
        "asset_key": asset_key,
        "imported_object_count": len(objects),
        "mesh_object_count": len(mesh_objects),
        "armature_count": len(skeletons),
        "vertices": vertices,
        "triangles": triangles,
        "bounds_world": bounds,
        "default_facing_evidence": "Rendered from Blender -Y (front) and +Y (back); assign after visual review.",
        "objects": object_records,
        "images": images,
        "materials": materials,
        "render_paths": views,
    }
    log(f"[{ordinal}/5] rendered {asset_key} ({triangles:,} triangles)")
    return record


def main() -> None:
    ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    (ARTIFACT_DIR / ".gdignore").write_text("", encoding="utf-8")
    requested = set(INPUT_NAMES)
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if args and "--all" not in args:
        requested = {value for value in args if value in INPUT_NAMES}
    sources = [DOWNLOADS / name for name in INPUT_NAMES if name in requested]
    missing = [str(path) for path in sources if not path.is_file()]
    if missing:
        raise FileNotFoundError("Missing source GLB(s): " + ", ".join(missing))
    records = [import_and_inspect(path, index) for index, path in enumerate(sources, 1)]
    manifest = {
        "schema": "revolution-square-addons-inspection.v1",
        "generated_by": "tools/inspect_revolution_square_addons.py",
        "blender_version": bpy.app.version_string,
        "coordinate_convention": "Blender front is -Y; back is +Y; Z is up; units are metres.",
        "source_policy": "Raw Downloads GLBs are read only and not copied or archived by this inspection.",
        "assets": records,
    }
    (ARTIFACT_DIR / "inspection.json").write_text(
        json.dumps(manifest, ensure_ascii=True, indent=2) + "\n", encoding="utf-8"
    )
    log(f"wrote {ARTIFACT_DIR / 'inspection.json'}")


if __name__ == "__main__":
    main()
