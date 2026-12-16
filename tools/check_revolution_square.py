"""Independent Blender/GLB audit for the Revolution Square art scene.

Run from the repository with Blender 4.5 or newer:

    blender -b --python-exit-code 1 --python tools/check_revolution_square.py

The audit opens the source file and imports the exported GLB into a fresh
temporary Blender scene.  It never saves either scene.  The builder may add
semantic custom properties, but the checks also use conservative name and
collection fallbacks so the audit does not depend on every primitive's name.
"""

from __future__ import annotations

import json
import math
import re
import struct
import sys
import traceback
from pathlib import Path
from typing import Any, Iterable

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[1]
SOURCE_BLEND = ROOT / "art-library" / "environment" / "revolution-square" / "source" / "revolution-square-v1.blend"
GLB_PATH = ROOT / "assets" / "environment" / "revolution-square" / "revolution-square-v1.glb"
ARTIFACT_DIR = ROOT / "artifacts" / "revolution-square-2026-11-26"
JSON_PATH = ARTIFACT_DIR / "validation.json"
LOG_PATH = ARTIFACT_DIR / "validation.log"

REQUIRED_COLLECTIONS = (
    "FLOOR_ARCHITECTURE",
    "BUILDINGS",
    "PROPS",
    "DECOR",
    "REPLACEMENT_ANCHORS",
    "PRESENTATION",
)
NON_RENDER_COLLECTIONS = {"PRESENTATION", "REPLACEMENT_ANCHORS"}
TOLERANCE = 0.35
GLB_BOUNDS_TOLERANCE = 0.60


def finite(value: Any) -> bool:
    try:
        return math.isfinite(float(value))
    except (TypeError, ValueError):
        return False


def vec3(value: Iterable[float]) -> list[float]:
    return [float(value[0]), float(value[1]), float(value[2])]


