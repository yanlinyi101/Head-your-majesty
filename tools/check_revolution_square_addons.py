"""Independent V2 audit for the Revolution Square Tripo additions.

Run with Blender 4.5+: blender -b --python-exit-code 1 --python tools/check_revolution_square_addons.py
The audit opens V2, then imports its GLB into a clean scene without saving either file.
"""
from __future__ import annotations

import hashlib
import json
import math
import re
import struct
import sys
import traceback
from pathlib import Path
from typing import Any

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-library/environment/revolution-square/source/revolution-square-v2.blend"
GLB = ROOT / "assets/environment/revolution-square/revolution-square-v2.glb"
OUT = ROOT / "artifacts/revolution-square-addons-2026-11-26"
REPORT = OUT / "validation-v2.json"
LOG = OUT / "validation-v2.log"
TOL = 0.65

ANCHORS = {
    "relief_left": ((-10, 16.945, 9.75), (2.4, .8, 1.0), "relief"),
    "relief_right": ((10, 16.945, 9.75), (2.4, .8, 1.0), "relief"),
    "finial": ((5.1, 16, 3.8), (1.0, 1.0, 2.0), "finial"),
    "canopy_left": ((-16.8, 20, 5.35), (4.0, 4.0, 5.0), "canopy"),
    "canopy_right": ((16.8, 20, 5.35), (4.0, 4.0, 5.0), "canopy"),
    "spectator_left": ((-13, 16, 2.4), (.7, .7, 1.8), "spectator"),
    "spectator_right": ((13, 16, 2.4), (.7, .7, 1.8), "spectator"),
    "water": ((-12, -7, 1.945), (2.5, 2.5, 2.2), "water"),
}
ROLE_ORDER = {"relief": 2, "canopy": 2, "spectator": 2, "finial": 1, "water": 1}


def finite(v: Any) -> bool:
    try:
        return math.isfinite(float(v))
    except (TypeError, ValueError):
        return False


