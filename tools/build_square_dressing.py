"""Blender --background --python tools/build_square_dressing.py

Decorative geometry only. Coordinates match the shared arena in Godot metres.
Keep the quay group separate: the bowling lane takes the place of those walls.
"""
import math
from pathlib import Path
import random
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_paris_rooftops import District, GROUND, ROOT, rectangle

IVORY, STONE, GOLD = "ffe6ba", "be9772", "e3a552"
NAVY, RED, IRON = "304362", "ae373a", "29333e"
LEAVES = ("435f47", "678049", "849747", "a2ab55")


def oval(m, x, z, y, w, h, d, color, sides=8):
    m.tiers([[(x + w*r*math.cos(i*math.tau/sides), y + h*t, z + d*r*math.sin(i*math.tau/sides))
              for i in range(sides)] for t, r in ((-0.97, 0.28), (-0.5, 0.85), (0, 1), (0.64, 0.8), (1, 0.26))], color)


def lantern(m, x, y):
    m.block(x, 0, y-0.14, 0.22, 0.79, 0.79, STONE)
    m.block(x, 0, y+0.05, 0.11, 0.86, 0.86, IVORY)
    def shaft(profile, color, sides=10):
        m.round_tower(x, 0, [(y+t, r) for t, r in profile], color, sides)
    shaft([(0.15, .33), (.25, .33), (.36, .22), (.76, .18), (.97, .10),
           (2.65, .084), (2.84, .18), (2.96, .29)], IRON)
    for t, r in ((.32,.29), (.78,.2), (2.57,.14), (2.93,.29)):
        shaft([(t, r), (t+.08, r)], GOLD)
    shaft([(3, .245), (3.65, .355)], "ffdc91", 6)
    for i in range(6):
        c, s = math.cos(i*math.tau/6), math.sin(i*math.tau/6)
        m.tiers([rectangle(x+c*r, s*r, y+t, .044, .044) for t,r in ((2.97,.24),(3.68,.35))], IRON)
    shaft([(3.61,.38), (3.7,.43), (3.82,.22), (4,.078)], IRON, 6)
    shaft([(3.66,.438), (3.72,.40)], GOLD, 6)
    oval(m, x, 0, y+4, .087, .135, .087, GOLD)


def bunting(m, a, b, y):
    count = round((b-a)/.94)
    def line(t):
        return (a+(b-a)*t, y-.86*4*t*(1-t), 0)
    for i in range(count):
        p, q = line(i/count), line((i+1)/count)
        x, h, _ = line((i+.5)/count)
        # Pin both upper corners to the same cord. The folded tips sit in front.
        cord = [p, q, (q[0],q[1],.045), (p[0],p[1],.045)]
        m.tiers([cord, [(u,v+.05,w) for u,v,w in cord]], "81563b")
        start, end = [(p[0]+(q[0]-p[0])*t, p[1]+(q[1]-p[1])*t+.018, .02) for t in (.15,.85)]
        tip = (x+.08, h-.69, .14+.09*math.sin(i*3.7))
        m.solid([start,end,tip,(x,h-.22,.12)],
                [(0,3,1),(1,3,2),(2,3,0)], (NAVY,IVORY,RED)[i%3])
        # Transfer these weights to UV.x on export. glTF strips opaque alpha.
        m.colors[-2] = (*m.colors[-2][:3], 0.0)
        m.colors[-1] = (*m.colors[-1][:3], 0.68)


def planter(m, x, z, rng):
    m.tiers([rectangle(x,z,1.39,1.25,1.25), rectangle(x,z,2.33,1.48,1.48)], NAVY)
    for height, size in ((1.48,1.36),(2.24,1.53)):
        m.block(x,z,height,.095,size,size,GOLD)
    m.round_tower(x,z,[(2.28,.17),(3.94,.11)],"634232",8)
    for i in range(13):
        c, s = math.cos(i*2.4), math.sin(i*2.4)
        t = i/12
        r = 1.00-0.46*t
        oval(m, x+c*r, z+s*r, 3.93+1.48*t, .92, .83, .89, LEAVES[min(3, int(3*t+rng.random()))], 7)
        if i%2:
            oval(m, x+c*(r+.84), z+s*(r+.84), 4+1.48*t, .145,.16,.145, "f7a034")
    for i in range(12):
        u, v = x+.56*math.cos(i*.524), z+.56*math.sin(i*.524)
        oval(m, u,v,2.32,.3,.2,.29, LEAVES[i%3], 6)
        oval(m, u,v,2.52,.11,.11,.11, (RED,IVORY,"ec7d55")[i%3], 6)


