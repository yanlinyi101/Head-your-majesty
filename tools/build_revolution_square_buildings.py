"""Build the four optimized Revolution Square background buildings.

Each Tripo source is imported alone, reduced to a 30k-triangle budget, packed
at 2K textures, normalized to a bottom-center pivot, scaled to the requested
height, and exported as a self-contained GLB. Blender's front is -Y; Godot's
import convention maps that to +Z in the scene.
"""
from __future__ import annotations

import hashlib, json, os, sys
from pathlib import Path
from mathutils import Matrix, Vector
import bpy
import bmesh

ROOT = Path(__file__).resolve().parents[1]
ARCHIVE = ROOT / "art-library/environment/revolution-square/source/tripo"
OUT = ROOT / "assets/environment/revolution-square/buildings"
STAGE = ROOT / "artifacts/revolution-square-buildings"
MAX_TEXTURE = 2048

ASSETS = {
    "paris-tall-townhouse": {"source": "1b8da86f-44cf-47ed-8528-93eea59a80ac.glb", "height": 22.0},
    "revolution-palace-main": {"source": "59356cd0-1dcf-421e-a981-cb9165a0c788.glb", "height": 23.0},
    "stone-bastion-gatehouse": {"source": "castle gatehouse 3d model.glb", "height": 22.0},
    "paris-corner-block": {"source": "f568e721-e43c-4a0c-aae4-fa61bfd4fc62.glb", "height": 21.0},
}

def sha256(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""): h.update(chunk)
    return h.hexdigest()

def meshes(): return [o for o in bpy.context.scene.objects if o.type == "MESH"]
def tris(objs):
    total = 0
    for o in objs: o.data.calc_loop_triangles(); total += len(o.data.loop_triangles)
    return total
def bounds(objs):
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return {"min": [round(v, 6) for v in lo], "max": [round(v, 6) for v in hi], "size": [round(v, 6) for v in hi-lo]}

def decimate(obj, target=30000):
    current = tris([obj])
    if current <= target: return
    bpy.context.view_layer.objects.active = obj; obj.select_set(True)
    mod = obj.modifiers.new("TRIPO_RUNTIME_DECIMATE", "DECIMATE"); mod.decimate_type = "COLLAPSE"; mod.ratio = max(0.0001, target / current * 0.985)
    bpy.ops.object.modifier_apply(modifier=mod.name); obj.select_set(False)
    if tris([obj]) > target:
        bpy.context.view_layer.objects.active = obj; obj.select_set(True)
        mod = obj.modifiers.new("TRIPO_RUNTIME_DECIMATE_TIGHTEN", "DECIMATE"); mod.decimate_type = "COLLAPSE"; mod.ratio = target / tris([obj]) * 0.995
        bpy.ops.object.modifier_apply(modifier=mod.name); obj.select_set(False)
    # Remove only disconnected three-vertex scraps left by collapsing small islands.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    scraps = set()
    for face in bm.faces:
        if len(face.verts) == 3 and all(len(v.link_edges) == 2 for v in face.verts):
            scraps.update(face.verts)
    if scraps:
        bmesh.ops.delete(bm, geom=list(scraps), context="VERTS")
        bm.to_mesh(obj.data)
    bm.free()

def pack_images():
    records=[]
    for image in list(bpy.data.images):
        if image.type == "RENDER_RESULT" or image.source == "VIEWER": continue
        w, h = map(int, image.size)
        if max(w, h) > MAX_TEXTURE:
            scale = MAX_TEXTURE / max(w, h); image.scale(max(1, round(w*scale)), max(1, round(h*scale)))
        image.pack(); records.append({"name": image.name, "size": [int(image.size[0]), int(image.size[1])], "packed": bool(image.packed_file)})
    return records

def build(slug, spec):
    source = ARCHIVE / slug / f"{slug}-original.glb"
    if not source.is_file(): raise FileNotFoundError(source)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Weld coincident UV seams before decimation so adjacent faces cannot pull apart.
    bpy.ops.import_scene.gltf(filepath=str(source), merge_vertices=True)
    objs = meshes()
    if len(objs) != 1: raise RuntimeError(f"{source.name}: expected one mesh, got {len(objs)}")
    obj = objs[0]; raw = bounds(objs); raw_tris = tris(objs)
    decimate(obj); optimized_tris = tris([obj])
    images = pack_images()
    bpy.context.view_layer.objects.active = obj; obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); obj.select_set(False)
    normalized = bounds([obj]); low, high = Vector(normalized["min"]), Vector(normalized["max"])
    pivot = Vector(((low.x+high.x)/2, (low.y+high.y)/2, low.z)); obj.data.transform(Matrix.Translation(-pivot))
    scale = spec["height"] / normalized["size"][2]; obj.scale = (scale, scale, scale)
    obj["tripo_source_filename"] = source.name; obj["tripo_source_sha256"] = sha256(source); obj["tripo_front_blender"] = "-Y"; obj["godot_front"] = "+Z"; obj["normalized_height_m"] = spec["height"]; obj["pivot"] = "bottom-center"
    obj.name = f"BUILDING_{slug}"; obj.data.name = f"BUILDING_{slug}_Mesh"
    OUT.mkdir(parents=True, exist_ok=True); output = OUT / f"{slug}.glb"
    bpy.ops.object.select_all(action="DESELECT"); obj.select_set(True); bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", use_selection=True, export_apply=True, export_cameras=False, export_lights=False, export_materials="EXPORT", export_attributes=True)
    final = bounds([obj]); final["size"] = [round(v*scale, 6) for v in normalized["size"]]
    return {"slug": slug, "source_filename": source.name, "source_sha256": sha256(source), "raw_triangles": raw_tris, "raw_bounds_m": raw, "optimized_triangles": optimized_tris, "target_triangles": 30000, "normalized_height_m": spec["height"], "output": str(output.relative_to(ROOT)).replace("\\", "/"), "output_sha256": sha256(output), "output_bytes": output.stat().st_size, "output_bounds_local_m": final, "pivot": "bottom-center", "front_blender": "-Y", "front_godot": "+Z", "rotation_z_degrees": 0, "images": images}

records = [build(slug, spec) for slug, spec in ASSETS.items()]
STAGE.mkdir(parents=True, exist_ok=True)
(STAGE / "buildings-manifest.json").write_text(json.dumps(records, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(json.dumps(records, ensure_ascii=False, indent=2))