def n(s: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", s.lower()).strip("_")


def bounds(objects: list[bpy.types.Object]) -> tuple[Vector, Vector] | None:
    pts = []
    for obj in objects:
        if obj.type != "MESH" or not obj.bound_box:
            continue
        pts += [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return (Vector((min(p[i] for p in pts) for i in range(3))), Vector((max(p[i] for p in pts) for i in range(3)))) if pts else None


def bj(b: tuple[Vector, Vector] | None) -> dict[str, Any] | None:
    if not b:
        return None
    return {"min": [float(x) for x in b[0]], "max": [float(x) for x in b[1]], "size": [float(x) for x in b[1] - b[0]]}


class Audit:
    def __init__(self) -> None:
        self.rows: list[dict[str, Any]] = []
        self.lines: list[str] = []
        self.metrics: dict[str, Any] = {}
        self.source_bounds: tuple[Vector, Vector] | None = None

    def check(self, key: str, ok: bool, detail: str, data: Any = None, warning: bool = False) -> None:
        status = "passed" if ok else ("warning" if warning else "failed")
        row = {"id": key, "status": status, "detail": detail}
        if data is not None:
            row["data"] = data
        self.rows.append(row)
        self.lines.append(f"[{status.upper()}] {key}: {detail}")
        print(self.lines[-1], flush=True)

    @property
    def failed(self) -> bool:
        return any(r["status"] == "failed" for r in self.rows)

    def write(self) -> None:
        OUT.mkdir(parents=True, exist_ok=True)
        report = {"schema": "revolution-square-addons-validation.v2", "source": str(SOURCE), "glb": str(GLB), "overall": "failed" if self.failed else "passed", "checks": self.rows, "metrics": self.metrics}
        text = json.dumps(report, ensure_ascii=False, indent=2) + "\n"
        parsed = json.loads(text)
        probe = json.dumps(parsed, ensure_ascii=False)
        if "\ufffd" in probe or re.search(r"\?{2,}", probe):
            raise RuntimeError("validation JSON encoding sentinel failed")
        REPORT.write_text(text, encoding="utf-8")
        LOG.write_text("\n".join(self.lines) + "\n", encoding="utf-8")


def renderable_meshes() -> list[bpy.types.Object]:
    return [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.hide_render and not o.hide_get()]


def root_groups() -> dict[str, list[bpy.types.Object]]:
    result: dict[str, list[bpy.types.Object]] = {}
    roots = []
    for o in bpy.context.scene.objects:
        if not o.name.upper().startswith("TRIPO_"): continue
        parent = o.parent
        if parent is None or not parent.name.upper().startswith("TRIPO_"):
            roots.append(o)
    for root in roots:
        key = root.name
        group = []
        for obj in bpy.context.scene.objects:
            cur = obj
            while cur:
                if cur == root:
                    group.append(obj)
                    break
                cur = cur.parent
        result[key] = group
    return result


def role(name: str, obj: bpy.types.Object | None = None) -> str | None:
    if obj is not None:
        tagged = prop(obj, ("asset_slug", "asset_role", "tripo_role", "role"))
        if tagged:
            tagged_role = role(str(tagged))
            if tagged_role:
                return tagged_role
    s = n(name)
    if any(x in s for x in ("relief", "pediment")): return "relief"
    if any(x in s for x in ("canopy", "tree")): return "canopy"
    if any(x in s for x in ("spectator", "puppet")): return "spectator"
    if any(x in s for x in ("fleur", "finial", "ornate")): return "finial"
    if any(x in s for x in ("water", "splash", "fountain")): return "water"
    return None


def prop(obj: bpy.types.Object, keys: tuple[str, ...]) -> Any:
    for key in keys:
        value = obj.get(key)
        if value not in (None, "", []): return value
    return None


def source_pass(a: Audit) -> dict[str, list[bpy.types.Object]]:
    if not SOURCE.exists():
        a.check("source.file", False, f"missing {SOURCE}")
        return {}
    try:
        bpy.ops.wm.open_mainfile(filepath=str(SOURCE), load_ui=False)
        a.check("source.file", True, f"opened {SOURCE}")
    except Exception as exc:
        a.check("source.file", False, f"open failed: {exc}")
        return {}
    units = bpy.context.scene.unit_settings
    a.check("source.units_meters", units.system == "METRIC" and abs(units.scale_length - 1.0) < .001, f"unit system={units.system}, scale_length={units.scale_length}")
    a.check("source.hero_camera", bpy.context.scene.camera is not None and n(bpy.context.scene.camera.name) == "herocamera", f"active camera={bpy.context.scene.camera.name if bpy.context.scene.camera else None}")
    groups = root_groups()
    rows = []
    counts = {k: 0 for k in ROLE_ORDER}
    for name, objs in groups.items():
        root = next(o for o in bpy.context.scene.objects if o.name == name)
        r = role(name, root)
        if r: counts[r] += 1
        rows.append({"root": name, "role": r, "objects": len(objs), "bounds": bj(bounds(objs))})
    a.metrics["tripo_roots"] = rows
    a.check("source.tripo_root_count", len(groups) == 8 and counts == ROLE_ORDER, f"TRIPO roots={len(groups)}, role counts={counts}", rows)
    # Root metadata is deliberately checked without requiring one spelling of the builder's property key.
    missing_meta = []
    for name, objs in groups.items():
        root = next(o for o in bpy.context.scene.objects if o.name == name)
        path = prop(root, ("source_path", "source_file", "source_glb", "source_optimized_glb", "source_raw_archive", "source_raw_archive_path", "source_filename", "archive_path", "tripo_source"))
        if not path: missing_meta.append({"root": name, "issue": "missing source path metadata"})
        elif isinstance(path, str):
            candidates = [Path(path), ROOT / path, SOURCE.parent / "tripo" / Path(path).name]
            if not any(p.exists() for p in candidates): missing_meta.append({"root": name, "path": path, "issue": "source path not found"})
    a.check("source.tripo_source_paths", not missing_meta, "all TRIPO roots carry resolvable source-path metadata", missing_meta)
    # Evaluate actual geometry, normals, materials, packed image limits.
    deps = bpy.context.evaluated_depsgraph_get(); tris = 0; bad = []; no_material = []; bad_normals = []; source_mats = set()
    for o in renderable_meshes():
        ev = o.evaluated_get(deps); me = ev.to_mesh()
        try:
            me.calc_loop_triangles(); tris += len(me.loop_triangles)
            if not o.data.materials: no_material.append(o.name)
            source_mats.update(m.name for m in o.data.materials if m)
            for v in me.vertices:
                p = ev.matrix_world @ v.co
                if not all(finite(x) for x in p): bad.append(o.name); break
            if any(not all(finite(x) for x in p.normal) for p in me.polygons): bad_normals.append(o.name)
        finally: ev.to_mesh_clear()
    a.metrics["source_triangle_count"] = tris
    a.metrics["source_material_count"] = len(source_mats)
    a.check("source.evaluated_finite", not bad, "all renderable evaluated vertices are finite", bad)
    a.check("source.triangle_budget", tris < 250000, f"evaluated renderable triangles={tris}, budget<250000")
    a.check("source.normals_materials", not no_material and not bad_normals, "renderable meshes have materials and finite polygon normals", {"no_material": no_material[:30], "bad_normals": bad_normals[:30]})
    image_issues = []
    for image in bpy.data.images:
        if image.size[0] > 2048 or image.size[1] > 2048: image_issues.append({"image": image.name, "size": list(image.size)})
        if image.source == "FILE" and image.packed_file is None: image_issues.append({"image": image.name, "issue": "not packed"})
    a.check("source.packed_textures", not image_issues, "all source textures are packed and <=2048", image_issues)
    a.source_bounds = bounds(renderable_meshes()); a.metrics["source_bounds"] = bj(a.source_bounds)
    validate_layout(a)
    validate_placements(a, groups)
    return groups


def validate_layout(a: Audit) -> None:
    def dims(name: str) -> tuple[Vector, Vector] | None:
        o = bpy.data.objects.get(name)
        return bounds([o]) if o and o.type == "MESH" else None
    checks = []
    for name, z in (("CentralPlatform", 1.45), ("LowerPlatform", .25)):
        b = dims(name); ok = b is not None and abs((b[1].x-b[0].x)-30) <= .6 and abs((b[1].y-b[0].y)-30) <= .6 and abs(b[1].z-z) <= .3
        checks.append({"name": name, "ok": ok, "bounds": bj(b)})
    ramps = []
    for label in ("RampA", "RampB", "RampCenter"):
        pieces = [o for o in bpy.context.scene.objects if o.type == "MESH" and label.lower() in o.name.lower() and not o.hide_render]
        b = bounds(pieces)
        if b: ramps.append((sum((b[0].x,b[1].x)) / 2, label, b))
    positions = [round(x[0], 3) for x in ramps]
    ramp_ok = len(ramps) == 3 and all(abs(x - expected) <= .8 for (x, label, _), expected in zip(sorted(ramps), (-10.5, 0, 10.5)))
    a.check("layout.floor_same_as_v1", all(x["ok"] for x in checks), "V1 upper/lower floor dimensions and tops retained", checks)
    a.check("layout.ramps_same_as_v1", ramp_ok, f"ramp groups={positions}, expected -10.5/0/10.5", [{"name": n, "bounds": bj(b)} for _, n, b in ramps])
    old = [o for o in bpy.context.scene.objects if any(x in n(o.name) for x in ("fountain_waterarc", "fountain_centerjet"))]
    old_bad = [o.name for o in old if not (o.hide_render or o.hide_get())]
    basin = [o for o in bpy.context.scene.objects if o.type == "MESH" and any(x in n(o.name) for x in ("fountain_bowl", "fountain_basin")) and not o.hide_render]
    a.check("layout.old_water_removed", not old_bad, "old water arcs/center jet are hidden or removed", {"found": [o.name for o in old], "visible": old_bad})
    a.check("layout.basin_retained", bool(basin), "fountain basin/bowl remains visible", [o.name for o in basin])


def validate_placements(a: Audit, groups: dict[str, list[bpy.types.Object]]) -> None:
    by_role = {}
    for r in ROLE_ORDER:
        by_role[r] = []
        for name, objs in groups.items():
            root = next(o for o in bpy.context.scene.objects if o.name == name)
            if role(name, root) == r:
                by_role[r].append((name, objs))
        by_role[r].sort()
    rows = []; failures = []
    for r, expected_count in ROLE_ORDER.items():
        for i, (name, objs) in enumerate(by_role[r]):
            key = {"relief": "relief_left" if i == 0 else "relief_right", "canopy": "canopy_left" if i == 0 else "canopy_right", "spectator": "spectator_left" if i == 0 else "spectator_right", "finial": "finial", "water": "water"}[r]
            loc, target, _ = ANCHORS[key]; root = next(o for o in bpy.context.scene.objects if o.name == name); b = bounds(objs)
            delta = [abs(root.matrix_world.translation[j] - loc[j]) for j in range(3)]
            size = [float(x) for x in (b[1]-b[0])] if b else [0,0,0]
            ratio = [size[j] / target[j] if target[j] else 0 for j in range(3)]
            slug = {"relief": "pediment-relief", "canopy": "tree-canopy", "spectator": "spectator-puppet", "finial": "gold-fleur-finial", "water": "fountain-splash"}[r]
            expected_size = None
            record_path = OUT / f"{slug}.optimized.json"
            try:
                record = json.loads(record_path.read_text(encoding="utf-8"))
                raw_size = record["optimized_bounds_local_m"]["size"]; scale = float(record["uniform_scale"])
                expected_size = [float(x) * scale for x in raw_size]
            except (OSError, ValueError, KeyError, TypeError):
                pass
            ground = True
            mesh_anchor_delta = [999.0, 999.0]
            if b:
                center = (b[0] + b[1]) * .5
                mesh_anchor_delta = [abs(center.x - loc[0]), abs(center.y - loc[1])]
                if r == "relief":
                    mesh_anchor_delta[1] = abs(b[1].y - loc[1])
                    ground = mesh_anchor_delta[1] <= TOL
                else:
                    ground = abs(b[0].z - loc[2]) <= TOL
            mesh_xy_ok = max(mesh_anchor_delta) <= TOL
            aspect_ok = expected_size is not None and all(abs((size[j] / size[0]) - (expected_size[j] / expected_size[0])) <= max(.05 * (expected_size[j] / expected_size[0]), .01) for j in range(1, 3)) if b and expected_size and size[0] > 0 and expected_size[0] > 0 else False
            size_limit_ok = b is not None and all(size[j] <= target[j] * 1.25 for j in range(3))
            ok = b is not None and mesh_xy_ok and aspect_ok and size_limit_ok and ground
            row = {"root": name, "role": r, "anchor": key, "root_anchor_delta": delta, "mesh_anchor_delta": mesh_anchor_delta, "bounds": bj(b), "target_size": target, "expected_scaled_size": expected_size, "size_ratio_to_anchor": ratio, "aspect_preserved": aspect_ok, "size_limit": size_limit_ok, "grounding_or_backplane": ground, "ok": ok}; rows.append(row)
            if not ok: failures.append(row)
    a.metrics["placements"] = rows
    a.check("source.tripo_placements", not failures and all(len(by_role[r]) == c for r,c in ROLE_ORDER.items()), "all eight additions match anchor location, scale, and grounding/backplane tolerances", failures)


def parse_glb(path: Path) -> tuple[dict[str, Any], bytes]:
    raw = path.read_bytes(); total = struct.unpack_from("<I", raw, 8)[0]; pos = 12; doc = None; binary = b""
    while pos + 8 <= total:
        length, kind = struct.unpack_from("<II", raw, pos); payload = raw[pos+8:pos+8+length]; pos += 8 + length
        if kind == 0x4E4F534A: doc = json.loads(payload.decode("utf-8").rstrip(" \t\r\n\x00"))
        elif kind == 0x004E4942: binary += payload
    if not doc: raise ValueError("GLB JSON chunk missing")
    return doc, binary


def glb_json_pass(a: Audit) -> tuple[dict[str, Any] | None, bytes | None]:
    if not GLB.exists(): a.check("glb.file", False, f"missing {GLB}"); return None, None
    try: doc, binary = parse_glb(GLB)
    except Exception as exc: a.check("glb.file", False, f"parse failed: {exc}"); return None, None
    a.check("glb.header", str(doc.get("asset",{}).get("version","")).startswith("2."), "glTF 2.x header present")
    external = [x.get("uri") for x in doc.get("buffers",[]) + doc.get("images",[]) if x.get("uri") and not str(x["uri"]).startswith("data:")]
    forbidden = [str(x.get("name","")) for x in doc.get("nodes",[]) if any(t in n(str(x.get("name",""))) for t in ("camera","light","replacement_anchor")) or x.get("camera") is not None or "KHR_lights_punctual" in x.get("extensions",{})]
    child_indices = {child for node in doc.get("nodes", []) for child in node.get("children", [])}
    root_nodes = [x for i, x in enumerate(doc.get("nodes", [])) if i not in child_indices and str(x.get("name","")).upper().startswith("TRIPO_")]
    roots = [x.get("name","") for x in root_nodes]
    mats = doc.get("materials",[])
    a.metrics.update({"glb_file_bytes": GLB.stat().st_size, "glb_root_names": roots, "glb_material_count": len(mats)})
    a.check("glb.no_external_textures", not external, "all GLB buffers/images are embedded", external)
    a.check("glb.no_presentation_or_anchors", not forbidden and "REPLACEMENT_ANCHORS" not in [str(x.get("name","")) for x in doc.get("nodes",[])], "GLB has no cameras, lights, or replacement anchors", forbidden)
    root_roles = [role(str(x.get("name", "")) + " " + json.dumps(x.get("extras", {}))) for x in root_nodes]
    a.check("glb.tripo_roots", len(roots) == 8 and all(root_roles) and sorted(root_roles.count(r) for r in ROLE_ORDER) == sorted(ROLE_ORDER.values()), "GLB retains eight valid TRIPO asset roots", {"names": roots, "roles": root_roles})
    # POSITION accessor finite/bounds and primitive triangle count.
    tris = 0; finite_positions = True; low = high = None
    for mesh in doc.get("meshes",[]):
        for p in mesh.get("primitives",[]):
            acc = p.get("attributes",{}).get("POSITION")
            if acc is not None:
                ac = doc["accessors"][acc]; finite_positions &= all(finite(x) for x in ac.get("min",[])+ac.get("max",[]))
            idx = p.get("indices"); count = doc["accessors"][idx]["count"] if idx is not None else (doc["accessors"][acc]["count"] if acc is not None else 0); tris += int(count)//3
    a.metrics["glb_triangle_accessor_estimate"] = tris
    a.check("glb.positions_finite", finite_positions, f"POSITION accessor bounds are finite; indexed triangle estimate={tris}")
    a.check("glb.materials", bool(mats) and all("pbrMetallicRoughness" in m for m in mats), f"GLB PBR materials={len(mats)}")
    return doc, binary


def imported_pass(a: Audit) -> None:
    if not GLB.exists(): return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    try: result = bpy.ops.import_scene.gltf(filepath=str(GLB))
    except Exception as exc: a.check("import.gltf", False, f"import failed: {exc}"); return
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]; deps = bpy.context.evaluated_depsgraph_get(); tris = 0
    for o in meshes:
        ev = o.evaluated_get(deps); me = ev.to_mesh(); me.calc_loop_triangles(); tris += len(me.loop_triangles); ev.to_mesh_clear()
    unique_meshes = {}
    for o in meshes:
        unique_meshes[o.data.as_pointer()] = o.data
    unique_tris = 0
    for me in unique_meshes.values():
        me.calc_loop_triangles(); unique_tris += len(me.loop_triangles)
    ib = bounds(meshes); a.metrics.update({"imported_mesh_count": len(meshes), "imported_triangle_count": tris, "imported_bounds": bj(ib), "import_result": str(result)})
    a.metrics.update({"imported_unique_mesh_datablock_count": len(unique_meshes), "imported_unique_triangle_count": unique_tris})
    a.check("import.gltf_geometry", result == {"FINISHED"} and bool(meshes), f"fresh import produced {len(meshes)} mesh objects")
    src_tri = a.metrics.get("source_triangle_count"); accessor_estimate = a.metrics.get("glb_triangle_accessor_estimate")
    # Blender triangulates non-indexed polygon primitives during import; the
    # accessor estimate is therefore only diagnostic, while this fresh import
    # is the authoritative exported-GLB triangle count.
    a.metrics["glb_triangle_count"] = tris
    a.check("import.source_triangle_equality", src_tri == tris, f"source/fresh-GLB-import triangles={src_tri}/{tris} (accessor estimate={accessor_estimate})")
    a.check("import.glb_unique_triangle_equality", unique_tris == accessor_estimate, f"unique GLB mesh triangles={unique_tris}, accessor estimate={accessor_estimate}")
    imported_mats = len({slot.material.name for o in meshes for slot in o.material_slots if slot.material}); a.metrics["imported_material_count"] = imported_mats
    a.check("import.source_material_equality", imported_mats == a.metrics.get("source_material_count") == a.metrics.get("glb_material_count"), f"source/GLB-import materials={a.metrics.get('source_material_count')}/{a.metrics.get('glb_material_count')}/{imported_mats}")
    import_image_issues = [{"image": im.name, "size": list(im.size), "packed": bool(im.packed_file)} for im in bpy.data.images if im.type != "RENDER_RESULT" and (max(im.size) > 2048 or im.packed_file is None)]
    a.check("import.packed_textures", not import_image_issues, "fresh GLB import textures are packed and <=2048", import_image_issues)
    if a.source_bounds and ib:
        delta = max(abs(a.source_bounds[k][j]-ib[k][j]) for k in (0,1) for j in range(3)); a.metrics["source_import_bounds_delta"] = delta
        a.check("import.world_bounds_match", delta <= .8, f"source/import world AABB max delta={delta:.4f}m")


def archive_hash_pass(a: Audit) -> None:
    # The archive manifest is owned by the parent pipeline and intentionally
    # lives beside the preserved GLBs, not in the validation output folder.
    manifests = [ROOT / "art-library/environment/revolution-square/source/tripo/asset-manifest.json"]
    entries = []
    for path in manifests:
        try:
            doc = json.loads(path.read_text(encoding="utf-8-sig"))
            def walk(x: Any):
                if isinstance(x, dict):
                    archive_name = x.get("archive_path") or x.get("path") or x.get("file")
                    if x.get("sha256") and archive_name: entries.append((archive_name, x["sha256"], str(path)))
                    for v in x.values(): walk(v)
                elif isinstance(x, list):
                    for v in x: walk(v)
            walk(doc)
        except Exception: pass
    if not entries:
        a.check("archive.hashes", False, "parent archive manifest not present yet", warning=True); return
    bad = []
    for rel, expected, _ in entries:
        candidates = [Path(str(rel)), ROOT / str(rel), OUT / Path(str(rel)).name]
        found = next((p for p in candidates if p.exists()), None)
        if not found or hashlib.sha256(found.read_bytes()).hexdigest().lower() != str(expected).lower(): bad.append({"path": str(rel), "found": str(found) if found else None})
    a.check("archive.hashes", len(entries) == 5 and not bad, f"verified {len(entries)} parent-manifest original hashes (expected 5)", {"issues": bad, "entry_count": len(entries)})


def png_pass(a: Audit) -> None:
    paths = [ROOT/f"art-library/environment/revolution-square/references/revolution-square-{x}-v2.png" for x in ("hero","top")]
    paths.append(ROOT / "art-library/environment/revolution-square/references/revolution-square-addons-v2.png")
    rows = []
    for p in paths:
        ok = False; size = None
        try:
            raw = p.read_bytes(); ok = raw[:8] == b"\x89PNG\r\n\x1a\n" and raw[12:16] == b"IHDR" and len(raw) >= 24; size = list(struct.unpack(">II", raw[16:24])) if ok else None
        except OSError: pass
        rows.append({"path": str(p), "valid": ok, "size": size})
    a.check("previews.canonical_v2", all(x["valid"] for x in rows), "canonical hero/top/detail V2 PNGs are valid", rows)


def main() -> int:
    a = Audit(); a.lines.append("Revolution Square V2 addon validation started")
    try:
        source_pass(a); glb_json_pass(a); imported_pass(a); archive_hash_pass(a); png_pass(a)
    except Exception as exc:
        a.check("validator.exception", False, str(exc), {"traceback": traceback.format_exc()})
    finally:
        a.write()
    return 1 if a.failed else 0


if __name__ == "__main__": sys.exit(main())