def streets(m, lower):
    rng = random.Random(1792)
    for side in (-1,1):
        m.locate(15.24*side, 0, math.pi/2)
        y = 1.395 if lower else 2.525
        stops = [15.95, 27.2, 38.84] if lower else [-15.26,-5,5,14.67]
        for x in stops:
            lantern(m, x, y)
        for a, b in zip(stops, stops[1:]):
            bunting(m, a, b, y+2.6)
        m.locate(0,0,0)
        for z in ([20.4,33.6] if lower else [11.7,-11.25]):
            planter(m, side*17.22, z, rng)
        if lower:
            for x in (6.36,10.64):
                m.block(x*side,39,.25,1.29,.78,.8,STONE)
                m.block(x*side,39,1.5,.15,.86,.88,IVORY)
                m.round_tower(x*side,39,[(1.65,.24),(1.8,.18)],NAVY)
                oval(m,x*side,39,1.93,.21,.23,.21,GOLD)
    if not lower:
        m.locate(0,-15.26,0)
        for x in (-8.5,8.5):
            lantern(m, x, y)
        for a,b in ((-15.24,-8.5),(8.5,15.24)):
            bunting(m,a,b,y+2.6)


def market(m):
    rng = random.Random(12)
    for stall, (x,z,color) in enumerate(((-11,-7,RED),(-7.5,-10,NAVY))):
        m.locate(x,z,0)
        for i in range(9):
            u = (i-4)/3
            paint = color if i%2==0 else IVORY
            m.block(u,1.23,4.075,.245,.334,.092,paint)
            oval(m,u,1.23,4.08,.166,.15,.048,paint)
        m.block(0,1.236,4.32,.048,3.04,.11,GOLD)
        m.block(0,1.24,1.93,.36,2.72,.047,color)
        for side in (-1,1):
            m.block(0,1.27,2.09+side*.143,.032,2.72,.026,GOLD)
        for i in range(-3,4):
            oval(m,.38*i,1.26,2.09,.075,.087,.035,IVORY,6)
        for u in (-1.2,1.2):
            for v in (-.86,.86):
                for h in (1.46,2.12,3.98):
                    m.block(u,v,h,.13,.245,.245,"794030")
        for u in (-.61,.61):
            m.block(u,.69,2.55,.11,1.18,.67,"895032")
            for v in (.34,1.04):
                m.block(u,v,2.57,.22,1.19,.06,"bd7841")
            for k in range(12):
                a, b = u+(k%4-1.5)*.259, .54+(k//4)*.18
                oval(m,a,b,2.73+rng.uniform(-.025,.01),.14,.148,.149,
                     rng.choice(("c5402c","a82221","ea5741") if stall else ("91a72f","edb634","ffc855")),6)
        for i in range(6):
            u = (i-2.5)*.39
            m.round_tower(u,-.28,[(2.875,.114),(3.16,.127),(3.21,.066),(3.37,.056)],"31545c" if stall else "803f38",8)
            m.round_tower(u,-.28,[(2.94,.127),(3.095,.136)],IVORY,8)
            m.round_tower(u,-.28,[(3.32,.078),(3.4,.077)],GOLD,8)


def lower_court(m):
    # Inlaid sill over the two original bevels at the join with the apron.
    m.block(0,38.97,.12,.138,12,.40,NAVY)
    for z in (38.84,39.10):
        m.block(0,z,.256,.006,12,.041,GOLD)
    for i in range(-9,10):
        m.round_tower(.62*i,38.97,[(.256,.055),(.267,.05)],GOLD,4)
    # The original cart has no axle between the two wheels.
    m.block(11,29,.79,.16,2.88,.18,"64402e")
    for side in (-1,1):
        x = 11+side*.73
        for y in (.92,1.67):
            m.block(x,29,y,.085,.234,1.53,"85412a")
        for z in (28.42,29.58):
            m.block(x, z,.90,.89,.245,.107,NAVY)
    # Brass wings identify both take-off platforms from the side.
    for x,z,angle in ((-9,26,0),(8.8,35.5,math.pi/2)):
        for side in (-1,1):
            m.locate(x,z,angle+side*math.pi/2)
            for s in (-1,1):
                m.block(s*.94,2.235,.88,1.03,1.69,.048,"603528")
                for i in range(3):
                    m.block(s*(.94+.11*i),2.279,1.16+i*.18,.127,.62+i*.18,.06,GOLD)
                for h in (.82,1.96):
                    for u in (.14,1.72):
                        oval(m,s*u,2.259,h,.057,.057,.037,"77462c")
            for r,d,c in ((.54,2.27,GOLD),(.45,2.32,NAVY)):
                ring = [(r*math.sin(i*math.pi/8),1.395+r*math.cos(i*math.pi/8),d) for i in range(16)]
                m.tiers([[(u,v,w-.07) for u,v,w in ring],ring],c)
            m.solid([(-.29,1.27,2.33),(0,1.67,2.33),(.29,1.27,2.33),(0,1.4,2.33)],
                    [(0,3,1),(1,3,2)],IVORY)


def fittings(m, x, y, z):
    for h in (.67,2.40):
        m.block(x,z,y+h,.115,.74,.74,NAVY)
        m.block(x,z,y+h+.094,.047,.743,.743,GOLD)
    for side in (-1,1):
        for i in range(3):
            v = y+1.26+.286*i
            oval(m,x+side*.35,z,v,.046,.061,.061,GOLD)
            oval(m,x,z+side*.385,v,.059,.061,.047,GOLD)


def palace(m):
    # Pair the doors with the existing arched openings and sills.
    for s in (-1,1):
        for center in (7.75*s,12.25*s):
            for leaf in (-1,1):
                x = center+.399*leaf
                m.block(x,-18.77,1.65,1.98,.76,.11,"783535")
                m.block(x,-18.71,2.41,1.06,.58,.04,"953f3a")
                m.block(x,-18.71,2.16,.09,.67,.04,GOLD)
                oval(m,center+.134*leaf,-18.62,2.85,.061,.063,.065,GOLD)
            m.block(center,-18.74,3.59,.091,1.59,.097,GOLD)
        for y in (2.4,3.66):
            m.block(5.1*s,-16,y,.14,.6,.77,GOLD)
    # A glazed blue and gold lip seats the jet above the pool.
    for y,r,h,c in ((1.48,1.61,.088,NAVY),(1.56,1.613,.052,GOLD),(1.745,1.603,.045,GOLD),
                    (1.89,.35,.094,"42aeb8")):
        m.round_tower(-12,7,[(y,r),(y+h,r)],c,24)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = bpy.data.materials.new("PaintedFestivalWood")
    mat.use_nodes = True
    mat.use_backface_culling = False
    paint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    paint.layer_name = "Paint"
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    mat.node_tree.links.new(paint.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = .86
    upper, lower, stalls = [District(n) for n in ("PalaceStreet", "QuayStreet", "Market")]
    streets(upper, False)
    streets(lower, True)
    market(stalls)
    upper.locate(0,0,0)
    palace(upper)
    fittings(upper,8.25,1.45,7.2)
    fittings(lower,8.05,.25,25.7)
    lower_court(lower)
    for m in (upper, lower, stalls):
        print(m.name, m.finish(mat), "triangles")
        obj = bpy.data.objects[m.name]
        obj.location.z = -GROUND
        if m != stalls:
            uv = obj.data.uv_layers.new(name="Wind")
            for loop in obj.data.loops:
                uv.data[loop.index].uv = (1.0 - m.colors[loop.vertex_index][3], 0.0)
    path = ROOT / "assets/environment/revolution-square/props/square-dressing.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB")


if __name__ == "__main__":
    main()
