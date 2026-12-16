"""Build the editable Revolution Square Blender scene and export its game GLB."""
from __future__ import annotations

import argparse
import importlib.util
import json
import math
import random
import shutil
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIR = ROOT / "art-library/environment/revolution-square/source"
ASSET_DIR = ROOT / "assets/environment/revolution-square"
ARTIFACT_DIR = ROOT / "artifacts/revolution-square-2026-11-26"
REFERENCE_DIR = ROOT / "art-library/environment/revolution-square/references"
RNG = random.Random(20261126)
COLLECTIONS = ("FLOOR_ARCHITECTURE", "BUILDINGS", "PROPS", "DECOR", "REPLACEMENT_ANCHORS", "PRESENTATION")


def mat(name, color, roughness=0.82, metallic=0.0):
    material = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    material.use_nodes = True
    bsdf = material.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return material


def make_materials():
    return {
        "wood": mat("Wood_PaintedWarm", (0.38, 0.16, 0.055), 0.86),
        "wood_dark": mat("Wood_DarkEdges", (0.19, 0.065, 0.025), 0.9),
        "wood_light": mat("Wood_LightTrim", (0.72, 0.38, 0.12), 0.82),
        "stone": mat("Stone_Warm", (0.61, 0.43, 0.27), 0.95),
        "stone_light": mat("Stone_LightFaces", (0.78, 0.59, 0.39), 0.93),
        "stone_tile_a": mat("Stone_TileA", (0.68, 0.50, 0.34), 0.96),
        "stone_tile_b": mat("Stone_TileB", (0.72, 0.54, 0.37), 0.96),
        "stone_tile_c": mat("Stone_TileC", (0.65, 0.47, 0.32), 0.96),
        "navy": mat("Cloth_Navy", (0.055, 0.14, 0.25), 0.91),
        "red": mat("Cloth_RevolutionRed", (0.56, 0.07, 0.055), 0.9),
        "ivory": mat("Cloth_Ivory", (0.87, 0.72, 0.51), 0.91),
        "gold": mat("Trim_OldGold", (0.86, 0.50, 0.12), 0.72, 0.12),
        "teal": mat("Window_Teal", (0.08, 0.26, 0.28), 0.9),
        "metal": mat("Metal_Dulled", (0.28, 0.30, 0.27), 0.72, 0.35),
        "water": mat("Water_Blue", (0.07, 0.36, 0.52), 0.45),
        "sky": mat("Backdrop_Sky", (0.29, 0.54, 0.72), 1.0),
        "black": mat("Window_Shadow", (0.018, 0.025, 0.03), 1.0),
    }


def collection(name):
    col = bpy.data.collections.get(name)
    if not col:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for name in COLLECTIONS:
        collection(name)


def link_to(obj, col):
    for old in list(obj.users_collection):
        old.objects.unlink(obj)
    col.objects.link(obj)
    return obj


def bevel(obj, amount=0.08, segments=2):
    mod = obj.modifiers.new("Soft puppet bevel", "BEVEL")
    mod.width = amount
    mod.segments = segments
    mod.limit_method = "ANGLE"
    return obj


def cube(name, loc, dims, material, col, rotation=(0.0, 0.0, 0.0), edge=0.0):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if material:
        obj.data.materials.append(material)
    link_to(obj, col)
    if edge:
        bevel(obj, edge)
    return obj