def norm(value: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", value.lower()).strip("_")


def matches(value: str, *tokens: str) -> bool:
    text = norm(value)
    return any(norm(token) in text for token in tokens)


def collection_ancestors(collection: bpy.types.Collection) -> set[str]:
    names = {collection.name}
    pending = [collection]
    while pending:
        child = pending.pop()
        for parent in bpy.data.collections:
            if any(candidate == child for candidate in parent.children):
                if parent.name not in names:
                    names.add(parent.name)
                    pending.append(parent)
    return names


def object_collection_names(obj: bpy.types.Object) -> set[str]:
    names: set[str] = set()
    for collection in obj.users_collection:
        names.update(collection_ancestors(collection))
    return names


def is_non_render(obj: bpy.types.Object) -> bool:
    names = object_collection_names(obj)
    if names & NON_RENDER_COLLECTIONS:
        return True
    if obj.hide_render:
        return True
    for key in ("non_render", "nonrender", "export_exclude", "exclude_from_export", "replacement_anchor"):
        if bool(obj.get(key, False)):
            return True
    return False


def object_aabb(obj: bpy.types.Object) -> tuple[Vector, Vector] | None:
    if obj.type != "MESH" or not obj.bound_box:
        return None
    corners = [obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
    low = Vector((min(c[i] for c in corners) for i in range(3)))
    high = Vector((max(c[i] for c in corners) for i in range(3)))
    return low, high


def union_aabb(objects: Iterable[bpy.types.Object], *, include_non_render: bool = False) -> tuple[Vector, Vector] | None:
    lows: list[Vector] = []
    highs: list[Vector] = []
    for obj in objects:
        if obj.type != "MESH" or (not include_non_render and is_non_render(obj)):
            continue
        bounds = object_aabb(obj)
        if bounds is None:
            continue
        lows.append(bounds[0])
        highs.append(bounds[1])
    if not lows:
        return None
    return (
        Vector((min(v[i] for v in lows) for i in range(3))),
        Vector((max(v[i] for v in highs) for i in range(3))),
    )


def bounds_json(bounds: tuple[Vector, Vector] | None) -> dict[str, Any] | None:
    if bounds is None:
        return None
    low, high = bounds
    return {"min": vec3(low), "max": vec3(high), "size": vec3(high - low)}


def horizontal_overlap(a: tuple[Vector, Vector], b: tuple[Vector, Vector]) -> tuple[float, float]:
    return max(0.0, min(a[1].x, b[1].x) - max(a[0].x, b[0].x)), max(0.0, min(a[1].y, b[1].y) - max(a[0].y, b[0].y))


class Audit:
    def __init__(self) -> None:
        self.checks: list[dict[str, Any]] = []
        self.lines: list[str] = []
        self.metrics: dict[str, Any] = {}
        self.source_bounds: tuple[Vector, Vector] | None = None
        self.anchor_rows: list[dict[str, Any]] = []

    def log(self, message: str) -> None:
        self.lines.append(message)
        print(message, flush=True)

    def check(self, check_id: str, ok: bool, detail: str, *, severity: str = "error", data: Any = None) -> bool:
        status = "passed" if ok else ("warning" if severity == "warning" else "failed")
        row: dict[str, Any] = {"id": check_id, "status": status, "detail": detail}
        if data is not None:
            row["data"] = data
        self.checks.append(row)
        self.log(f"[{status.upper()}] {check_id}: {detail}")
        return ok

    @property
    def failed(self) -> bool:
        return any(row["status"] == "failed" for row in self.checks)

    def write_artifacts(self) -> None:
        ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
        report = {
            "schema": "revolution-square-validation.v1",
            "scene": "revolution-square-v1",
            "source_blend": str(SOURCE_BLEND),
            "glb": str(GLB_PATH),
            "overall": "failed" if self.failed else "passed",
            "checks": self.checks,
            "metrics": self.metrics,
            "tripo_anchors": self.anchor_rows,
        }
        text = json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
        # Verify the serialized artifact immediately.  This catches transport
        # corruption and replacement characters before the report is handed off.
        parsed = json.loads(text)
        roundtrip = json.dumps(parsed, ensure_ascii=False)
        if "\ufffd" in roundtrip or re.search(r"\?{2,}", roundtrip):
            raise RuntimeError("validation JSON contains replacement/corrupted characters")
        JSON_PATH.write_text(text, encoding="utf-8")
        LOG_PATH.write_text("\n".join(self.lines) + "\n", encoding="utf-8")


def mesh_objects(*, include_non_render: bool = False) -> list[bpy.types.Object]:
    result = []
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH" and (include_non_render or not is_non_render(obj)):
            result.append(obj)
    return result


def evaluated_geometry(audit: Audit) -> tuple[int, int, list[str]]:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    triangle_count = 0
    vertex_count = 0
    material_names: set[str] = set()
    bad_objects: list[str] = []
    for obj in mesh_objects():
        evaluated = obj.evaluated_get(depsgraph)
        mesh = None
        try:
            mesh = evaluated.to_mesh()
            mesh.calc_loop_triangles()
            triangle_count += len(mesh.loop_triangles)
            vertex_count += len(mesh.vertices)
            material_names.update(material.name for material in obj.data.materials if material)
            for vertex in mesh.vertices:
                world = evaluated.matrix_world @ vertex.co
                if not all(finite(component) for component in world):
                    bad_objects.append(obj.name)
                    break
        finally:
            if mesh is not None:
                evaluated.to_mesh_clear()
    audit.metrics["source_triangle_count"] = triangle_count
    audit.metrics["source_vertex_count"] = vertex_count
    audit.metrics["source_material_count"] = len(material_names)
    audit.check("source.evaluated_geometry_finite", not bad_objects, "all evaluated renderable mesh coordinates are finite", data={"objects": bad_objects})
    audit.check("source.evaluated_triangle_budget", triangle_count < 250_000, f"evaluated renderable triangles={triangle_count}, budget<250000")
    return triangle_count, vertex_count, bad_objects


def validate_collections(audit: Audit) -> None:
    missing = [name for name in REQUIRED_COLLECTIONS if bpy.data.collections.get(name) is None]
    audit.metrics["collections"] = sorted(collection.name for collection in bpy.data.collections)
    audit.check("source.required_collections", not missing, "required semantic collections are present", data={"missing": missing})

    buildings = [obj for obj in bpy.context.scene.objects if obj.type == "MESH" and "BUILDINGS" in object_collection_names(obj) and not is_non_render(obj)]
    props = [obj for obj in bpy.context.scene.objects if obj.type == "MESH" and (object_collection_names(obj) & {"PROPS", "DECOR"}) and not is_non_render(obj)]
    audit.metrics["building_mesh_objects"] = len(buildings)
    audit.metrics["prop_decor_mesh_objects"] = len(props)
    audit.check("source.meaningful_buildings", bool(buildings), "BUILDINGS contains renderable building geometry", data={"objects": [obj.name for obj in buildings[:40]]})
    audit.check("source.meaningful_props", len(props) >= 3, "PROPS/DECOR contains at least three renderable prop/decor meshes", data={"objects": [obj.name for obj in props[:80]]})


def validate_presentation(audit: Audit) -> None:
    cameras = [obj for obj in bpy.context.scene.objects if obj.type == "CAMERA"]
    lights = [obj for obj in bpy.context.scene.objects if obj.type == "LIGHT"]
    audit.metrics["camera_count"] = len(cameras)
    audit.metrics["light_count"] = len(lights)
    audit.check("source.presentation_cameras", len(cameras) >= 3, f"scene has {len(cameras)} cameras, expected at least 3")
    audit.check("source.presentation_lights", len(lights) >= 3, f"scene has {len(lights)} lights, expected at least 3")


def validate_images(audit: Audit) -> None:
    candidates = []
    preview_roots = [SOURCE_BLEND.parent.parent, ARTIFACT_DIR]
    seen: set[Path] = set()
    for preview_root in preview_roots:
        if not preview_root.exists():
            continue
        for path in preview_root.rglob("*.png"):
            if path in seen or "references" in path.parts or "concept" in path.stem.lower():
                continue
            seen.add(path)
            candidates.append(path)
    rows = []
    for path in sorted(candidates):
        row: dict[str, Any] = {"path": str(path), "valid": False}
        try:
            raw = path.read_bytes()
            if raw[:8] != b"\x89PNG\r\n\x1a\n" or len(raw) < 24 or raw[12:16] != b"IHDR":
                raise ValueError("invalid PNG signature/IHDR")
            width, height = struct.unpack(">II", raw[16:24])
            if width <= 0 or height <= 0:
                raise ValueError("PNG dimensions are not positive")
            row.update(valid=True, width=width, height=height)
        except (OSError, ValueError, struct.error) as exc:
            row["error"] = str(exc)
        rows.append(row)
    valid = [row for row in rows if row.get("valid")]
    audit.metrics["preview_images"] = rows
    audit.check("source.preview_pngs", len(valid) >= 3, f"found {len(valid)} valid preview PNGs, expected at least 3", data={"candidates": rows})


def validate_external_images(audit: Audit) -> None:
    missing = []
    checked = 0
    for image in bpy.data.images:
        if image.source != "FILE" or image.packed_file is not None:
            continue
        filepath = image.filepath
        if not filepath:
            continue
        checked += 1
        absolute = Path(bpy.path.abspath(filepath))
        if "<UDIM>" in str(absolute):
            matches_found = list(absolute.parent.glob(absolute.name.replace("<UDIM>", "*")))
            if not matches_found:
                missing.append({"image": image.name, "path": str(absolute)})
        elif not absolute.exists():
            missing.append({"image": image.name, "path": str(absolute)})
    audit.metrics["external_image_count"] = checked
    audit.check("source.external_images", not missing, "all file images are packed or resolve on disk", data={"missing": missing})


def tagged_or_named_objects(collection_name: str, *tokens: str) -> list[bpy.types.Object]:
    result = []
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or collection_name not in object_collection_names(obj):
            continue
        role = str(obj.get("surface_role", obj.get("role", "")))
        if matches(obj.name, *tokens) or matches(role, *tokens):
            result.append(obj)
    return result


def surface_bounds(objects: list[bpy.types.Object]) -> tuple[Vector, Vector] | None:
    return union_aabb(objects)


def validate_floor_layout(audit: Audit) -> list[bpy.types.Object]:
    floor_objects = [obj for obj in bpy.context.scene.objects if obj.type == "MESH" and "FLOOR_ARCHITECTURE" in object_collection_names(obj) and not is_non_render(obj)]
    upper = tagged_or_named_objects("FLOOR_ARCHITECTURE", "upper_floor", "central_platform", "upper_platform", "main_floor")
    lower = tagged_or_named_objects("FLOOR_ARCHITECTURE", "lower_floor", "lower_platform")
    apron = tagged_or_named_objects("FLOOR_ARCHITECTURE", "apron", "front_apron")
    ramps = tagged_or_named_objects("FLOOR_ARCHITECTURE", "ramp")
    # A ramp may be authored as one logical body plus several planks.  Count
    # logical ramp bodies, not every decorative sub-mesh with "Ramp" in its
    # name; the current builder uses RampA/RampCenter/RampB for those bodies.
    logical_ramps = [obj for obj in ramps if not matches(obj.name, "ramp_plank", "ramp_board", "ramp_slat")]
    if logical_ramps:
        ramps = logical_ramps

    # Geometry fallbacks use the expected size/elevation and only run if the
    # builder did not provide a semantic name/property.
    if not upper:
        upper = [obj for obj in floor_objects if (bounds := object_aabb(obj)) and abs(bounds[1].z - 1.45) <= 0.65 and abs((bounds[1].x - bounds[0].x) - 30.0) <= 1.0 and abs((bounds[1].y - bounds[0].y) - 30.0) <= 1.0]
    if not lower:
        lower = [obj for obj in floor_objects if (bounds := object_aabb(obj)) and abs(bounds[1].z - 0.25) <= 0.65 and abs((bounds[1].x - bounds[0].x) - 30.0) <= 1.0 and abs((bounds[1].y - bounds[0].y) - 30.0) <= 1.0]
    if not apron:
        apron = [obj for obj in floor_objects if (bounds := object_aabb(obj)) and abs((bounds[1].x - bounds[0].x) - 12.0) <= 0.75 and (bounds[1].y - bounds[0].y) <= 5.0]

    def check_surface(check_id: str, objects: list[bpy.types.Object], top: float, label: str) -> None:
        bounds = surface_bounds(objects)
        observed = bounds_json(bounds)
        if bounds is None:
            audit.check(check_id, False, f"{label} surface was not discoverable", data={"objects": []})
            return
        low, high = bounds
        size_ok = abs(high.x - low.x - 30.0) <= 0.5 and abs(high.y - low.y - 30.0) <= 0.5
        top_ok = abs(high.z - top) <= 0.25
        audit.check(check_id, size_ok and top_ok, f"{label} surface size/top observed={observed}", data={"objects": [obj.name for obj in objects], "expected_size": [30.0, 30.0], "expected_top": top})

    check_surface("layout.upper_floor", upper, 1.45, "upper 30x30")
    check_surface("layout.lower_floor", lower, 0.25, "lower 30x30")

    apron_bounds = surface_bounds(apron)
    apron_ok = apron_bounds is not None and abs(apron_bounds[1].x - apron_bounds[0].x - 12.0) <= 0.5
    audit.check("layout.apron_width", apron_ok, f"front apron width observed={bounds_json(apron_bounds)}", data={"objects": [obj.name for obj in apron], "expected_width": 12.0})

    ramp_data = []
    for obj in ramps:
        bounds = object_aabb(obj)
        if bounds is None:
            continue
        ramp_data.append({"object": obj, "bounds": bounds, "center_x": (bounds[0].x + bounds[1].x) * 0.5})
    ramp_data.sort(key=lambda row: row["center_x"])
    positions = [float(row["center_x"]) for row in ramp_data]
    expected = [-10.5, 0.0, 10.5]
    ramps_ok = len(ramp_data) == 3 and all(abs(actual - wanted) <= 0.75 for actual, wanted in zip(positions, expected))
    spans_ok = all(row["bounds"][0].z <= 0.45 and row["bounds"][1].z >= 1.25 for row in ramp_data)
    audit.check("layout.three_ramps", ramps_ok and spans_ok, f"found {len(ramp_data)} ramps at x={positions}; expected [-10.5,0,10.5]", data={"ramps": [{"object": row["object"].name, "bounds": bounds_json(row["bounds"])} for row in ramp_data]})

    # Props/decor are the likely obstruction source.  FLOOR_ARCHITECTURE
    # walls remain art-only and are deliberately not treated as game collision.
    blockers: list[dict[str, Any]] = []
    other_props = [obj for obj in bpy.context.scene.objects if obj.type == "MESH" and object_collection_names(obj) & {"PROPS", "DECOR"} and not is_non_render(obj)]
    for row in ramp_data:
        low, high = row["bounds"]
        x_mid = row["center_x"]
        for y, label in ((low.y, "upper_landing"), (high.y, "lower_landing")):
            landing = (Vector((x_mid - 2.3, y - 1.0, -0.1)), Vector((x_mid + 2.3, y + 1.0, 2.0)))
            for obj in other_props:
                bounds = object_aabb(obj)
                if bounds is None:
                    continue
                x_overlap, y_overlap = horizontal_overlap(bounds, landing)
                if x_overlap > 0.15 and y_overlap > 0.15 and bounds[0].z < 1.9:
                    blockers.append({"ramp": row["object"].name, "landing": label, "object": obj.name, "bounds": bounds_json(bounds)})
    audit.check("layout.landings_clear", not blockers, "three ramp landing zones are clear of prop/decor meshes", data={"blockers": blockers})
    audit.check("layout.art_walls_not_physics", True, "grounding walls are audited as art geometry only; physics collision is out of scope", severity="warning")
    audit.metrics["floor_objects"] = [obj.name for obj in floor_objects]
    return [row["object"] for row in ramp_data]


def validate_paving_top_normals(audit: Audit) -> None:
    """Ensure the logical paving shells have outward-facing top surfaces.

    This is intentionally limited to the three named paving meshes.  It
    catches an inward face winding that can be hidden by a separate export
    backing mesh, without asserting winding on every decorative primitive.
    """
    rows = []
    all_ok = True
    for name in ("UpperPaving_LogicalMesh", "LowerPaving_LogicalMesh", "ApronPaving_LogicalMesh"):
        obj = bpy.data.objects.get(name)
        if obj is None or obj.type != "MESH" or not obj.data.vertices or not obj.data.polygons:
            all_ok = False
            rows.append({"object": name, "status": "missing_or_not_mesh"})
            continue
        top_z = max((obj.matrix_world @ vertex.co).z for vertex in obj.data.vertices)
        top_faces = []
        for polygon in obj.data.polygons:
            center_z = (obj.matrix_world @ polygon.center).z
            normal_z = (obj.matrix_world.to_3x3() @ polygon.normal).z
            if abs(center_z - top_z) <= 0.02:
                top_faces.append(normal_z)
        upward = sum(1 for normal_z in top_faces if normal_z > 0.8)
        object_ok = bool(top_faces) and upward == len(top_faces)
        all_ok = all_ok and object_ok
        rows.append({"object": name, "top_z": top_z, "top_face_count": len(top_faces), "upward_top_faces": upward, "status": "passed" if object_ok else "inward_or_missing_top_faces"})
    audit.check("layout.logical_paving_top_normals", all_ok, "logical paving top faces point upward (+Z)", data={"meshes": rows})


def anchor_status(obj: bpy.types.Object) -> str:
    for key in ("status", "replacement_status", "asset_status"):
        if obj.get(key):
            return str(obj[key])
    return "待 Tripo / replacement marker"


def validate_anchors(audit: Audit) -> None:
    anchors = [obj for obj in bpy.context.scene.objects if obj.type in {"EMPTY", "MESH", "CURVE", "FONT"} and "REPLACEMENT_ANCHORS" in object_collection_names(obj)]
    for obj in anchors:
        dimensions = obj.dimensions
        for key in ("suggested_dimensions", "recommended_dimensions", "tripo_dimensions"):
            value = obj.get(key)
            if isinstance(value, (list, tuple)) and len(value) == 3 and all(finite(component) for component in value):
                dimensions = Vector(value)
                break
        self_non_render = is_non_render(obj)
        row = {
            "name": obj.name,
            "location": vec3(obj.matrix_world.translation),
            "suggested_dimensions": vec3(dimensions),
            "status": anchor_status(obj),
            "non_render": self_non_render,
        }
        audit.anchor_rows.append(row)
    audit.metrics["anchor_count"] = len(anchors)
    audit.check("source.tripo_anchors", bool(anchors), "REPLACEMENT_ANCHORS contains replacement markers", data={"count": len(anchors)})
    audit.check("source.tripo_anchors_nonrender", bool(anchors) and all(row["non_render"] for row in audit.anchor_rows), "all replacement markers are non-rendering", data={"anchors": audit.anchor_rows})


def source_pass(audit: Audit) -> None:
    if not SOURCE_BLEND.exists():
        audit.check("source.file", False, f"source blend is missing: {SOURCE_BLEND}")
        return
    try:
        bpy.ops.wm.open_mainfile(filepath=str(SOURCE_BLEND), load_ui=False)
        audit.check("source.file", True, f"opened {SOURCE_BLEND}")
    except Exception as exc:  # Blender reports the useful traceback in stdout too.
        audit.check("source.file", False, f"failed to open source blend: {exc}")
        return
    audit.source_bounds = union_aabb(mesh_objects())
    audit.metrics["source_scene_aabb"] = bounds_json(audit.source_bounds)
    validate_collections(audit)
    evaluated_geometry(audit)
    validate_presentation(audit)
    validate_images(audit)
    validate_external_images(audit)
    validate_floor_layout(audit)
    validate_paving_top_normals(audit)
    validate_anchors(audit)


def read_glb(path: Path) -> tuple[dict[str, Any], bytes, list[str]]:
    raw = path.read_bytes()
    if len(raw) < 20 or raw[:4] != b"glTF":
        raise ValueError("not a GLB file")
    version, total_length = struct.unpack_from("<II", raw, 4)
    if version != 2 or total_length > len(raw):
        raise ValueError(f"invalid GLB header version={version} length={total_length}/{len(raw)}")
    offset = 12
    json_doc: dict[str, Any] | None = None
    bins: list[bytes] = []
    chunks: list[str] = []
    while offset + 8 <= total_length:
        length, kind = struct.unpack_from("<II", raw, offset)
        payload = raw[offset + 8 : offset + 8 + length]
        offset += 8 + length
        if kind == 0x4E4F534A:
            json_doc = json.loads(payload.decode("utf-8").rstrip(" \t\r\n\x00"))
            chunks.append(f"JSON:{length}")
        elif kind == 0x004E4942:
            bins.append(payload)
            chunks.append(f"BIN:{length}")
    if json_doc is None:
        raise ValueError("GLB has no JSON chunk")
    return json_doc, b"".join(bins), chunks


def glb_accessor_values(doc: dict[str, Any], binary: bytes, accessor: dict[str, Any]) -> tuple[list[float], int]:
    component_sizes = {5126: 4, 5125: 4, 5123: 2, 5121: 1}
    component_count = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}.get(accessor.get("type"), 0)
    component_size = component_sizes.get(accessor.get("componentType"), 0)
    count = int(accessor.get("count", 0))
    if component_count == 0 or component_size == 0 or count <= 0:
        return [], 0
    view_index = accessor.get("bufferView")
    if view_index is None:
        return [], 0
    view = doc.get("bufferViews", [])[view_index]
    start = int(view.get("byteOffset", 0)) + int(accessor.get("byteOffset", 0))
    stride = int(view.get("byteStride", component_count * component_size))
    values: list[float] = []
    if accessor.get("componentType") != 5126:
        return values, count * component_count
    for index in range(count):
        row_start = start + index * stride
        row_end = row_start + component_count * component_size
        if row_end > len(binary):
            raise ValueError("accessor exceeds GLB binary chunk")
        values.extend(struct.unpack_from("<" + "f" * component_count, binary, row_start))
    return values, count * component_count


def validate_glb_json(audit: Audit) -> tuple[dict[str, Any] | None, bytes | None]:
    if not GLB_PATH.exists():
        audit.check("glb.file", False, f"exported GLB is missing: {GLB_PATH}")
        return None, None
    try:
        doc, binary, chunks = read_glb(GLB_PATH)
    except Exception as exc:
        audit.check("glb.file", False, f"failed to parse GLB: {exc}")
        return None, None
    asset_version = str(doc.get("asset", {}).get("version", ""))
    audit.metrics["glb_file_size_bytes"] = GLB_PATH.stat().st_size
    audit.metrics["glb_chunks"] = chunks
    audit.check("glb.header", asset_version.startswith("2."), f"glTF asset.version={asset_version!r}")

    missing_buffers = []
    for index, buffer in enumerate(doc.get("buffers", [])):
        uri = buffer.get("uri")
        if uri and not str(uri).startswith("data:"):
            candidate = GLB_PATH.parent / str(uri)
            if not candidate.exists():
                missing_buffers.append({"buffer": index, "uri": uri})
    for index, view in enumerate(doc.get("bufferViews", [])):
        start = int(view.get("byteOffset", 0))
        length = int(view.get("byteLength", 0))
        if start < 0 or length < 0 or start + length > len(binary):
            missing_buffers.append({"bufferView": index, "range": [start, length], "binary_bytes": len(binary)})
    audit.check("glb.buffers", not missing_buffers, "GLB buffers and bufferViews are present and in range", data={"issues": missing_buffers})

    missing_images = []
    for index, image in enumerate(doc.get("images", [])):
        uri = image.get("uri")
        if uri and not str(uri).startswith("data:"):
            candidate = GLB_PATH.parent / str(uri)
            if not candidate.exists():
                missing_images.append({"image": index, "uri": uri})
        view_index = image.get("bufferView")
        if view_index is not None and (view_index < 0 or view_index >= len(doc.get("bufferViews", []))):
            missing_images.append({"image": index, "bufferView": view_index})
    audit.check("glb.images", not missing_images, "GLB images use embedded data or existing external files", data={"issues": missing_images})

    finite_positions = True
    glb_bounds: tuple[Vector, Vector] | None = None
    for mesh in doc.get("meshes", []):
        for primitive in mesh.get("primitives", []):
            accessor_index = primitive.get("attributes", {}).get("POSITION")
            if accessor_index is None:
                continue
            try:
                values, _ = glb_accessor_values(doc, binary, doc["accessors"][accessor_index])
            except Exception as exc:
                finite_positions = False
                audit.log(f"[FAILED] glb.position_accessor: {exc}")
                continue
            for offset in range(0, len(values), 3):
                point = Vector(values[offset : offset + 3])
                if len(point) != 3 or not all(finite(component) for component in point):
                    finite_positions = False
                    continue
                if glb_bounds is None:
                    glb_bounds = (point.copy(), point.copy())
                else:
                    glb_bounds = (Vector((min(glb_bounds[0][i], point[i]) for i in range(3))), Vector((max(glb_bounds[1][i], point[i]) for i in range(3))))
    audit.check("glb.positions_finite", finite_positions, "GLB POSITION accessors contain finite coordinates", data={"bounds": bounds_json(glb_bounds)})

    material_issues = []
    materials = doc.get("materials", [])
    for index, material in enumerate(materials):
        pbr = material.get("pbrMetallicRoughness", {})
        if not pbr:
            material_issues.append({"material": index, "issue": "missing pbrMetallicRoughness"})
            continue
        roughness = pbr.get("roughnessFactor", 1.0)
        base_color = pbr.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])
        if not finite(roughness) or not 0.0 <= float(roughness) <= 1.0 or len(base_color) != 4 or not all(finite(value) for value in base_color):
            material_issues.append({"material": index, "issue": "invalid baseColorFactor/roughnessFactor"})
    audit.metrics["glb_material_count"] = len(materials)
    audit.check("glb.materials", bool(materials) and not material_issues, f"GLB has {len(materials)} PBR materials with finite base colors/roughness", data={"issues": material_issues})

    bad_nodes = []
    forbidden = ("camera", "light", "tripo", "anchor", "replacement", "text")
    for node in doc.get("nodes", []):
        name = str(node.get("name", ""))
        if any(token in norm(name) for token in forbidden) or "camera" in node or "extensions" in node and "KHR_lights_punctual" in node.get("extensions", {}):
            bad_nodes.append(name or "<unnamed>")
    audit.check("glb.no_presentation_or_anchors", not bad_nodes, "GLB node graph excludes cameras, lights, text, and replacement anchors", data={"forbidden_nodes": bad_nodes})
    audit.metrics["glb_mesh_count"] = len(doc.get("meshes", []))
    audit.metrics["glb_bounds_accessor_space"] = bounds_json(glb_bounds)
    return doc, binary


