"""Procedural, editable props for the Revolution Square Blender scene.

The scene builder owns the floor, ramps, walls, architecture and presentation
lights.  This module only creates static, low-poly stage props and leaves them
in the collection passed to :func:`build_props`.

Coordinates use the scene's Blender convention: ``(x, y, z) =
(Godot x, -Godot z, Godot y)``.  The public builder is deliberately small so
the props can later be replaced by Tripo assets without changing the scene
builder's call site.
"""

from __future__ import annotations

from math import cos, pi, sin, tau
from typing import Any

import bpy
from mathutils import Vector


_FALLBACK_COLORS = {
    "wood": (0.38, 0.14, 0.055, 1.0),
    "wood_dark": (0.16, 0.045, 0.018, 1.0),
    "wood_light": (0.66, 0.32, 0.09, 1.0),
    "stone": (0.52, 0.40, 0.29, 1.0),
    "stone_light": (0.73, 0.57, 0.39, 1.0),
    "navy": (0.055, 0.12, 0.24, 1.0),
    "red": (0.56, 0.065, 0.038, 1.0),
    "ivory": (0.88, 0.76, 0.56, 1.0),
    "gold": (0.78, 0.46, 0.075, 1.0),
    "teal": (0.035, 0.32, 0.30, 1.0),
    "metal": (0.24, 0.25, 0.24, 1.0),
    "water": (0.035, 0.31, 0.62, 1.0),
}


def _material(materials: dict[str, Any], key: str, missing: set[str]):
    """Resolve a builder material, creating a plain fallback when necessary."""
    material = materials.get(key)
    if material is not None:
        return material
    name = f"RevolutionSquare_Fallback_{key}"
    material = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    if shader is not None:
        shader.inputs["Base Color"].default_value = _FALLBACK_COLORS[key]
        shader.inputs["Roughness"].default_value = 0.82
        shader.inputs["Metallic"].default_value = 0.0
    missing.add(key)
    return material


def _link(obj: bpy.types.Object, collection: bpy.types.Collection, parent=None):
    # A primitive made through an operator starts in the active collection.
    for old_collection in list(obj.users_collection):
        old_collection.objects.unlink(obj)
    collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def _tag(obj: bpy.types.Object, anchor_id: str, status: str = "simplified"):
    obj["asset_status"] = status
    obj["anchor_id"] = anchor_id
    # Keep the compact spelling used by the art-library replacement checklist.
    obj["anchorid"] = anchor_id
    return obj


def _root(name: str, location: tuple[float, float, float], collection, anchor_id: str):
    empty = bpy.data.objects.new(name, None)
    empty.empty_display_type = "PLAIN_AXES"
    empty.empty_display_size = 0.8
    empty.location = location
    collection.objects.link(empty)
    _tag(empty, anchor_id)
    return empty