def cylinder(name, loc, radius, depth, material, col, vertices=16, rotation=(0.0, 0.0, 0.0), edge=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    if material:
        obj.data.materials.append(material)
    link_to(obj, col)
    if edge:
        bevel(obj, edge, 2)
    return obj


def sphere(name, loc, scale, material, col, segments=16, rings=8):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    link_to(obj, col)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def prism(name, loc, width, depth, height, material, col):
    w, h, d = width * 0.5, height, depth * 0.5
    verts = [(-w, -d, 0), (w, -d, 0), (0, -d, h), (-w, d, 0), (w, d, 0), (0, d, h)]
    faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    obj.location = loc
    bevel(obj, 0.06, 2)
    return obj


def trapezoid_roof(name, loc, bottom_width, top_width, depth, height, material, col):
    bw, tw, d = bottom_width * 0.5, top_width * 0.5, depth * 0.5
    verts = [(-bw, -d, 0), (bw, -d, 0), (tw, -d, height), (-tw, -d, height),
             (-bw, d, 0), (bw, d, 0), (tw, d, height), (-tw, d, height)]
    faces = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    obj.location = loc
    bevel(obj, 0.08, 2)
    return obj


def add_tile_field(name, x_min, x_max, y_min, y_max, top_z, tile_x, tile_y, seam, mats, col):
    verts, faces, mids = [], [], []
    x, ix = x_min, 0
    while x < x_max - 0.01:
        y, iy = y_min, 0
        sx = min(tile_x, x_max - x)
        while y < y_max - 0.01:
            sy = min(tile_y, y_max - y)
            xx, yy, ww, hh = x + seam * 0.5, y + seam * 0.5, max(0.15, sx - seam), max(0.15, sy - seam)
            z = top_z + ((ix * 17 + iy * 11) % 5 - 2) * 0.006
            base = len(verts)
            verts.extend([(xx, yy, z - 0.10), (xx + ww, yy, z - 0.10), (xx + ww, yy + hh, z - 0.10), (xx, yy + hh, z - 0.10),
                          (xx, yy, z), (xx + ww, yy, z), (xx + ww, yy + hh, z), (xx, yy + hh, z)])
            faces.extend([(base, base + 3, base + 2, base + 1), (base + 4, base + 5, base + 6, base + 7),
                          (base, base + 1, base + 5, base + 4), (base + 1, base + 2, base + 6, base + 5),
                          (base + 2, base + 3, base + 7, base + 6), (base + 3, base, base + 4, base + 7)])
            mids.extend([0, (ix + iy) % 3, 0, 0, 0, 0])
            y, iy = y + tile_y, iy + 1
        x, ix = x + tile_x, ix + 1
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    for material in mats:
        mesh.materials.append(material)
    for i, poly in enumerate(mesh.polygons):
        poly.material_index = mids[i]
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    return obj


def build_floor(m):
    col = collection("FLOOR_ARCHITECTURE")
    upper = cube("CentralPlatform", (0, 0, 0.6), (30, 30, 1.7), m["stone"], col, edge=0.18)
    lower = cube("LowerPlatform", (0, -24, 0), (30, 30, 0.5), m["stone"], col, edge=0.12)
    apron = cube("FrontApron", (0, -40.475, 0), (12, 3.05, 0.5), m["stone_light"], col, edge=0.14)
    tile_mats = (m["stone_tile_a"], m["stone_tile_b"], m["stone_tile_c"])
    add_tile_field("UpperPaving_LogicalMesh", -14.85, 14.85, -14.85, 14.85, 1.465, 1.8, 1.5, 0.07, tile_mats, col)
    add_tile_field("LowerPaving_LogicalMesh", -14.85, 14.85, -38.85, -15.15, 0.285, 1.8, 1.5, 0.07, tile_mats, col)
    add_tile_field("ApronPaving_LogicalMesh", -5.85, 5.85, -41.9, -39.05, 0.285, 1.5, 1.3, 0.06, tile_mats, col)
    for i, (a, b) in enumerate(((-15, -12.3), (-8.7, -2), (2, 8.7), (12.3, 15))):
        cube(f"TransitionWall_Segment_{i+1}", ((a + b) / 2, -15.2, 0.85), (b - a, 0.65, 1.2), m["stone_light"], col, edge=0.1)
    for x, side in ((-15.15, "L"), (15.15, "R")):
        cube(f"SideWall_{side}", (x, -24, 0.82), (0.65, 30.2, 1.15), m["stone_light"], col, edge=0.1)
        cube(f"UpperFlankWall_{side}", (x, 0.0, 1.95), (0.65, 30.0, 1.15), m["stone_light"], col, edge=0.1)
    for side, x in (("L", -10.5), ("R", 10.5)):
        cube(f"FrontWingWall_{side}", (x, -39.0, 0.82), (9.0, 0.65, 1.15), m["stone_light"], col, edge=0.1)
    cube("RearLowPerimeterWall", (0, 15.25, 1.95), (30.0, 0.65, 1.15), m["stone_light"], col, edge=0.1)
    for x in (-5.2, -2.6, 2.6, 5.2):
        cube(f"ApronWoodSupport_{x:+.1f}", (x, -40.55, -0.95), (0.33, 0.42, 2.0), m["wood_dark"], col, edge=0.04)
    cube("ApronWoodFascia", (0, -40.55, -0.72), (12.0, 0.45, 0.48), m["wood"], col, edge=0.08)
    for name, x, size, length, angle, z in (("RampA", -10.5, 3.6, 7.1021, 0.169778, 0.6775), ("RampB", 10.5, 3.6, 7.1021, 0.169778, 0.6775), ("RampCenter", 0, 4.0, 4.176123, 0.2914568, 0.68238)):
        y = -18.4704 if name != "RampCenter" else -16.94971
        ramp = cube(name, (x, y, z), (size, length, 0.35), m["wood"], col, rotation=(angle, 0, 0), edge=0.12)
        ramp["ramp_rises_toward"] = "+Y"
        ramp["approved_dimensions_m"] = [size, length, 0.35]
        count = 8 if name != "RampCenter" else 5
        for i in range(count):
            local_y = (-(count - 1) / 2 + i) * (length / count - 0.02)
            py = y + local_y * math.cos(angle)
            pz = z + local_y * math.sin(angle) + 0.20
            cube(f"Ramp_Plank_{name}_{i+1}", (x, py, pz), (size - 0.48, length / count - 0.18, 0.08), m["wood_light"], col, rotation=(angle, 0, 0), edge=0.035)
    for obj in (upper, lower, apron):
        obj["godot_coordinate_note"] = "Godot (x,y,z) maps to Blender (x,-z,y); Blender inverse is (x,-z,y)"


def window(name, x, y, z, m, col, width=0.9, height=1.2):
    cube(name + "_Shadow", (x, y, z), (width, 0.11, height), m["black"], col, edge=0.04)
    cube(name + "_FrameTop", (x, y - 0.08, z + height * 0.5), (width + 0.16, 0.16, 0.12), m["gold"], col, edge=0.025)
    cube(name + "_FrameLeft", (x - width * 0.5, y - 0.08, z), (0.12, 0.16, height), m["gold"], col, edge=0.025)
    cube(name + "_FrameRight", (x + width * 0.5, y - 0.08, z), (0.12, 0.16, height), m["gold"], col, edge=0.025)
    cube(name + "_Mullion", (x, y - 0.09, z), (0.08, 0.18, height), m["ivory"], col, edge=0.02)


def build_facade(prefix, cx, m):
    col = collection("BUILDINGS")
    cube(prefix + "_Body", (cx, 20.6, 4.25), (10.4, 3.25, 6.0), m["stone_light"], col, edge=0.16)
    cube(prefix + "_BaseCourse", (cx, 18.85, 1.65), (10.9, 3.6, 0.75), m["stone"], col, edge=0.08)
    cube(prefix + "_Cornice", (cx, 18.85, 7.25), (10.8, 3.6, 0.42), m["gold"], col, edge=0.06)
    for i, dx in enumerate((-3.7, -1.25, 1.25, 3.7)):
        cylinder(prefix + f"_Pillar_{i+1}", (cx + dx, 18.85, 4.95), 0.34, 5.35, m["ivory"], col, vertices=16, edge=0.05)
        cylinder(prefix + f"_PillarCap_{i+1}", (cx + dx, 18.85, 7.55), 0.48, 0.18, m["gold"], col, vertices=16, edge=0.03)
    for i, dx in enumerate((-2.25, 2.25)):
        cube(prefix + f"_Door_{i+1}", (cx + dx, 18.86, 2.6), (1.7, 0.12, 2.1), m["black"], col, edge=0.06)
        cylinder(prefix + f"_DoorArch_{i+1}", (cx + dx, 18.86, 3.65), 0.85, 0.14, m["black"], col, vertices=20, rotation=(math.pi / 2, 0, 0), edge=0.04)
    for row, z in enumerate((4.1, 5.9)):
        for i, dx in enumerate((-4.25, -2.05, 2.05, 4.25)):
            window(prefix + f"_Window_{row+1}_{i+1}", cx + dx, 18.84, z, m, col, width=0.9, height=1.1)
    trapezoid_roof(prefix + "_MansardRoof", (cx, 20.6, 7.48), 11.3, 8.9, 3.8, 1.55, m["navy"], col)
    prism(prefix + "_Pediment", (cx, 18.82, 8.85), 8.3, 3.75, 1.85, m["stone_light"], col)
    cube(prefix + "_PedimentTrim", (cx, 18.74, 8.92), (8.45, 0.18, 0.12), m["gold"], col, edge=0.03)
    for i, dx in enumerate((-3.8, -1.25, 1.25, 3.8)):
        cube(prefix + f"_Dormer_{i+1}", (cx + dx, 18.9, 8.7), (0.85, 0.25, 0.55), m["ivory"], col, edge=0.04)
    for i, dx in enumerate((-4.3, 4.3)):
        cube(prefix + f"_Chimney_{i+1}", (cx + dx, 20.9, 9.3), (0.6, 0.7, 1.4), m["stone"], col, edge=0.08)


def build_buildings(m):
    build_facade("LeftParisFacade", -10.0, m)
    build_facade("RightParisFacade", 10.0, m)
    col = collection("BUILDINGS")
    cube("RearBackgroundFoundation", (0, 20.0, 0.7), (35.5, 10.0, 1.4), m["stone"], col, edge=0.12)
    cube("RearParapet_Left", (-10.1, 16.0, 1.8), (10.0, 0.65, 1.2), m["stone"], col, edge=0.08)
    cube("RearParapet_Right", (10.1, 16.0, 1.8), (10.0, 0.65, 1.2), m["stone"], col, edge=0.08)
    for x in (-5.1, 5.1):
        cube("AvenueGatepost", (x, 16.0, 2.5), (0.45, 0.65, 2.6), m["stone_light"], col, edge=0.07)
    for x in (-16.8, 16.8):
        cube("RearGardenPlinth", (x, 17.0, 0.95), (5.0, 2.0, 1.4), m["stone"], col, edge=0.08)
        cylinder("SimplifiedTreeTrunk", (x, 20.0, 3.6), 0.34, 6.0, m["wood_dark"], col, vertices=12, edge=0.05)


def drape_segment(name, p0, p1, material, col, width=0.46):
    a, b = Vector(p0), Vector(p1)
    direction = b - a
    side = Vector((-direction.y, direction.x, 0)).normalized() * width
    verts = []
    for i in range(7):
        t = i / 6.0
        p = a.lerp(b, t)
        p.z += math.sin(t * math.pi) * 0.35
        fold = math.sin(t * math.pi * 3.0) * 0.10
        verts.extend([tuple(p + side + Vector((0, 0, fold))), tuple(p - side + Vector((0, 0, -fold)))])
    faces = [(i, i + 1, i + 3, i + 2) for i in range(0, len(verts) - 2, 2)]
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bevel(obj, 0.025, 1)
    return obj


def rosette(name, loc, m, col, scale=1.0):
    sphere(name + "_Disc", loc, (0.22 * scale, 0.08 * scale, 0.22 * scale), m["red"], col, 16, 8)
    cylinder(name + "_Center", (loc[0], loc[1] - 0.08, loc[2]), 0.08 * scale, 0.10 * scale, m["gold"], col, 12, rotation=(math.pi / 2, 0, 0))


def curtain_panel(name, side, y0, y1, m, col):
    verts, faces = [], []
    for iz in range(7):
        z = 0.8 + iz * 1.55
        for iy in range(7):
            t = iy / 6.0
            y = y0 + (y1 - y0) * t
            x = side * (17.35 + math.sin(t * math.tau * 2.0) * 0.18)
            verts.append((x, y, z))
    for iz in range(6):
        for iy in range(6):
            a = iz * 7 + iy
            faces.append((a, a + 1, a + 8, a + 7))
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(m["red"])
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bevel(obj, 0.045, 1)
    # Gold hem and tie read as stage hardware rather than floating ribbons.
    cube(name + "_Hem", (side * 17.2, (y0 + y1) * 0.5, 0.75), (0.14, abs(y1 - y0) + 0.25, 0.12), m["gold"], col, edge=0.03)
    cube(name + "_Tie", (side * 17.15, (y0 + y1) * 0.5, 5.1), (0.22, 0.28, 0.35), m["gold"], col, edge=0.05)
    cube(name + "_TopRail", (side * 17.35, (y0 + y1) * 0.5, 10.35), (0.22, abs(y1 - y0) + 0.3, 0.18), m["wood_dark"], col, edge=0.04)
    cube(name + "_BottomFoot", (side * 17.35, (y0 + y1) * 0.5, 0.3), (0.85, abs(y1 - y0) + 0.4, 0.42), m["wood_dark"], col, edge=0.06)
    return obj


def build_decor(m):
    col = collection("DECOR")
    for side in (-1, 1):
        spans = ((-14.4, -12.8), (-8.2, -2.4)) if side < 0 else ((2.4, 8.2), (12.8, 14.4))
        for span_id, (x0, x1) in enumerate(spans):
            for j, key in enumerate(("navy", "ivory", "red")):
                drape_segment(f"SideFeston_{side}_{span_id}_{key}", (x0, -15.6 + (j - 1) * 0.18, 2.05), (x1, -15.6 + (j - 1) * 0.18, 2.05), m[key], col, 0.07)
            rosette(f"SideRosette_{side}_{span_id}", ((x0 + x1) * 0.5, -15.75, 2.1), m, col, 0.65)
    for side in (-1, 1):
        for j, key in enumerate(("red", "ivory", "navy")):
            drape_segment(f"ApronFeston_{side}_{key}", (side * 5.6, -42.0 + (j - 1) * 0.18, 0.18), (side * 1.5, -42.0 + (j - 1) * 0.18, 0.18), m[key], col, 0.07)
        rosette(f"ApronRosette_{side}", (side * 3.55, -42.1, 0.2), m, col, 0.9)
    for side in (-1, 1):
        curtain_panel(f"CurtainPanel_{side}_Front", side, -41.5, -31.5, m, col)
        curtain_panel(f"CurtainPanel_{side}_Back", side, -30.5, -20.5, m, col)
    for x in (-13.7, -6, 6, 13.7):
        rosette(f"WallRosette_{x}", (x, -15.76, 1.55), m, col, 0.65)


def build_contest_marking(m):
    col = collection("PROPS")
    z = 1.485
    for name, loc, dims in (("ContestBorderFront", (0, -3.5, z), (9, 0.16, 0.08)), ("ContestBorderBack", (0, 3.5, z), (9, 0.16, 0.08)), ("ContestBorderLeft", (-4.5, 0, z), (0.16, 7, 0.08)), ("ContestBorderRight", (4.5, 0, z), (0.16, 7, 0.08))):
        cube(name, loc, dims, m["red"], col, edge=0.035)
    for x, y in ((-4.25, -3.25), (4.25, -3.25), (-4.25, 3.25), (4.25, 3.25)):
        sphere("ContestGoldCorner", (x, y, z + 0.04), (0.19, 0.05, 0.19), m["gold"], col, 12, 6)


def build_props(m):
    module_path = Path(__file__).with_name("revolution_square_props.py")
    if not module_path.exists():
        raise FileNotFoundError(f"required props module missing: {module_path}")
    spec = importlib.util.spec_from_file_location("revolution_square_props", module_path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    if not hasattr(module, "build_props"):
        raise RuntimeError("revolution_square_props.py must provide build_props(materials, collection)")
    module.build_props(m, collection("PROPS"))


def add_anchor(name, loc, target_size, role):
    col = collection("REPLACEMENT_ANCHORS")
    obj = bpy.data.objects.new(name, None)
    col.objects.link(obj)
    obj.empty_display_type = "CUBE"
    obj.empty_display_size = 0.35
    obj.location = loc
    obj.hide_render = True
    obj["replacement_target_size_m"] = list(target_size)
    obj["replacement_role"] = role
    obj["replacement_pivot"] = ("front -Y face of pediment" if "pediment" in role else "bottom center of canopy; trunk overlaps lower canopy by 1.25 m" if "tree" in role else "gallery parapet top" if "spectator" in role else "gatepost cap" if "finial" in role else "water level top" if "water" in role else "object origin")
    obj["status"] = "simplified_or_pending_Tripo"
    return obj


def build_anchors():
    add_anchor("Anchor_PedimentStatue_Left", (-10, 16.945, 9.75), (2.4, 0.8, 1.0), "ornate classical pediment statue")
    add_anchor("Anchor_PedimentStatue_Right", (10, 16.945, 9.75), (2.4, 0.8, 1.0), "ornate classical pediment statue")
    add_anchor("Anchor_OrnateFinial", (5.1, 16.0, 3.8), (1.0, 1.0, 2.0), "central avenue finial")
    add_anchor("Anchor_TreeCrown_Left", (-16.8, 20, 5.35), (4.0, 4.0, 5.0), "simplified tree crown")
    add_anchor("Anchor_TreeCrown_Right", (16.8, 20, 5.35), (4.0, 4.0, 5.0), "simplified tree crown")
    add_anchor("Anchor_Spectator_Left", (-13, 16.0, 2.4), (0.7, 0.7, 1.8), "spectator puppet")
    add_anchor("Anchor_Spectator_Right", (13, 16.0, 2.4), (0.7, 0.7, 1.8), "spectator puppet")
    add_anchor("Anchor_WaterSplash", (-12.0, -7.0, 1.945), (2.5, 2.5, 2.2), "fountain water splash")


def look_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def setup_presentation(m):
    col = collection("PRESENTATION")
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1.0
    world = bpy.context.scene.world or bpy.data.worlds.new("RevolutionSquareWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.22, 0.42, 0.60, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35
    for name, loc, energy, size, color in (("KeySun", (-10, -18, 18), 2600, 8.0, (1.0, 0.70, 0.45)), ("FillSun", (12, 4, 14), 1600, 7.0, (0.45, 0.62, 1.0)), ("WarmFront", (0, -25, 8), 1400, 5.0, (1.0, 0.58, 0.32))):
        data = bpy.data.lights.new(name, "AREA")
        data.energy, data.shape, data.size, data.color = energy, "DISK", size, color
        light = bpy.data.objects.new(name, data)
        col.objects.link(light)
        light.location = loc
        look_at(light, (0, -8, 1.0))
    sun_data = bpy.data.lights.new("StudioSun", "SUN")
    sun_data.energy = 2.5
    sun_data.angle = math.radians(18)
    sun = bpy.data.objects.new("StudioSun", sun_data)
    col.objects.link(sun)
    sun.rotation_euler = (math.radians(28), math.radians(-22), math.radians(-25))
    cams = {"HeroCamera": ((31, -88, 56), (0, -8, 3.0), 44), "TopCamera": ((0, -10, 60), (0, -10, 0), 52), "DetailCamera": ((9, -18, 8), (0, 1, 2.4), 40)}
    for name, (loc, target, lens) in cams.items():
        data = bpy.data.cameras.new(name)
        data.lens = lens
        if name == "TopCamera":
            data.type = "ORTHO"
            data.ortho_scale = 120.0
        elif name == "HeroCamera":
            data.type = "ORTHO"
            data.ortho_scale = 100.0
        cam = bpy.data.objects.new(name, data)
        col.objects.link(cam)
        cam.location = loc
        look_at(cam, target)
        cam["view_role"] = name.replace("Camera", "").lower()
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = 1600, 1000, 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.camera = bpy.data.objects.get("HeroCamera")
    scene["build_seed"] = 20261126
    scene["coordinate_conversion"] = "Godot(x,y,z)=(Blender.x, Blender.z, -Blender.y); Blender=(Godot.x,-Godot.z,Godot.y)"
    scene["physics_scope"] = "art-only scene; game collision and camera occlusion require separate acceptance"


def export_glb():
    ASSET_DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for name in ("FLOOR_ARCHITECTURE", "BUILDINGS", "PROPS", "DECOR"):
        for obj in bpy.data.collections[name].objects:
            if obj.type == "MESH" or (name == "PROPS" and obj.type == "EMPTY"):
                obj.select_set(True)
    bpy.context.view_layer.objects.active = bpy.context.selected_objects[0] if bpy.context.selected_objects else None
    bpy.ops.export_scene.gltf(filepath=str(ASSET_DIR / "revolution-square-v1.glb"), export_format="GLB", use_selection=True, export_apply=True, export_cameras=False, export_lights=False, export_materials="EXPORT")
    bpy.ops.object.select_all(action="DESELECT")


def render_views():
    ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    REFERENCE_DIR.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    for cam_name, filename in (("HeroCamera", "revolution-square-hero-v1.png"), ("TopCamera", "revolution-square-top-v1.png"), ("DetailCamera", "revolution-square-detail-v1.png")):
        scene.camera = bpy.data.objects[cam_name]
        scene.render.filepath = str(REFERENCE_DIR / filename)
        bpy.ops.render.render(write_still=True)
        shutil.copyfile(REFERENCE_DIR / filename, ARTIFACT_DIR / filename)
    scene.camera = bpy.data.objects["HeroCamera"]


def set_opening_view():
    """Keep interactive Blender openings on the hero camera when a UI exists."""
    scene = bpy.context.scene
    scene.camera = bpy.data.objects.get("HeroCamera")
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            if space.region_3d:
                space.region_3d.view_perspective = "CAMERA"
            space.shading.type = "MATERIAL"


def scene_stats():
    mesh_objs = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    base_tris = eval_tris = verts = 0
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for obj in mesh_objs:
        obj.data.calc_loop_triangles()
        base_tris += len(obj.data.loop_triangles)
        verts += len(obj.data.vertices)
        if obj.users_collection and any(c.name in {"FLOOR_ARCHITECTURE", "BUILDINGS", "PROPS", "DECOR"} for c in obj.users_collection):
            evaluated = obj.evaluated_get(depsgraph)
            mesh = evaluated.to_mesh()
            mesh.calc_loop_triangles()
            eval_tris += len(mesh.loop_triangles)
            evaluated.to_mesh_clear()
    return {"mesh_objects": len(mesh_objs), "vertices": verts, "base_triangles": base_tris, "evaluated_triangles": eval_tris, "triangles": eval_tris, "materials": len(bpy.data.materials), "collections": {name: len(bpy.data.collections[name].objects) for name in COLLECTIONS}}


def write_manifest(stats):
    ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    manifest = {"asset": "revolution-square-v1", "generated": "2026-11-26", "seed": 20261126,
                "source_blend": str(SOURCE_DIR / "revolution-square-v1.blend"), "game_glb": str(ASSET_DIR / "revolution-square-v1.glb"),
                "dimensions_m": {"upper_floor": [30, 30, 1.7], "lower_floor": [30, 30, 0.5], "front_apron": [12, 3.05, 0.5],
                                 "ramps": {"RampA": [3.6, 7.1021, 0.35], "RampB": [3.6, 7.1021, 0.35], "RampCenter": [4, 4.176123, 0.35]}},
                "positions_m": {"CentralPlatform": [0, 0, 0.6], "LowerPlatform": [0, -24, 0], "FrontApron": [0, -40.475, 0], "RampA": [-10.5, -18.4704, 0.6775], "RampB": [10.5, -18.4704, 0.6775], "RampCenter": [0, -16.94971, 0.68238], "central_stage_root": [0, 1.5, 1.45], "fountain_root": [-12, -7, 1.45]},
                "coordinate_conversion": "Godot(x,y,z)=(Blender.x, Blender.z, -Blender.y); Blender=(Godot.x,-Godot.z,Godot.y)", "stats": stats,
                "render_refs": [str(ARTIFACT_DIR / f"revolution-square-{k}-v1.png") for k in ("hero", "top", "detail")],
                "reference_renders": [str(REFERENCE_DIR / f"revolution-square-{k}-v1.png") for k in ("hero", "top", "detail")],
                "replacement_anchors": [{"name": obj.name, "position_m": [float(v) for v in obj.location], "target_size_m": [float(v) for v in obj.get("replacement_target_size_m", [])], "role": str(obj.get("replacement_role", "")), "pivot": str(obj.get("replacement_pivot", "object origin"))} for obj in bpy.data.collections["REPLACEMENT_ANCHORS"].objects],
                "notes": ["Art-only scene; existing Arena and TeamMain remain untouched.", "Complex statues, ornate finials, tree crowns, spectators, and fountain splash are replacement anchors or simplified stand-ins.", "Three ramps and the central front apron opening are kept clear of large props."]}
    path = ARTIFACT_DIR / "revolution-square-manifest.json"
    path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    parsed = json.loads(path.read_text(encoding="utf-8"))
    text = json.dumps(parsed, ensure_ascii=False)
    if "\ufffd" in text or "??" in text:
        raise RuntimeError("manifest encoding sentinel failed")


def main(no_render=False):
    SOURCE_DIR.mkdir(parents=True, exist_ok=True)
    ASSET_DIR.mkdir(parents=True, exist_ok=True)
    ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    clear_scene()
    m = make_materials()
    build_floor(m)
    build_buildings(m)
    build_contest_marking(m)
    build_props(m)
    stage_root = bpy.data.objects.get("PROP_WoodFrame")
    if stage_root:
        stage_root.location.y = 1.5
    crest_backing = cube("StageCrestBacking", (0, 1.18, 4.30), (1.8, 0.12, 1.05), m["wood_dark"], collection("PROPS"), edge=0.08)
    if stage_root:
        crest_world = crest_backing.matrix_world.copy()
        crest_backing.parent = stage_root
        crest_backing.matrix_world = crest_world
    build_decor(m)
    build_anchors()
    setup_presentation(m)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE_DIR / "revolution-square-v1.blend"))
    export_glb()
    if not no_render:
        render_views()
    stats = scene_stats()
    write_manifest(stats)
    set_opening_view()
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE_DIR / "revolution-square-v1.blend"))
    print(json.dumps({"status": "built", **stats}, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--no-render", action="store_true")
    args, _ = parser.parse_known_args()
    main(no_render=args.no_render)
