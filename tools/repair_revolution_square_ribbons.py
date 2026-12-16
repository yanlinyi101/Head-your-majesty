"""Shape and attach the V2 square's six tricolor festoons in Blender space."""
from math import pi, sin
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_revolution_square import cube


def repair_ribbon_decoration():
    decor = bpy.data.collections["DECOR"]
    wood = bpy.data.materials["Wood_DarkEdges"]
    gold = bpy.data.materials["Trim_OldGold"]
    for obj in list(decor.objects):
        if obj.name.startswith("RibbonAnchor_"):
            bpy.data.objects.remove(obj, do_unlink=True)

    def hardware(name, loc, dims, mat):
        cube("RibbonAnchor_" + name, loc, dims, mat, decor, edge=0.015)

    # Feet sit fully on the transition wall. The posts' front faces meet the fabric.
    for i, x in enumerate((-14.4, -12.8, -8.2, -2.4, 2.4, 8.2, 12.8, 14.4)):
        hardware(f"Side_{i}_Foot", (x, -15.31, 1.455), (0.29, 0.25, 0.09), wood)
        hardware(f"Side_{i}_Post", (x, -15.34, 1.75), (0.15, 0.16, 0.62), wood)
        hardware(f"Side_{i}_Tie", (x, -15.43, 2.03), (0.21, 0.11, 0.14), gold)
    # Brackets overlap the stone lip and project just far enough to hold the cloth.
    for i, x in enumerate((-5.6, -1.5, 1.5, 5.6)):
        hardware(f"Apron_{i}_Bracket", (x, -41.87, 0.225), (0.16, 0.54, 0.17), wood)
        hardware(f"Apron_{i}_Tie", (x, -42.12, 0.205), (0.21, 0.13, 0.14), gold)

    for obj in decor.objects:
        name = obj.name
        if name.startswith(("SideFeston_", "ApronFeston_")):
            is_side = name.startswith("Side")
            tie_y, tie_z = (-15.45, 2.03) if is_side else (-42.13, 0.205)
            stripe = ("navy", "ivory", "red").index(name.rsplit("_", 1)[1])
            vertices = obj.data.vertices
            x0, x1 = vertices[0].co.x, vertices[-1].co.x
            # Abutting vertical stripes share their seams and narrow into the ties.
            for vertex in vertices:
                t = (vertex.co.x - x0) / (x1 - x0)
                arc = sin(pi * t)
                width = 0.095 + 0.20 * arc
                edge = stripe + vertex.index % 2
                vertex.co.y = tie_y - 0.04 * arc
                vertex.co.z = tie_z - 0.27 * arc + (0.5 - edge / 3) * width
            obj.data.update()
        elif name.startswith(("SideRosette_", "ApronRosette_", "WallRosette_")):
            if name.startswith("Wall"):
                y, z = -15.53, 1.02  # On the vertical face of the stone.
            elif name.startswith("Side"):
                y, z = -15.51, 1.76
            else:
                y, z = -42.19, -0.065
            obj.location.y = y - (0.055 if name.endswith("_Center") else 0.0)
            obj.location.z = z


if __name__ == "__main__":
    from build_revolution_square_addons import V2_BLEND, export_v2_glb, scene_stats

    bpy.ops.wm.open_mainfile(filepath=str(V2_BLEND))
    bpy.context.preferences.filepaths.save_version = 0
    repair_ribbon_decoration()
    print("RIBBON SCENE STATS", scene_stats())
    export_v2_glb()
    bpy.ops.wm.save_as_mainfile(filepath=str(V2_BLEND))
