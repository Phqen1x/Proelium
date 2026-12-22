"""Builds a model and a portrait for every champion and enemy in data/.

    python tools/blender/build_fighters.py --base human_base_meshes_bundle.blend [id ...]

The body is the CC0 "body_male_realistic" mesh from Blender Studio's Human Base
Meshes bundle (https://download.blender.org/demo/asset-bundles/human-base-meshes/),
reduced, clothed by material regions and fitted with kitbashed gear. Which gear
a fighter wears follows from its stats in the data files.
"""
import argparse
import json
import math
import sys
import zlib
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import build_assets  # noqa: E402
import lib  # noqa: E402

ROOT = build_assets.ROOT
BODY = "GEO-body_male_realistic"
BODY_TRIS = 2600
HEIGHT = 1.8
BUDGET = 10000
CLOTHS = ["cloth_red", "cloth_blue", "cloth_green", "cloth_violet", "cloth_black", "cloth_cream"]
# Fighters whose look matters: (cloth, extra gear)
LOOKS = {
    "vanguard": ("cloth_red", []), "skirmisher": ("cloth_green", ["hood"]),
    "marksman": ("cloth_blue", ["hood"]), "warden": ("cloth_blue", []),
    "warlord": ("cloth_black", ["cape"]), "undefeated": ("cloth_red", ["cape", "crown"]),
    "sovereign": ("cloth_violet", ["cape", "crown"]), "royal_physician": ("cloth_cream", ["hood"]),
    "field_surgeon": ("cloth_cream", ["hood"]), "hexer": ("cloth_violet", ["hood"]),
    "shade_dancer": ("cloth_black", ["hood"]), "pit_oracle": ("cloth_violet", ["hood"]),
}


def load_body(base, cloth, skin):
    with bpy.data.libraries.load(str(base)) as (_, dst):
        dst.objects = [BODY]
    obj = dst.objects[0]
    bpy.context.scene.collection.objects.link(obj)
    obj.modifiers.clear()
    mesh = obj.data
    mesh.transform(obj.matrix_world)
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)
    zs = [v.co.z for v in mesh.vertices]
    scale = HEIGHT / (max(zs) - min(zs))
    mesh.transform(Matrix.Scale(scale, 4) @ Matrix.Translation((0, 0, -min(zs))))

    # Clothing is painted on by where each face sits, before reducing.
    mesh.materials.clear()
    for name in (skin, cloth, "cloth_black" if cloth != "cloth_black" else "stone_dark", "leather"):
        mesh.materials.append(lib.material(name))
    for face in mesh.polygons:
        x, _, z = face.center
        region = 0
        if z < 0.42:
            region = 3                                   # boots
        elif z < 0.95:
            region = 2                                   # leggings
        elif z < 1.5 and abs(x) < 0.25:
            region = 1                                   # tunic
        elif 1.3 < z < 1.5 and abs(x) < 0.34:
            region = 1                                   # sleeves
        face.material_index = region

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    mesh.calc_loop_triangles()
    mod = obj.modifiers.new("reduce", "DECIMATE")
    mod.ratio = min(1.0, BODY_TRIS / len(mesh.loop_triangles))
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def landmarks(obj):
    co = [v.co for v in obj.data.vertices]
    reach = max(c.x for c in co)
    hand = [c for c in co if c.x > reach - 0.09]
    hand = sum(hand, Vector()) / len(hand)

    def slab(z, within):
        ring = [c for c in co if abs(c.z - z) < 0.05 and abs(c.x) < within]
        return (max(abs(c.x) for c in ring), min(c.y for c in ring), max(c.y for c in ring))

    head = [c for c in co if c.z > HEIGHT - 0.22]
    return {
        "hand": hand, "chest": slab(1.35, 0.22), "waist": slab(1.02, 0.22),
        "head": sum(head, Vector()) / len(head),
    }


