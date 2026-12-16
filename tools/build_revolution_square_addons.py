"""Build Revolution Square V2 with optimized Tripo prop additions.

The five downloads are processed one at a time in a factory scene so the raw
multi-million-triangle meshes never become V1 data-block orphans. Optimized
GLBs are cached under the integration artifact directory, then imported into a
reopened V1 blend and placed at its existing replacement anchors.

This is an art-only build. It does not touch V1 files, Godot scenes, or
physics/collision configuration.
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import re
import sys
from pathlib import Path
from typing import Any, Iterable

import bpy
from mathutils import Matrix, Vector


ROOT = Path(__file__).resolve().parents[1]
DOWNLOADS = Path(os.environ.get("USERPROFILE", str(Path.home()))) / "Downloads"
V1_BLEND = ROOT / "art-library" / "environment" / "revolution-square" / "source" / "revolution-square-v1.blend"
V2_BLEND = ROOT / "art-library" / "environment" / "revolution-square" / "source" / "revolution-square-v2.blend"
V2_GLB = ROOT / "assets" / "environment" / "revolution-square" / "revolution-square-v2.glb"
PROP_DIR = ROOT / "assets" / "environment" / "revolution-square" / "props"
REFERENCE_DIR = ROOT / "art-library" / "environment" / "revolution-square" / "references"
ARTIFACT_DIR = ROOT / "artifacts" / "revolution-square-addons-2026-11-26"
MANIFEST_PATH = ARTIFACT_DIR / "integration-manifest.json"

MAX_TEXTURE = 2048
TRI_BUDGET = 250_000

# Mapping is from the inspected -Y front/+Y back renders. All five generated
# assets present their semantic face toward -Y; the relief's +Y back is its
# anchor-facing side.
ASSETS: dict[str, dict[str, Any]] = {
    "pediment-relief": {
        "source": "8a15a0cf-6c1f-4b26-8148-c5d5e8a6779d.glb",
        "target_tris": 28_000,
        "fit": {"max_width": 2.4, "max_height": 1.0},
        "pivot": "back-center", "face": "-Y",
        "instances": [("left", "Anchor_PedimentStatue_Left"), ("right", "Anchor_PedimentStatue_Right")],
    },
    "tree-canopy": {
        "source": "57f984e7-f306-4d12-b276-51560ffa113d.glb",
        "target_tris": 18_000,
        "fit": {"max_width": 4.0, "max_height": 5.0},
        "pivot": "bottom-center", "face": "-Y",
        "instances": [("left", "Anchor_TreeCrown_Left"), ("right", "Anchor_TreeCrown_Right")],
    },
    "spectator-puppet": {
        "source": "boy character 3d model.glb",
        "target_tris": 25_000,
        "fit": {"max_height": 1.8, "max_width": 0.8},
        "pivot": "bottom-center", "face": "-Y",
        "instances": [("left", "Anchor_Spectator_Left"), ("right", "Anchor_Spectator_Right")],
    },
    "gold-fleur-finial": {
        "source": "dc21c729-ef81-4157-a3dd-193a78968cb9.glb",
        "target_tris": 12_000,
        "fit": {"max_height": 2.0, "max_width": 1.2},
        "pivot": "bottom-center", "face": "-Y",
        "instances": [("center", "Anchor_OrnateFinial")],
    },
    "fountain-splash": {
        "source": "76bbf517-8394-48ca-bc84-9dbb8b9f2d5f.glb",
        "target_tris": 12_000,
        "fit": {"max_width": 2.5, "max_depth": 2.5, "max_height": 2.2},
        "pivot": "bottom-center", "face": "-Y",
        "instances": [("water", "Anchor_WaterSplash")],
    },
}


def log(message: str) -> None:
    print(f"[build-revolution-square-addons] {message}", flush=True)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def vec(values: Iterable[float]) -> list[float]:
    return [round(float(value), 6) for value in values]


def mesh_bounds(objects: Iterable[bpy.types.Object]) -> dict[str, Any]:
    points: list[Vector] = []
    for obj in objects:
        if obj.type != "MESH" or not obj.data.vertices:
            continue
        points.extend(obj.matrix_world @ vertex.co for vertex in obj.data.vertices)
    if not points:
        zero = [0.0, 0.0, 0.0]
        return {"min": zero, "max": zero, "center": zero, "size": zero}
    low = Vector((min(point[index] for point in points) for index in range(3)))
    high = Vector((max(point[index] for point in points) for index in range(3)))
    return {"min": vec(low), "max": vec(high), "center": vec((low + high) * 0.5), "size": vec(high - low)}


def triangles(objects: Iterable[bpy.types.Object]) -> int:
    total = 0
    for obj in objects:
        if obj.type != "MESH":
            continue
        obj.data.calc_loop_triangles()
        total += len(obj.data.loop_triangles)
    return total


def images_record() -> list[dict[str, Any]]:
    return [{"name": image.name, "size": [int(image.size[0]), int(image.size[1])], "packed": bool(image.packed_file), "source": image.source} for image in bpy.data.images]


def reset_factory() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0


def resize_and_pack_images() -> None:
    for image in list(bpy.data.images):
        if image.type == "RENDER_RESULT" or image.source == "VIEWER":
            continue
        width, height = int(image.size[0]), int(image.size[1])
        if max(width, height) > MAX_TEXTURE:
            scale = MAX_TEXTURE / float(max(width, height))
            image.scale(max(1, int(round(width * scale))), max(1, int(round(height * scale))))
        image.pack()


def apply_decimate(obj: bpy.types.Object, target: int) -> None:
    current = triangles([obj])
    if current <= target:
        return
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    modifier = obj.modifiers.new("TRIPO_V2_Decimate_UV", "DECIMATE")
    modifier.decimate_type = "COLLAPSE"
    modifier.ratio = max(0.0001, min(1.0, (target * 0.985) / float(current)))
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    obj.select_set(False)
    current = triangles([obj])
    if current > target:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        modifier = obj.modifiers.new("TRIPO_V2_Decimate_Tighten", "DECIMATE")
        modifier.decimate_type = "COLLAPSE"
        modifier.ratio = max(0.0001, target / float(current) * 0.995)
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        obj.select_set(False)


def normalize_pivot(obj: bpy.types.Object, pivot: str) -> dict[str, Any]:
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)
    bounds = mesh_bounds([obj])
    low, high = Vector(bounds["min"]), Vector(bounds["max"])
    center = (low + high) * 0.5
    pivot_point = Vector((center.x, high.y, center.z)) if pivot == "back-center" else Vector((center.x, center.y, low.z))
    obj.data.transform(Matrix.Translation(-pivot_point))
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    return {"raw_bounds": bounds, "pivot_local_m": vec(pivot_point)}


def fit_scale(size: list[float], fit: dict[str, float]) -> float:
    candidates: list[float] = []
    if fit.get("max_width") is not None and size[0] > 0:
        candidates.append(float(fit["max_width"]) / size[0])
    if fit.get("max_depth") is not None and size[1] > 0:
        candidates.append(float(fit["max_depth"]) / size[1])
    if fit.get("max_height") is not None and size[2] > 0:
        candidates.append(float(fit["max_height"]) / size[2])
    if not candidates:
        raise ValueError(f"no fit limits for asset size={size}")
    return min(candidates)


def optimize_asset(slug: str, spec: dict[str, Any]) -> dict[str, Any]:
    # Prefer the verified archive once it exists; Downloads remains a fallback
    # for a first run before the archive pass has completed.
    archived = ROOT / "art-library/environment/revolution-square/source/tripo" / slug / f"{slug}-original.glb"
    source = archived if archived.is_file() else DOWNLOADS / str(spec["source"])
    output = PROP_DIR / f"{slug}.glb"
    if not source.is_file():
        raise FileNotFoundError(source)
    raw_hash = sha256(source)
    cache_record = ARTIFACT_DIR / f"{slug}.optimized.json"
    if output.is_file() and cache_record.is_file():
        try:
            cached = json.loads(cache_record.read_text(encoding="utf-8"))
            if (cached.get("source_sha256") == raw_hash and cached.get("target_triangles") == spec["target_tris"]
                    and cached.get("fit_limits_m") == spec["fit"] and cached.get("pivot") == spec["pivot"]
                    and cached.get("max_texture_dimension") == MAX_TEXTURE):
                cached.setdefault("source_filename", str(spec["source"]))
                cached.setdefault("archive_path", str(archived.relative_to(ROOT)).replace("\\", "/"))
                cached.setdefault("front_axis", spec["face"])
                cached.setdefault("rotation_z_degrees", 0)
                log(f"using cached optimized {slug}.glb")
                return cached
        except (OSError, ValueError):
            pass
    reset_factory()
    log(f"optimizing {slug} from {source.name} (one asset at a time)")
    bpy.ops.import_scene.gltf(filepath=str(source))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    if len(meshes) != 1:
        raise RuntimeError(f"expected one mesh in {source.name}, got {len(meshes)}")
    obj = meshes[0]
    raw_triangles = triangles(meshes)
    raw_bounds = mesh_bounds(meshes)
    apply_decimate(obj, int(spec["target_tris"]))
    resize_and_pack_images()
    pivot_info = normalize_pivot(obj, str(spec["pivot"]))
    normalized_bounds = mesh_bounds([obj])
    scale = fit_scale(normalized_bounds["size"], spec["fit"])
    obj.scale = (scale, scale, scale)
    obj["tripo_slug"] = slug
    obj["tripo_source_filename"] = source.name
    obj["tripo_source_sha256"] = raw_hash
    obj["tripo_face"] = spec["face"]
    obj["tripo_pivot"] = spec["pivot"]
    obj["tripo_mapped_axis"] = "Blender Z up; front -Y"
    obj.data.name = f"TRIPO_{slug}_Mesh"
    obj.name = f"TRIPO_{slug}_Optimized"
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    PROP_DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", use_selection=True, export_apply=True, export_cameras=False, export_lights=False, export_materials="EXPORT", export_attributes=True)
    optimized_triangles = triangles([obj])
    if optimized_triangles > int(spec["target_tris"]):
        raise RuntimeError(f"{slug} decimation exceeded target: {optimized_triangles} > {spec['target_tris']}")
    record: dict[str, Any] = {
        "slug": slug, "source_filename": str(spec["source"]), "raw_source": str(source),
        "archive_path": str(archived.relative_to(ROOT)).replace("\\", "/"), "front_axis": spec["face"], "rotation_z_degrees": 0,
        "raw_archive_expected": str(ROOT / "art-library/environment/revolution-square/source/tripo" / slug / f"{slug}-original.glb"),
        "source_sha256": raw_hash, "raw_size_bytes": source.stat().st_size, "raw_triangles": raw_triangles, "raw_bounds_m": raw_bounds,
        "optimized_path": str(output), "optimized_sha256": sha256(output), "optimized_size_bytes": output.stat().st_size,
        "optimized_triangles": optimized_triangles, "target_triangles": int(spec["target_tris"]), "optimized_bounds_local_m": normalized_bounds,
        "fit_limits_m": spec["fit"], "uniform_scale": round(float(scale), 9), "pivot": spec["pivot"], "pivot_local_m": pivot_info["pivot_local_m"],
        "face": spec["face"], "mapped_axis": "Blender Z up; front -Y", "max_texture_dimension": MAX_TEXTURE, "images": images_record(),
    }
    cache_record.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    reset_factory()
    return record


def collection(name: str, parent: bpy.types.Collection | None = None) -> bpy.types.Collection:
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(col)
    elif parent and all(child != col for child in parent.children):
        parent.children.link(col)
    return col


def unlink_and_link(obj: bpy.types.Object, target: bpy.types.Collection) -> None:
    for old in list(obj.users_collection):
        old.objects.unlink(obj)
    target.objects.link(obj)


def anchor_metadata(anchor: bpy.types.Object) -> dict[str, Any]:
    return {"name": anchor.name, "position_m": vec(anchor.location), "target_size_m": vec(anchor.get("replacement_target_size_m", ())), "role": str(anchor.get("replacement_role", "")), "pivot": str(anchor.get("replacement_pivot", ""))}


def import_asset_instance(slug: str, side: str, anchor_name: str, record: dict[str, Any], addon_col: bpy.types.Collection, shared: dict[str, list[bpy.types.Object]]) -> dict[str, Any]:
    anchor = bpy.data.objects.get(anchor_name)
    if anchor is None:
        raise RuntimeError(f"missing anchor {anchor_name}")
    root = bpy.data.objects.new(f"TRIPO_{slug}_{side}", None)
    addon_col.objects.link(root)
    root.empty_display_type, root.empty_display_size = "PLAIN_AXES", 0.35
    root.location = anchor.location.copy()
    root["tripo_slug"], root["tripo_instance"] = slug, side
    root["source_optimized_glb"], root["source_raw_sha256"] = record["optimized_path"], record["source_sha256"]
    root["anchor_name"], root["target_size_m"] = anchor_name, record["fit_limits_m"]
    root["pivot"], root["face"] = record["pivot"], record["face"]
    root["physics_scope"] = "art-only; no collision configured"
    anchor["status"] = "installed"
    anchor["installed_root"] = root.name
    anchor["installed_asset"] = slug
    if slug not in shared:
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=record["optimized_path"])
        meshes = [obj for obj in bpy.context.scene.objects if obj not in before and obj.type == "MESH"]
        if not meshes:
            raise RuntimeError(f"optimized import produced no mesh: {slug}")
        for obj in meshes:
            unlink_and_link(obj, addon_col)
        shared[slug] = meshes
    else:
        meshes = []
        for original in shared[slug]:
            duplicate = original.copy()
            duplicate.data = original.data
            addon_col.objects.link(duplicate)
            meshes.append(duplicate)
    for index, obj in enumerate(meshes):
        local = obj.matrix_basis.copy()
        obj.parent = root
        obj.matrix_parent_inverse = Matrix.Identity(4)
        obj.matrix_basis = local
        obj.name = f"TRIPO_{slug}_{side}_Mesh{index + 1}"
        obj["tripo_slug"], obj["tripo_instance"] = slug, side
        obj.hide_render = obj.hide_viewport = False
    root["mesh_count"] = len(meshes)
    return {"root": root.name, "slug": slug, "instance": side, "anchor": anchor_metadata(anchor), "world_transform": {"location_m": vec(root.location), "rotation_degrees": vec(tuple(math.degrees(value) for value in root.rotation_euler)), "scale": vec(root.scale)}, "source_optimized_glb": record["optimized_path"]}


def hide_replaced_fountain_water() -> list[str]:
    hidden: list[str] = []
    for obj in bpy.context.scene.objects:
        if obj.name.startswith("Fountain_WaterArc") or obj.name == "Fountain_CenterJet":
            obj.hide_render = obj.hide_viewport = True
            obj["v2_hidden_replacement"] = "fountain-splash"
            hidden.append(obj.name)
    if not hidden:
        raise RuntimeError("expected V1 Fountain_WaterArc* and Fountain_CenterJet objects")
    return hidden


def setup_v2_presentation() -> None:
    detail = bpy.data.objects.get("DetailCamera")
    if detail is not None:
        detail.data.type = "ORTHO"
        detail.data.ortho_scale = 43.0
        detail.location = (8.0, -2.0, 14.0)
        detail.rotation_euler = (Vector((0.0, 18.0, 6.0)) - detail.location).to_track_quat("-Z", "Y").to_euler()
    scene = bpy.context.scene
    scene.camera = bpy.data.objects.get("HeroCamera")
    scene["scene_version"], scene["tripo_addons"] = "revolution-square-v2", ",".join(ASSETS)
    scene["physics_scope"] = "art-only scene; no game collision or camera occlusion configured"
    scene["source_v1_preserved"] = str(V1_BLEND)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.shading.type = "MATERIAL"
                if area.spaces.active.region_3d:
                    area.spaces.active.region_3d.view_perspective = "CAMERA"


def export_v2_glb() -> dict[str, Any]:
    bpy.ops.object.select_all(action="DESELECT")
    selected: list[bpy.types.Object] = []
    excluded: list[str] = []
    for obj in bpy.context.scene.objects:
        if obj.type not in {"MESH", "EMPTY"}:
            continue
        collections = {col.name for col in obj.users_collection}
        if obj.type == "EMPTY" and not collections & {"PROPS", "TRIPO_ADDONS"}:
            continue
        if obj.hide_render or obj.hide_viewport or collections & {"PRESENTATION", "REPLACEMENT_ANCHORS"}:
            excluded.append(obj.name)
            continue
        if obj.type == "MESH" or collections & {"PROPS", "TRIPO_ADDONS"}:
            obj.select_set(True)
            selected.append(obj)
    if not selected:
        raise RuntimeError("no renderable objects selected for V2 GLB")
    bpy.context.view_layer.objects.active = selected[0]
    V2_GLB.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(V2_GLB), export_format="GLB", use_selection=True, export_apply=True, export_cameras=False, export_lights=False, export_materials="EXPORT", export_attributes=True)
    bpy.ops.object.select_all(action="DESELECT")
    return {"path": str(V2_GLB), "sha256": sha256(V2_GLB), "selected_count": len(selected), "excluded_objects": excluded}


def render_views() -> dict[str, str]:
    REFERENCE_DIR.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    paths: dict[str, str] = {}
    for cam_name, filename in (("HeroCamera", "revolution-square-hero-v2.png"), ("TopCamera", "revolution-square-top-v2.png"), ("DetailCamera", "revolution-square-addons-v2.png")):
        camera = bpy.data.objects.get(cam_name)
        if camera is None:
            raise RuntimeError(f"missing presentation camera {cam_name}")
        scene.camera = camera
        path = REFERENCE_DIR / filename
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        paths[filename] = str(path)
        log(f"wrote preview {path.name}")
    scene.camera = bpy.data.objects.get("HeroCamera")
    return paths


def scene_stats() -> dict[str, Any]:
    renderable = []
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or obj.hide_render or obj.hide_viewport:
            continue
        names = {col.name for col in obj.users_collection}
        if names & {"PRESENTATION", "REPLACEMENT_ANCHORS"}:
            continue
        renderable.append(obj)
    # Parent links are created immediately before this audit; force the
    # dependency graph to resolve them so the reported count matches the GLB
    # exporter and a fresh re-import.
    bpy.context.view_layer.update()
    evaluated_triangles = 0
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for obj in renderable:
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        try:
            mesh.calc_loop_triangles()
            evaluated_triangles += len(mesh.loop_triangles)
        finally:
            evaluated.to_mesh_clear()
    return {"mesh_objects": len(renderable), "base_triangles": triangles(renderable), "triangles": evaluated_triangles, "bounds_m": mesh_bounds(renderable), "materials": len({mat.name for obj in renderable for mat in obj.data.materials if mat})}


def write_manifest(asset_records: dict[str, dict[str, Any]], placements: list[dict[str, Any]], glb_record: dict[str, Any], renders: dict[str, str], hidden_water: list[str], stats: dict[str, Any]) -> None:
    payload: dict[str, Any] = {"schema": "revolution-square-addons-integration.v2", "generated_by": "tools/build_revolution_square_addons.py", "blender_version": bpy.app.version_string, "scene": "revolution-square-v2", "source_blend_v1": str(V1_BLEND), "source_blend_v2": str(V2_BLEND), "coordinate_convention": "Blender Z up; front -Y; Godot(x,y,z)=(Blender.x,Blender.z,-Blender.y)", "source_policy": "Raw Downloads are read-only; originals are archived separately under source/tripo/<slug>/.", "tri_budget": {"limit": TRI_BUDGET, "evaluated_renderable_triangles": stats["triangles"], "passed": stats["triangles"] < TRI_BUDGET}, "physics_scope": "art-only; no collision or camera-occlusion claims", "assets": asset_records, "placed_nodes": placements, "hidden_replaced_water": hidden_water, "scene_stats": stats, "v2_glb": glb_record, "paths": {"source_blend": str(V2_BLEND), "scene_glb": str(V2_GLB), "references": renders}}
    text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
    parsed = json.loads(text)
    roundtrip = json.dumps(parsed, ensure_ascii=False)
    if "\ufffd" in roundtrip or re.search(r"\?{2,}", roundtrip):
        raise RuntimeError("manifest encoding sentinel failed")
    if stats["triangles"] >= TRI_BUDGET:
        raise RuntimeError(f"V2 evaluated triangle budget exceeded: {stats['triangles']} >= {TRI_BUDGET}")
    ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text(text, encoding="utf-8")


def main(no_render: bool = False) -> None:
    ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    PROP_DIR.mkdir(parents=True, exist_ok=True)
    asset_records = {slug: optimize_asset(slug, spec) for slug, spec in ASSETS.items()}
    if not V1_BLEND.is_file():
        raise FileNotFoundError(V1_BLEND)
    log("reopening V1 source for V2 placement")
    bpy.ops.wm.open_mainfile(filepath=str(V1_BLEND))
    bpy.context.preferences.filepaths.save_version = 0
    hidden_water = hide_replaced_fountain_water()
    addon_col = collection("TRIPO_ADDONS")
    shared: dict[str, list[bpy.types.Object]] = {}
    placements: list[dict[str, Any]] = []
    for slug, spec in ASSETS.items():
        for side, anchor in spec["instances"]:
            placements.append(import_asset_instance(slug, side, anchor, asset_records[slug], addon_col, shared))
    sys.path.insert(0, str(ROOT / "tools"))
    from repair_revolution_square_ribbons import repair_ribbon_decoration
    repair_ribbon_decoration()
    setup_v2_presentation()
    stats = scene_stats()
    log(f"V2 renderable triangles={stats['triangles']:,} (budget {TRI_BUDGET:,})")
    if stats["triangles"] >= TRI_BUDGET:
        raise RuntimeError(f"V2 triangle budget exceeded before export: {stats['triangles']}")
    glb_record = export_v2_glb()
    renders = {} if no_render else render_views()
    bpy.ops.wm.save_as_mainfile(filepath=str(V2_BLEND))
    write_manifest(asset_records, placements, glb_record, renders, hidden_water, stats)
    log(json.dumps({"status": "built", "triangles": stats["triangles"], "v2_blend": str(V2_BLEND), "v2_glb": str(V2_GLB)}, ensure_ascii=False))


if __name__ == "__main__":
    main(no_render="--no-render" in sys.argv)
