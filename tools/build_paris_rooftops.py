"""Blender --background --python tools/build_paris_rooftops.py

Build the decorative city in metres. Layout coordinates are Godot X/Y/Z.
Each district exports as one painted mesh with a shared matte material.
"""
import hashlib
import json
import math
import random
from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "assets/environment/revolution-square/paris-rooftops.glb"
MANIFEST = ROOT / "artifacts/revolution-square-paris-rooftops/paris-rooftops-manifest.json"
SEED = 179103
GROUND = -4.0
STONE = ("f2d7ac", "ead0b0", "dbc09e", "e3ae88", "f0c88c", "e2b79f", "eedbbf")
SLATE = ("526777", "596b83", "536378", "807572", "637887", "906e61")
TRIM, GLASS, WOOD = "f6dfb8", "485a69", "715951"
COLORS = {}


def pigment(hex_color):
    if hex_color not in COLORS:
        COLORS[hex_color] = tuple(int(hex_color[i:i+2], 16) / 255 for i in (0, 2, 4)) + (1.0,)
    return COLORS[hex_color]


class District:
    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.colors = [], [], []
        self.locate(0, 0, 0)

    def locate(self, x, z, angle):
        self.x, self.z = x, z
        self.c, self.s = math.cos(angle), math.sin(angle)

    def solid(self, vertices, faces, color):
        start = len(self.verts)
        for x, y, z in vertices:
            self.verts.append((self.x + self.c*x - self.s*z, -(self.z + self.s*x + self.c*z), GROUND+y))
        self.faces.extend(tuple(start + i for i in face) for face in faces)
        self.colors.extend([pigment(color)] * len(vertices))

    def tiers(self, rings, color):
        n = len(rings[0])
        faces = [tuple(range(n)), tuple(reversed(range((len(rings)-1)*n, len(rings)*n)))]
        for row in range(len(rings)-1):
            for i in range(n):
                a, b = row*n + i, row*n + (i+1) % n
                faces.append((a, a+n, b+n, b))
        self.solid([v for ring in rings for v in ring], faces, color)

    def block(self, x, z, bottom, height, width, depth, color):
        self.tiers([rectangle(x, z, y, width, depth) for y in (bottom, bottom+height)], color)

    def round_tower(self, x, z, profile, color, sides=16):
        self.tiers([[(x+r*math.cos(i*math.tau/sides), y, z+r*math.sin(i*math.tau/sides))
                     for i in range(sides)] for y, r in profile], color)

    def facade(self, x, z, y, width, height, color, front=-1):
        verts = [(x-width/2, y, z), (x-width/2, y+height, z),
                 (x+width/2, y+height, z), (x+width/2, y, z)]
        self.solid(verts, [(0, 1, 2, 3) if front < 0 else (3, 2, 1, 0)], color)

    def finish(self, mat):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        attr = mesh.color_attributes.new(name="Paint", type="BYTE_COLOR", domain="POINT")
        attr.data.foreach_set("color_srgb", [c for color in self.colors for c in color])
        mesh.materials.append(mat)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        mesh.calc_loop_triangles()
        return len(mesh.loop_triangles)


def rectangle(x, z, y, width, depth):
    return [(x+sx*width/2, y, z+sz*depth/2) for sx, sz in ((-1,-1),(1,-1),(1,1),(-1,1))]


def house(mesh, rng, width, depth, floors, detailed):
    wall, roof = rng.choice(STONE), rng.choice(SLATE)
    floor_height = rng.uniform(2.8, 3.25)
    height = 0.48 + floors * floor_height
    mesh.block(0, 0, 0, height, width, depth, wall)
    mesh.block(0, 0, height-0.32, 0.38, width+0.40, depth+0.4, TRIM)
    roof_height = rng.uniform(2.9, 4.65)
    # Steep mansard lower pitches carry the dormers; the upper cap is gently hipped.
    mesh.tiers([rectangle(0, 0, height, width+0.48, depth+0.48),
                rectangle(0, 0, height+roof_height*0.73, width-1.6, depth-1.7),
                rectangle(0, 0, height+roof_height, width-3.9, depth*0.26)], roof)
    bays = max(3, round(width/2.7))
    for side in (-1, 1):
        z = side * (depth/2 + 0.018)
        for col in range(bays):
            x = (col + 0.5 - bays/2) * width/bays
            for row in range(floors):
                y = 0.63 + row * floor_height
                if detailed:
                    mesh.facade(x, z, y-0.11, 1.30, 2.14, TRIM, side)
                mesh.facade(x, z+side*0.034, y, 0.98, 1.85, GLASS, side)
                if detailed and row > 0:
                    mesh.facade(x, z+side*0.05, y+1.15, 0.98, 0.12, "c9bfab", side)
            if detailed and side < 0 and col % 2 == 0:
                dz = -depth/2 + 0.43
                mesh.block(x, dz, height+0.37, 1.61, 1.45, 1.18, TRIM)
                mesh.facade(x, dz-0.60, height+0.50, 0.92, 1.27, GLASS)
                mesh.tiers([rectangle(x, dz, height+1.95, 1.73, 1.54),
                            rectangle(x, dz, height+2.57, 0.09, 1.13)], roof)
        if detailed:
            mesh.block(0, side*depth/2, floor_height, 0.23, width+0.06, 0.48, TRIM)
    if detailed:
        x = (-0.5 + 0.5/bays) * width
        mesh.facade(x, -depth/2-0.10, 0.04, 1.55, 2.55, WOOD)
        if rng.random() < 0.53:
            mesh.block(width*0.17, -depth/2-0.54, 2.37, 0.23, width*0.47, 1.05,
                       rng.choice(("96665b", "6c9085", "b58d56", "6e8194")))
    top = height + roof_height
    for x in (-width*0.33, width*0.25) if detailed else (width*0.25,):
        mesh.block(x, 0, top-1.1, 2.36, 0.76, 0.95, "a57867")
        mesh.block(x, 0, top+1.19, 0.23, 0.90, 1.10, "775e58")


