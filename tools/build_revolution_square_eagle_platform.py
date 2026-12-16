"""Build an editable wooden perch shared by the two lower-court platforms."""

from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_revolution_square_interactive_posts import ROOT, load_v2_materials, painted_cube


def build_platform():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    collection = bpy.data.collections.new("EAGLE_PLATFORM")
    scene.collection.children.link(collection)
    root = bpy.data.objects.new("WoodenPerch", None)
    collection.objects.link(root)
    palette = load_v2_materials()

    def beam(name, location, size, material="Wood_PaintedWarm", bevel=0.035):
        return painted_cube(name, location, size, palette[material], collection, root, bevel)

    beam("StageBody", (0, 0, 1.25), (4.46, 3.96, 2.50), "Wood_DarkEdges", 0.065)
    for index in range(10):
        x = (index - 4.5) * 0.45
        beam(f"DeckPlank_{index + 1:02}", (x, 0, 2.53), (0.442, 4.0, 0.14))
    for x in (-2.19, 2.19):
        for y in (-1.90, 0, 1.90):
            beam("SidePost", (x, y, 1.22), (0.12, 0.18, 2.43))
        for height in (0.57, 1.72):
            beam("SideTrim", (x, 0, height), (0.13, 3.95, 0.13), "Wood_LightTrim")
    for y in (-1.94, 1.94):
        for height in (0.57, 1.72):
            beam("EndTrim", (0, y, height), (4.4, 0.13, 0.13), "Wood_LightTrim")

    # Godot uses one continuous slope through the centerline of the visible treads.
    for index in range(10):
        height = (index + 0.5) * 0.26
        y = -6.2 + (index + 0.5) * 0.42
        beam(f"StairRiser_{index + 1:02}", (0, y, height / 2), (2.58, 0.42, height), "Wood_DarkEdges")
        beam(f"StairTread_{index + 1:02}", (0, y, height - 0.045), (2.67, 0.42, 0.09))
        beam("TreadNosing", (0, y - 0.175, height - 0.035), (2.60, 0.066, 0.07), "Wood_LightTrim", 0.018)

    source = ROOT / "art-library/environment/revolution-square/source/revolution-square-eagle-platform.blend"
    export = ROOT / "assets/environment/revolution-square/props/eagle-platform.glb"
    bpy.ops.wm.save_as_mainfile(filepath=str(source))
    bpy.ops.export_scene.gltf(filepath=str(export), export_format="GLB", export_apply=True)


if __name__ == "__main__":
    build_platform()