def imported_glb_pass(audit: Audit) -> None:
    if not GLB_PATH.exists():
        audit.check("import.file", False, "cannot re-import a missing GLB")
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    before = set(bpy.data.objects)
    try:
        result = bpy.ops.import_scene.gltf(filepath=str(GLB_PATH))
        if result != {"FINISHED"}:
            audit.check("import.gltf", False, f"Blender glTF importer returned {result}")
            return
    except Exception as exc:
        audit.check("import.gltf", False, f"Blender glTF import failed: {exc}")
        return
    imported = [obj for obj in bpy.data.objects if obj not in before]
    meshes = [obj for obj in imported if obj.type == "MESH"]
    cameras = [obj for obj in imported if obj.type == "CAMERA"]
    lights = [obj for obj in imported if obj.type == "LIGHT"]
    bounds = union_aabb(meshes, include_non_render=True)
    triangles = 0
    bad_coords = []
    for obj in meshes:
        evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        mesh = evaluated.to_mesh()
        try:
            mesh.calc_loop_triangles()
            triangles += len(mesh.loop_triangles)
            for vertex in mesh.vertices:
                point = obj.matrix_world @ vertex.co
                if not all(finite(component) for component in point):
                    bad_coords.append(obj.name)
                    break
        finally:
            evaluated.to_mesh_clear()
    materials = sorted({slot.material.name for obj in meshes for slot in obj.material_slots if slot.material})
    audit.metrics.update({"imported_mesh_count": len(meshes), "imported_triangle_count": triangles, "imported_material_count": len(materials), "imported_scene_aabb": bounds_json(bounds)})
    audit.check("import.gltf_geometry", bool(meshes) and not bad_coords, f"re-imported {len(meshes)} mesh objects with finite coordinates", data={"bad_objects": bad_coords})
    audit.check("import.gltf_materials", bool(materials), f"re-imported material count={len(materials)}, expected nonzero")
    audit.check("import.no_presentation_or_anchors", not cameras and not lights and not any(any(token in norm(obj.name) for token in ("tripo", "anchor", "replacement", "text")) for obj in imported), "re-imported GLB contains no presentation/anchor objects", data={"cameras": len(cameras), "lights": len(lights)})
    if audit.source_bounds is not None and bounds is not None:
        source_low, source_high = audit.source_bounds
        imported_low, imported_high = bounds
        delta = max(max(abs(source_low[i] - imported_low[i]), abs(source_high[i] - imported_high[i])) for i in range(3))
        audit.metrics["source_import_bounds_delta"] = delta
        audit.check("import.bounds_match_source", delta <= GLB_BOUNDS_TOLERANCE, f"source/imported AABB max delta={delta:.4f}m, tolerance={GLB_BOUNDS_TOLERANCE}m", data={"source": bounds_json(audit.source_bounds), "imported": bounds_json(bounds)})
    else:
        audit.check("import.bounds_match_source", False, "source or imported renderable AABB unavailable")


def main() -> int:
    audit = Audit()
    audit.log("Revolution Square independent validation started")
    try:
        source_pass(audit)
        validate_glb_json(audit)
        imported_glb_pass(audit)
    except Exception as exc:
        audit.check("validator.unhandled_exception", False, f"unhandled validator exception: {exc}", data={"traceback": traceback.format_exc()})
    finally:
        audit.metrics["source_aabb"] = bounds_json(audit.source_bounds)
        audit.write_artifacts()
    audit.log(f"Overall: {'FAILED' if audit.failed else 'PASSED'}")
    return 1 if audit.failed else 0


if __name__ == "__main__":
    sys.exit(main())