def landmarks(mesh):
    # The western bell tower and the eastern domed church frame the river prospect.
    mesh.locate(-44, 149, 0)
    mesh.block(0, 0, 0, 27, 9, 10, "e8c79c")
    mesh.block(0, 0, 26.5, 1.2, 10.0, 11, TRIM)
    mesh.block(0, 0, 27.5, 7, 7.4, 8, "e1bd92")
    for x in (-1.80, 0, 1.80):
        mesh.facade(x, -4.04, 28.3, 1.05, 4.6, GLASS)
    mesh.round_tower(0, 0, [(34.4,5.1),(35.5,4.9),(39,2.2),(40.3,1.5)], "506c7a", 8)
    mesh.round_tower(0, 0, [(40.3,1.42),(42.5,1.10),(43,1.48),(49,0.10)], "526471", 8)
    mesh.locate(28, 162, 0)
    mesh.block(0, 0, 0, 17, 22, 23, "ead2a7")
    mesh.round_tower(0, 0, [(16.8,10.5),(18,10.7),(18.4,9.25),(26,9.25),(26.6,10.1)], TRIM)
    for i in range(14):
        a = i*math.tau/14
        mesh.round_tower(9.2*math.cos(a), 9.2*math.sin(a), [(18.4,0.52),(25.8,0.43)], "ceb89a", 6)
    mesh.round_tower(0, 0, [(26.5,10.2),(28,10.6),(31.5,10.0),(35.3,8.3),(38.8,5.8),(40.6,2.15)], "608f8b", 24)
    mesh.round_tower(0, 0, [(40.4,2.2),(41.3,2.28),(41.5,1.5),(44,1.5),(45,1.95),(47.2,0.52),(48.7,0.10)], "b49159")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = random.Random(SEED)
    mat = bpy.data.materials.new("PaintedLimestoneAndSlate")
    mat.use_nodes = True
    paint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    paint.layer_name = "Paint"
    base = mat.node_tree.nodes.get("Principled BSDF")
    mat.node_tree.links.new(paint.outputs["Color"], base.inputs["Base Color"])
    base.inputs["Roughness"].default_value = 0.94
    river, palace, east, west, monuments = [District(n) for n in
                                            ("RiverQuarter","PalaceQuarter","EastQuarter","WestQuarter","Monuments")]
    # Reserve the quay, square and the two landmark plots. Occupied rectangles
    # use the rotated roof footprint, including eaves and shop awnings.
    occupied = [(0, 0.5, 39, 44), (-44,149,7,8), (28,162,13,13)]
    count = 0

    def street(mesh, fixed, start, end, angle, along_z, far=False):
        nonlocal count
        t = start + rng.uniform(0, 4)
        while t < end:
            width, depth = rng.uniform(9.0, 16), rng.uniform(8.5, 13)
            bend = 2.7*math.sin(0.020*t+fixed*0.019)
            x, z = (fixed+bend, t) if along_z else (t, fixed+bend)
            yaw = angle + 0.053*math.cos(0.020*t+fixed*0.019)
            c, s = abs(math.cos(yaw)), abs(math.sin(yaw))
            hx, hz = (width*c+depth*s)/2+0.55, (width*s+depth*c)/2+0.75
            furthest = math.hypot(abs(x)+hx, abs(z)+hz)
            bend_clearance = max(0, min(26, (abs(x)-140)*0.23))
            quay = 46-bend_clearance < z+hz and z-hz < 87+bend_clearance
            if furthest < 284 and not quay and not any(abs(x-ox)<hx+rx and abs(z-oz)<hz+rz for ox,oz,rx,rz in occupied):
                mesh.locate(x,z,yaw)
                floors = rng.choice((2,3,3,4)) if abs(fixed-98) < 1 else rng.choice((3,3,4,4,5))
                house(mesh, rng, width, depth, floors, detailed=not far and math.hypot(x,z)<158)
                occupied.append((x,z,hx,hz))
                count += 1
            t += width + rng.choice((1.7, 2.1, 3.8, 6.7))

    for z in (98,121,145,172,199,228,258):
        street(river, z, -139, 142, 0, False, z>180)
    for z in (-55,-78,-102,-128,-155,-181,-209,-237,-260):
        street(palace, z, -135, 142, math.pi, False, z < -159)
    for sign, mesh in [(-1,west),(1,east)]:
        for offset in (49,71,95,119,145,167,193,220,246,268):
            street(mesh, offset*sign, -235, 244, -sign*math.pi/2, True, offset>165)
    landmarks(monuments)
    districts = [river,palace,east,west,monuments]
    triangles = sum(d.finish(mat) for d in districts)
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", export_cameras=False, export_lights=False)
    record = {"seed": SEED, "street_houses": count, "landmarks": 2, "mesh_objects": len(districts),
              "triangles": triangles, "bytes": OUTPUT.stat().st_size, "sha256": hashlib.sha256(OUTPUT.read_bytes()).hexdigest()}
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps(record, indent=2)+"\n", encoding="utf-8")
    print(record)


if __name__ == "__main__":
    main()