def gear(b, d, marks, cloth, extras, champion):
    rarity = d["rarity"]
    kind = d["attack_type"]
    prop = d.get("weapon_property", 0)
    heavy = d["defense"] >= 0.3 * (d["attack"] + d["defense"] + d["health"])
    trim = "gold" if rarity >= 3 else "iron"
    plate = "steel" if champion else "iron"
    hand, head = marks["hand"], marks["head"]
    cw, cf, cbk = marks["chest"]
    ww, wf, wbk = marks["waist"]

    # belt and skirt
    mid = (wf + wbk) / 2
    b.cyl(ww + 0.03, 0.09, (0, mid, 1.03), trim, sides=12)
    b.cyl(ww + 0.09, 0.3, (0, mid, 0.86), cloth, top=ww + 0.03, sides=12)
    if heavy or rarity >= 2:
        breast = [(-cw * 0.6, 0.0), (cw * 0.6, 0.0), (cw * 0.95, 0.24), (cw * 0.7, 0.36),
                  (0.0, 0.31), (-cw * 0.7, 0.36), (-cw * 0.95, 0.24)]
        b.prism(breast, 0.07, (0, cf + 0.02, 1.12), plate, bevel=0.025)
        b.prism(breast, 0.07, (0, cbk - 0.02, 1.12), plate, bevel=0.025)
        b.prism([(0, -0.07), (0.045, 0), (0, 0.07), (-0.045, 0)], 0.03,
                (0, cf - 0.025, 1.33), trim)
    for side in (-1, 1):
        if heavy or rarity >= 3:
            b.ball(0.12, (side * (cw + 0.06), 0.02, 1.48), trim if rarity >= 3 else plate,
                   scale=(1.1, 1.0, 0.75))
        # bracers
        b.cyl(0.058, 0.17, (side * (hand.x - 0.085), hand.y + 0.012, hand.z + 0.165),
              "leather", rot=(0, -side * 40, 0), sides=8)

    # head
    top = HEIGHT
    if "hood" in extras:
        b.ball(0.135, (0, head.y + 0.07, top - 0.06), cloth, scale=(1.05, 1.0, 1.1), subdiv=2)
        b.cyl(0.2, 0.2, (0, head.y + 0.07, top - 0.3), cloth, top=0.1, sides=9)
    elif rarity >= 1 or heavy:
        b.cyl(0.128, 0.11, (0, head.y, top - 0.03), plate, top=0.085, sides=12)
        b.cyl(0.135, 0.035, (0, head.y, top - 0.085), trim, sides=12)
        if rarity >= 2:
            b.box((0.035, 0.26, 0.11), (0, head.y + 0.02, top + 0.04),
                  "cloth_red" if rarity < 4 else "gold", bevel=0.012)
    else:
        b.cyl(0.122, 0.045, (0, head.y, top - 0.06), cloth, sides=12)
    if "crown" in extras:
        b.cyl(0.13, 0.06, (0, head.y, top + 0.02), "gold", sides=10)
        for i in range(5):
            a = math.radians(-90 + i * 72)
            b.cyl(0.03, 0.12, (math.cos(a) * 0.11, head.y + math.sin(a) * 0.11, top + 0.1),
                  "gold", top=0.0, sides=4)
    if "cape" in extras or rarity == 4:
        b.prism([(-0.4, 0.0), (0.4, 0.0), (0.23, 1.2), (-0.23, 1.2)], 0.03,
                (0, cbk + 0.13, 0.3), "cloth_red" if cloth != "cloth_red" else "cloth_black",
                rot=(-5, 0, 0))

    # weapons, held in the hands
    def held(build, side, drop, turn=0.0, scale=1.0):
        b.place = (Matrix.Translation((side * hand.x, hand.y - 0.05, hand.z))
                   @ Matrix.Rotation(math.radians(turn), 4, "Y")
                   @ Matrix.Scale(scale, 4) @ Matrix.Translation((0, 0, -drop)))
        build(b)
        b.place = Matrix.Identity(4)

    if kind == 3:
        for side in (-1, 1):
            held(build_assets.gauntlet, side, 0.33, turn=180 - side * 40, scale=0.62)
    elif kind == 2:
        b.place = (Matrix.Translation((hand.x, hand.y - 0.05, hand.z))
                   @ Matrix.Translation((-0.27, 0, -0.5)))
        build_assets.bow(b)
        b.place = Matrix.Identity(4)
        b.cyl(0.07, 0.55, (-0.1, cbk + 0.09, 1.3), "leather", rot=(0, 30, 0), sides=8)
        for dx in (-0.03, 0.03):
            b.cyl(0.02, 0.12, (0.06 + dx, cbk + 0.09, 1.6), "cloth_cream", rot=(0, 30, 0), sides=5)
    elif kind == 1:
        held(build_assets.dagger, 1, 0.11, turn=20, scale=1.3)
        held(build_assets.dagger, -1, 0.11, turn=-20, scale=1.3 if prop == 1 or champion else 1.05)
    else:
        if prop == 3 or (not champion and rarity >= 2):     # axe
            b.cyl(0.028, 0.9, (hand.x, hand.y - 0.05, hand.z + 0.25), "wood_dark", sides=7)
            b.prism([(0.0, -0.08), (0.24, -0.19), (0.29, 0.0), (0.24, 0.19), (0.0, 0.08)], 0.04,
                    (hand.x + 0.02, hand.y - 0.05, hand.z + 0.58), "steel")
        else:
            held(build_assets.sword, 1, 0.2, turn=14, scale=1.05 + rarity * 0.04)
        if heavy or rarity == 0:
            b.place = (Matrix.Translation((-hand.x - 0.05, hand.y - 0.1, hand.z - 0.3))
                       @ Matrix.Scale(0.85, 4))
            build_assets.shield(b)
            b.place = Matrix.Identity(4)
    if prop == 2:                                            # bolas at the hip
        for dz, dx in ((0.0, 0.0), (-0.16, 0.05), (-0.1, -0.06)):
            b.ball(0.055, (-ww - 0.09 + dx, wf, 0.9 + dz), "stone_dark")