def _mesh_object(name, vertices, faces, collection, material=None, parent=None, anchor_id=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    if material is not None:
        mesh.materials.append(material)
    if parent is not None:
        obj.parent = parent
    if anchor_id:
        _tag(obj, anchor_id)
    return obj


def _bevel(obj, width=0.06, segments=2):
    if width <= 0:
        return obj
    modifier = obj.modifiers.new("Soft toy bevel", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    return obj


def _box(name, location, dimensions, collection, material, parent=None, bevel=0.06, rotation=None, anchor_id=None):
    x, y, z = (dimension * 0.5 for dimension in dimensions)
    vertices = [
        (-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
        (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z),
    ]
    faces = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1),
             (1, 5, 6, 2), (2, 6, 7, 3), (4, 0, 3, 7)]
    obj = _mesh_object(name, vertices, faces, collection, material, parent, anchor_id)
    obj.location = location
    if rotation:
        obj.rotation_euler = rotation
    _bevel(obj, bevel)
    return obj


def _cylinder(name, location, radius, depth, collection, material, parent=None,
              sides=16, bevel=0.04, rotation=None, anchor_id=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius, depth=depth, location=location)
    obj = bpy.context.object
    obj.name = name
    _link(obj, collection, parent)
    obj.data.materials.append(material)
    if rotation:
        obj.rotation_euler = rotation
    _bevel(obj, bevel)
    if anchor_id:
        _tag(obj, anchor_id)
    return obj


def _sphere(name, location, scale, collection, material, parent=None, segments=16, rings=8, anchor_id=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1.0, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    _link(obj, collection, parent)
    obj.data.materials.append(material)
    if anchor_id:
        _tag(obj, anchor_id)
    return obj


def _cone(name, location, radius1, radius2, depth, collection, material, parent=None,
          sides=12, rotation=None, anchor_id=None):
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=radius1, radius2=radius2,
                                    depth=depth, location=location)
    obj = bpy.context.object
    obj.name = name
    _link(obj, collection, parent)
    obj.data.materials.append(material)
    if rotation:
        obj.rotation_euler = rotation
    _bevel(obj, 0.025, 1)
    if anchor_id:
        _tag(obj, anchor_id)
    return obj


def _torus(name, location, major_radius, minor_radius, collection, material, parent=None,
           rotation=None, anchor_id=None):
    bpy.ops.mesh.primitive_torus_add(major_segments=24, minor_segments=8,
                                     major_radius=major_radius, minor_radius=minor_radius,
                                     location=location)
    obj = bpy.context.object
    obj.name = name
    _link(obj, collection, parent)
    obj.data.materials.append(material)
    if rotation:
        obj.rotation_euler = rotation
    if anchor_id:
        _tag(obj, anchor_id)
    return obj


def _beam_between(name, start, end, thickness, collection, material, parent=None, anchor_id=None):
    start = Vector(start)
    end = Vector(end)
    delta = end - start
    midpoint = (start + end) * 0.5
    length = delta.length
    obj = _box(name, midpoint, (thickness, thickness, length), collection, material,
               parent, bevel=thickness * 0.28, anchor_id=anchor_id)
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(delta.normalized())
    return obj


def _prism_triangle(name, center, width, height, depth, collection, material, parent=None, anchor_id=None):
    cx, cy, cz = center
    front, back = cy - depth * 0.5, cy + depth * 0.5
    outline = [(-width * 0.5, -height * 0.5), (width * 0.5, -height * 0.5), (0, height * 0.5)]
    vertices = [(cx + x, y, cz + z) for y in (front, back) for x, z in outline]
    faces = [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    obj = _mesh_object(name, vertices, faces, collection, material, parent, anchor_id)
    _bevel(obj, min(depth * 0.25, 0.04), 1)
    return obj


def _ribbon(name, points, width, collection, material, parent=None, anchor_id=None):
    """Make a flat low-poly cloth strip from a list of XYZ points."""
    vertices = []
    for point in points:
        p = Vector(point)
        vertices.extend((p + Vector((0, 0, width * 0.5)), p - Vector((0, 0, width * 0.5))))
    faces = [(i * 2, i * 2 + 2, i * 2 + 3, i * 2 + 1) for i in range(len(points) - 1)]
    return _mesh_object(name, vertices, faces, collection, material, parent, anchor_id)


def _make_guillotine(materials, collection, missing):
    anchor = "guillotine_frame"
    root = _root("PROP_WoodFrame", (0, 4, 1.45), collection, anchor)
    wood = _material(materials, "wood", missing)
    dark = _material(materials, "wood_dark", missing)
    metal = _material(materials, "metal", missing)
    wine = _material(materials, "red", missing)
    gold = _material(materials, "gold", missing)
    _box("WoodFrame_Foot_L", (-1.55, 0, 0.22), (0.85, 2.40, 0.44), collection, dark, root, 0.12, anchor_id=anchor)
    _box("WoodFrame_Foot_R", (1.55, 0, 0.22), (0.85, 2.40, 0.44), collection, dark, root, 0.12, anchor_id=anchor)
    for side in (-1, 1):
        _box(f"WoodFrame_Post_{'L' if side < 0 else 'R'}", (side * 1.18, 0, 2.00),
             (0.42, 0.44, 3.70), collection, wood, root, 0.1, anchor_id=anchor)
    _box("WoodFrame_TopBeam", (0, 0, 3.95), (3.80, 0.60, 0.45), collection, wood, root, 0.12, anchor_id=anchor)
    _box("WoodFrame_LowerBrace", (0, 0.02, 0.76), (2.15, 0.25, 0.25), collection, dark, root, 0.06, anchor_id=anchor)
    _prism_triangle("WoodFrame_BluntMetalBlade", (0, -0.36, 2.84), 1.55, 0.95, 0.10, collection, metal, root, anchor)
    _ribbon("WoodFrame_BurgundyDrape", [(-1.32, -0.38, 3.62), (-0.78, -0.39, 3.44), (0, -0.40, 3.63),
                                         (0.78, -0.39, 3.44), (1.32, -0.38, 3.62)], 0.28, collection, wine, root, anchor)
    _sphere("WoodFrame_CrestBall", (0, -0.37, 4.34), (0.16, 0.12, 0.16), collection, gold, root, anchor_id=anchor)
    _cone("WoodFrame_CrestPoint", (0, -0.37, 4.54), 0.16, 0.015, 0.32, collection, gold, root, 8, anchor_id=anchor)
    for x in (-0.22, 0.22):
        _cone("WoodFrame_CrestFlourish", (x, -0.37, 4.42), 0.10, 0.01, 0.24, collection, gold, root, 8,
              rotation=(0, x * 1.8, x * 0.7), anchor_id=anchor)
    return root


def _make_market_stall(name, location, striped, materials, collection, missing):
    anchor = f"market_stall_{name.lower()}"
    root = _root(f"PROP_Market{name}", location, collection, anchor)
    wood = _material(materials, "wood", missing)
    light = _material(materials, "wood_light", missing)
    red = _material(materials, "red", missing)
    ivory = _material(materials, "ivory", missing)
    navy = _material(materials, "navy", missing)
    items = _material(materials, "gold" if striped else "teal", missing)
    for x in (-1.20, 1.20):
        for y in (-0.86, 0.86):
            _box("Market_Post", (x, y, 1.48), (0.20, 0.20, 2.95), collection, wood, root, 0.055, anchor_id=anchor)
    _box("Market_Counter", (0, 0, 0.95), (3.0, 2.35, 0.32), collection, light, root, 0.08, anchor_id=anchor)
    _box("Market_FrontSkirt", (0, -1.17, 0.68), (2.72, 0.12, 0.42), collection, ivory, root, 0.04, anchor_id=anchor)
    _box("Market_BackShelf", (0, 0.30, 1.35), (2.62, 0.45, 0.16), collection, wood, root, 0.04, anchor_id=anchor)
    # A shallow pitched canopy is represented by five thick, editable cloth slats.
    stripe_materials = [red, ivory, navy, ivory, red] if striped else [ivory, ivory, ivory, ivory, ivory]
    for i, stripe_material in enumerate(stripe_materials):
        x = -1.20 + i * 0.60
        _box("Market_CanopyStripe", (x, 0, 2.92), (0.62, 2.45, 0.12), collection, stripe_material,
             root, 0.08, rotation=(0.10, 0, 0), anchor_id=anchor)
    _box("Market_CanopyFrontLip", (0, -1.18, 2.79), (3.02, 0.16, 0.20), collection, red if striped else ivory,
         root, 0.06, anchor_id=anchor)
    for i in range(4):
        _sphere("Market_LoafOrBean", (-0.92 + i * 0.60, -0.18, 1.29), (0.28, 0.18, 0.16), collection,
                items, root, segments=12, rings=6, anchor_id=anchor)
    return root


def _make_flank_props(materials, collection, missing):
    anchor = "flank_market_props"
    root = _root("PROP_FlankProps", (0, 0, 1.45), collection, anchor)
    wood = _material(materials, "wood", missing)
    dark = _material(materials, "wood_dark", missing)
    light = _material(materials, "wood_light", missing)
    for index, (x, y) in enumerate(((9.25, 5.30), (-9.45, 10.0), (9.65, 11.2))):
        _cylinder(f"Flank_Barrel_{index}", (x, y, 0.52), 0.52, 1.05, collection, wood, root, 16, 0.05, anchor_id=anchor)
        _torus(f"Flank_BarrelBand_{index}_A", (x, y, 0.28), 0.53, 0.045, collection, dark, root, anchor_id=anchor)
        _torus(f"Flank_BarrelBand_{index}_B", (x, y, 0.78), 0.53, 0.045, collection, dark, root, anchor_id=anchor)
    for index, (x, y, z) in enumerate(((12.1, 9.2, 0.55), (12.4, 10.15, 0.55), (-10.0, 6.5, 0.55))):
        _box(f"Flank_Crate_{index}", (x, y, z), (1.15, 1.05, 1.10), collection, light, root, 0.08, anchor_id=anchor)
        _box(f"Flank_CrateSlat_{index}_A", (x, y - 0.54, z), (0.13, 0.05, 0.90), collection, dark, root, 0.025, anchor_id=anchor)
        _box(f"Flank_CrateSlat_{index}_B", (x, y - 0.54, z), (0.90, 0.05, 0.13), collection, dark, root, 0.025, rotation=(0, 0, pi / 4), anchor_id=anchor)
    return root


def _make_fountain(materials, collection, missing):
    anchor = "fountain"
    root = _root("PROP_Fountain", (-12, -7, 1.45), collection, anchor)
    stone = _material(materials, "stone_light", missing)
    water = _material(materials, "water", missing)
    teal = _material(materials, "teal", missing)
    _cylinder("Fountain_Bowl", (0, 0, 0.22), 1.60, 0.44, collection, stone, root, 24, 0.08, anchor_id=anchor)
    _cylinder("Fountain_WaterInset", (0, 0, 0.46), 1.22, 0.07, collection, water, root, 24, 0.025, anchor_id=anchor)
    _torus("Fountain_Rim", (0, 0, 0.46), 1.40, 0.15, collection, stone, root, anchor_id=anchor)
    # Three broad, low-poly arcs suggest water without expensive simulation.
    for i, x in enumerate((-0.48, 0.0, 0.48)):
        points = []
        for step in range(6):
            t = step / 5
            points.append((x * (1 - t), 0.03 * sin(t * pi), 0.48 + 0.72 * sin(t * pi)))
        _ribbon(f"Fountain_WaterArc_{i}", points, 0.10, collection, teal, root, anchor)
    _cone("Fountain_CenterJet", (0, 0, 0.77), 0.11, 0.025, 0.58, collection, water, root, 12, anchor_id=anchor)
    return root


def _make_barricades(materials, collection, missing):
    anchor = "barricades_and_crates"
    root = _root("PROP_Barricades", (11, 8, 1.45), collection, anchor)
    wood = _material(materials, "wood", missing)
    dark = _material(materials, "wood_dark", missing)
    for i, y in enumerate((0.0, 1.55, 3.1)):
        # Local X/Y are the clear front-right flank around the corridor.
        _beam_between(f"Barricade_{i}_Left", (-1.25, y - 0.48, 0.14), (1.25, y + 0.48, 1.45), 0.18, collection, wood, root, anchor)
        _beam_between(f"Barricade_{i}_Right", (-1.25, y + 0.48, 1.45), (1.25, y - 0.48, 0.14), 0.18, collection, wood, root, anchor)
        _box(f"Barricade_{i}_Top", (0, y, 1.28), (2.75, 0.18, 0.18), collection, dark, root, 0.04, anchor_id=anchor)
    return root


def _make_cart(materials, collection, missing):
    anchor = "hand_cart"
    root = _root("PROP_Cart", (11, -29, 0.25), collection, anchor)
    wood = _material(materials, "wood", missing)
    dark = _material(materials, "wood_dark", missing)
    light = _material(materials, "wood_light", missing)
    ivory = _material(materials, "ivory", missing)
    navy = _material(materials, "navy", missing)
    red = _material(materials, "red", missing)
    # The handle runs down +Y; the two wheels sit on the ±X sides and roll on
    # their X axes.  This keeps the cart readable from the arena's front view.
    _box("Cart_Bed", (0, 0, 0.66), (1.65, 1.60, 0.38), collection, wood, root, 0.10, anchor_id=anchor)
    for x in (-0.72, 0.72):
        _box("Cart_SideRail", (x, 0, 1.18), (0.20, 1.45, 0.92), collection, light, root, 0.08, anchor_id=anchor)
    _box("Cart_Tailgate", (0, 0.72, 1.18), (1.48, 0.18, 0.92), collection, light, root, 0.07, anchor_id=anchor)
    _beam_between("Cart_Tongue", (0, 0.66, 0.84), (0, 1.18, 0.84), 0.20, collection, dark, root, anchor)
    for x in (-1.40, 1.40):
        _cylinder("Cart_Wheel", (x, 0, 0.68), 0.62, 0.18, collection, dark, root, 20, 0.04, rotation=(0, pi / 2, 0), anchor_id=anchor)
        _torus("Cart_WheelBand", (x + (-0.11 if x < 0 else 0.11), 0, 0.68), 0.53, 0.075, collection, dark, root,
                rotation=(0, pi / 2, 0), anchor_id=anchor)
        _cylinder("Cart_WheelHub", (x, 0, 0.68), 0.12, 0.24, collection, light, root, 12, 0.02,
                  rotation=(0, pi / 2, 0), anchor_id=anchor)
        for spoke_index in range(8):
            angle = tau * spoke_index / 8
            _box("Cart_WheelSpoke", (x, 0.30 * cos(angle), 0.68 + 0.30 * sin(angle)),
                 (0.10, 0.10, 0.60), collection, light, root, 0.02,
                 rotation=(angle, 0, 0), anchor_id=anchor)
    _box("Cart_LoadCrate", (-0.30, -0.34, 1.56), (0.68, 1.10, 0.76), collection, light, root, 0.08, anchor_id=anchor)
    _sphere("Cart_LoadSack", (0.32, -0.20, 1.63), (0.34, 0.42, 0.47), collection, ivory, root, anchor_id=anchor)
    _sphere("Cart_LoadSackTie", (0.32, -0.20, 2.05), (0.08, 0.08, 0.11), collection, red, root, anchor_id=anchor)
    for side, flag_materials in ((-1, (navy, ivory, red)), (1, (red, ivory, navy))):
        x = side * 0.52
        _cylinder("Cart_FlagPole", (x, 0.28, 1.60), 0.035, 1.50, collection, dark, root, 10, 0.01, anchor_id=anchor)
        for index, flag_material in enumerate(flag_materials):
            _ribbon("Cart_FlagCloth", [(x, 0.26, 2.30 - index * 0.15),
                                        (x + side * 0.35, 0.26, 2.22 - index * 0.15),
                                        (x + side * 0.35, 0.26, 2.08 - index * 0.15)], 0.12,
                    collection, flag_material, root, anchor)
    return root


def build_festoon_swags(materials: dict[str, Any], collection: bpy.types.Collection,
                        y_positions: tuple[float, ...] = (14.7, -39.0)) -> list[bpy.types.Object]:
    """Build optional tricolor festoons for the main builder's wall modules."""
    missing: set[str] = set()
    roots = []
    for index, y in enumerate(y_positions):
        anchor = f"festoon_{'back' if y > 0 else 'front'}"
        root = _root(f"PROP_Festoon_{index}", (0, y, 0), collection, anchor)
        for x0 in (-12.0, -4.0, 4.0):
            for stripe_index, key in enumerate(("navy", "ivory", "red")):
                points = []
                for step in range(7):
                    t = step / 6
                    points.append((x0 + t * 4.0, 0, 2.90 - 0.62 * sin(t * pi) - stripe_index * 0.13))
                _ribbon("Festoon_Swag", points, 0.24, collection, _material(materials, key, missing), root, anchor)
        roots.append(root)
    return roots


def build_props(materials: dict[str, Any], collection: bpy.types.Collection) -> dict[str, Any]:
    """Create the editable Revolution Square props in ``collection``.

    The returned manifest is intentionally plain Python data so the scene
    builder can write it to its own asset index without this module touching
    files.  The roots are Blender objects, useful for positioning or replacing
    a future Tripo asset.
    """
    missing: set[str] = set()
    roots = [
        _make_guillotine(materials, collection, missing),
        _make_market_stall("A", (-11, 7, 1.45), True, materials, collection, missing),
        _make_market_stall("B", (-7.5, 10, 1.45), False, materials, collection, missing),
        _make_flank_props(materials, collection, missing),
        _make_fountain(materials, collection, missing),
        _make_barricades(materials, collection, missing),
        _make_cart(materials, collection, missing),
    ]
    manifest = [
        {"name": root.name, "anchor_id": root["anchor_id"], "anchorid": root["anchorid"],
         "asset_status": root["asset_status"]}
        for root in roots
    ]
    return {"roots": roots, "asset_manifest": manifest, "fallback_materials": sorted(missing)}


__all__ = ["build_props", "build_festoon_swags"]