def build_fighter(base, d, champion, report, previews=None):
    fid = d["id"]
    seed = zlib.crc32(fid.encode())
    cloth, extras = LOOKS.get(fid, (CLOTHS[seed % len(CLOTHS)], []))
    skin = ("skin_a", "skin_b", "skin_c")[(seed >> 8) % 3]
    lib.reset()
    body = load_body(base, cloth, skin)
    builder = lib.Builder()
    builder.parts.append(body)
    gear(builder, d, landmarks(body), cloth, extras, champion)
    obj, stats = builder.finish(fid)
    # Build (bulk) follows the stats: armoured fighters are broader, quick ones lean.
    total = d["attack"] + d["defense"] + d["health"]
    bulk = 1.0 + (d["defense"] / total - 0.25) * 0.5 - (d["speed"] - 3) * 0.02
    size = 1.0 + max(0, d["rarity"] - 2) * 0.04
    obj.data.transform(Matrix.Diagonal((bulk * size, bulk * size, size, 1)))

    category = "champions" if champion else "enemies"
    path = ROOT / "assets/models" / category / f"{fid}.glb"
    path.parent.mkdir(parents=True, exist_ok=True)
    lib.export_glb(obj, path)
    stats["path"] = f"res://{path.relative_to(ROOT).as_posix()}"
    report[fid] = stats
    over = " OVER BUDGET" if stats["tris"] > BUDGET else ""
    print(f"ASSET {fid}: {stats['tris']} tris, {stats['materials']} mats, "
          f"{stats['non_manifold']} non-manifold{over}")

    # portrait: head and chest, turned a little
    height = obj.dimensions.z
    backdrop = ("2b2a30", "1f3052", "352452", "5a4318", "5a1f1c")[d["rarity"]]
    cam = lib.render_setup((340, 120), samples=40, world=lib._linear(backdrop)[:3])
    head = HEIGHT * size  # weapons and crests can reach higher than the head
    lib.shoot(cam, (0, 0, head - 0.2), (-0.35, -1, 0.08), 1.6,
              ROOT / "art/cards" / f"{fid}.png")
    if previews:
        previews.mkdir(parents=True, exist_ok=True)
        cam.data.type = "ORTHO"
        bpy.context.scene.render.resolution_x = bpy.context.scene.render.resolution_y = 360
        lib.shoot(cam, (0, 0, height / 2), (0, -1, 0), height * 1.18, previews / f"{fid}_front.png")
        lib.shoot(cam, (0, 0, height / 2), (-0.8, -1, 0.35), height * 1.18, previews / f"{fid}_three.png")


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", type=Path, required=True)
    parser.add_argument("--previews", type=Path)
    parser.add_argument("names", nargs="*")
    args = parser.parse_args(argv)
    champions = json.loads((ROOT / "data/champions.json").read_text())["champions"]
    enemies = json.loads((ROOT / "data/enemies.json").read_text())["enemies"]
    report_path = ROOT / "assets/models/report.json"
    report = json.loads(report_path.read_text())
    for entries, champion in ((champions, True), (enemies, False)):
        for d in entries:
            if not args.names or d["id"] in args.names:
                build_fighter(args.base.resolve(), d, champion, report, args.previews)
    report_path.write_text(json.dumps(report, indent=1, sort_keys=True) + "\n")


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
