"""Builds every hard-surface asset and exports it to assets/models/<category>/.

    python tools/blender/build_assets.py [--previews DIR] [name ...]

Needs `pip install bpy` (Blender 5.x as a module), or run it inside Blender.
"""
import argparse
import json
import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).parent))
import lib  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ASSETS = {}


def asset(category, budget=2000):
    def wrap(fn):
        ASSETS[fn.__name__] = (category, budget, fn)
        return fn
    return wrap


# ------------------------------------------------- arena pieces (2 m grid)

@asset("arena")
def floor_tile(b):
    b.box((2.0, 2.0, 0.16), (0, 0, 0.08), "stone_dark", bevel=0.01)
    for x in (-0.5, 0.5):
        for y in (-0.5, 0.5):
            b.box((0.95, 0.95, 0.06), (x, y, 0.17), "stone", bevel=0.02)


@asset("arena")
def sand_tile(b):
    b.box((2.0, 2.0, 0.2), (0, 0, 0.1), "sand", bevel=0.0)
    for x, y, r in ((-0.6, 0.3, 0.09), (0.4, -0.5, 0.07), (0.65, 0.55, 0.05)):
        b.ball(r, (x, y, 0.2), "stone", scale=(1, 1, 0.45))


@asset("arena")
def wall_segment(b):
    b.box((2.0, 0.5, 2.0), (0, 0, 1.0), "stone_dark", bevel=0.01)
    for row in range(4):
        z = 0.25 + row * 0.47
        xs = (-0.5, 0.5) if row % 2 == 0 else (-0.75, 0.0, 0.75)
        width = 0.94 if row % 2 == 0 else 0.46
        for x in xs:
            w = width if (row % 2 == 0 or x) else 0.94
            b.box((w, 0.58, 0.42), (x, 0, z), "stone", bevel=0.035)
    b.box((2.0, 0.66, 0.14), (0, 0, 2.05), "stone", bevel=0.03)
    for x in (-0.65, 0.65):
        b.box((0.5, 0.62, 0.3), (x, 0, 2.27), "stone", bevel=0.04)


@asset("arena")
def pillar(b):
    b.box((0.9, 0.9, 0.3), (0, 0, 0.15), "stone_dark", bevel=0.05)
    b.cyl(0.32, 2.6, (0, 0, 1.6), "stone", top=0.27, sides=12, bevel=0.02)
    for z in (0.42, 2.82):
        b.cyl(0.38, 0.14, (0, 0, z), "stone_dark", sides=12, bevel=0.02)
    b.box((0.85, 0.85, 0.22), (0, 0, 3.0), "stone", bevel=0.05)


@asset("arena")
def gate(b):
    for x in (-1.6, 1.6):
        b.box((0.8, 0.8, 3.2), (x, 0, 1.6), "stone", bevel=0.05)
        b.box((0.95, 0.95, 0.3), (x, 0, 3.3), "stone_dark", bevel=0.05)
        b.cyl(0.2, 0.5, (x, 0, 3.7), "gold", top=0.0, sides=4)
    b.box((2.6, 0.6, 0.55), (0, 0, 2.95), "stone_dark", bevel=0.05)
    for i in range(7):
        x = -1.05 + i * 0.35
        b.cyl(0.045, 2.5, (x, 0, 1.4), "iron", sides=6)
        b.cyl(0.07, 0.18, (x, 0, 0.09), "iron", top=0.0, rot=(180, 0, 0), sides=6)
    for z in (0.7, 1.7):
        b.box((2.4, 0.08, 0.1), (0, 0, z), "iron")


@asset("arena")
def brazier(b):
    for angle in (90, 210, 330):
        a = math.radians(angle)
        b.cyl(0.035, 1.0, (math.cos(a) * 0.2, math.sin(a) * 0.2, 0.48), "iron",
              rot=(math.sin(a) * 14, -math.cos(a) * 14, 0), sides=6)
    b.cyl(0.18, 0.28, (0, 0, 1.05), "iron", top=0.38, sides=10, bevel=0.02)
    b.cyl(0.4, 0.06, (0, 0, 1.2), "gold", sides=10, bevel=0.01)
    for x, y, h, r in ((0, 0, 0.55, 0.2), (0.14, 0.05, 0.36, 0.11),
                       (-0.13, -0.07, 0.32, 0.11)):
        b.cyl(r, h, (x, y, 1.2 + h / 2), "flame", top=0.0, sides=6)


@asset("arena")
def spike_tile(b):
    b.box((2.0, 2.0, 0.12), (0, 0, 0.06), "iron", bevel=0.02)
    for i in range(4):
        for j in range(4):
            x, y = -0.69 + i * 0.46, -0.69 + j * 0.46
            b.cyl(0.11, 0.06, (x, y, 0.14), "stone_dark", sides=8)
            b.cyl(0.07, 0.45, (x, y, 0.38), "steel", top=0.0, sides=6)


@asset("arena")
def crowd_stand(b):
    for step in range(3):
        z = 0.3 + step * 0.45
        y = step * 0.6
        b.box((2.0, 0.58, z), (0, y, z / 2), "stone_dark", bevel=0.02)
        for i, x in enumerate((-0.7, -0.1, 0.55)):
            x += step * 0.12
            colour = ("cloth_red", "cloth_blue", "cloth_cream", "leather")[(i + step * 2) % 4]
            b.cyl(0.19, 0.42, (x, y, z + 0.21), colour, top=0.11, sides=7)
            b.ball(0.13, (x, y, z + 0.53), "leather")


@asset("arena")
def banner(b):
    b.cyl(0.05, 3.2, (0, 0, 1.6), "wood_dark", sides=8)
    b.box((0.42, 0.42, 0.16), (0, 0, 0.08), "stone_dark", bevel=0.04)
    b.box((1.1, 0.07, 0.07), (0, 0, 3.0), "wood", bevel=0.01)
    b.prism([(-0.45, 0.0), (0.0, 0.3), (0.45, 0.0), (0.45, 1.5), (-0.45, 1.5)],
            0.04, (0, -0.07, 1.45), "cloth_red", bevel=0.0)
    b.prism([(0, -0.25), (0.2, 0), (0, 0.25), (-0.2, 0)], 0.04, (0, -0.1, 2.35), "gold")
    b.ball(0.09, (0, 0, 3.25), "gold")


@asset("arena")
def throne(b):
    b.box((2.4, 1.8, 0.3), (0, 0, 0.15), "stone_dark", bevel=0.05)
    b.box((1.8, 1.3, 0.3), (0, 0.15, 0.45), "stone", bevel=0.05)
    b.box((1.0, 0.8, 0.45), (0, 0.25, 0.82), "stone_dark", bevel=0.05)
    b.box((0.9, 0.7, 0.14), (0, 0.22, 1.1), "cloth_red", bevel=0.05)
    b.box((1.0, 0.22, 1.7), (0, 0.66, 1.9), "gold", bevel=0.05)
    b.box((0.72, 0.1, 1.35), (0, 0.53, 1.85), "cloth_red", bevel=0.03)
    for x in (-0.55, 0.55):
        b.box((0.18, 0.75, 0.5), (x, 0.25, 1.25), "gold", bevel=0.04)
        b.ball(0.13, (x, -0.12, 1.55), "gold")
    for x, h in ((-0.4, 0.35), (0, 0.6), (0.4, 0.35)):
        b.cyl(0.13, h, (x, 0.66, 2.73 + h / 2), "gold", top=0.0, sides=4)


# ------------------------------------- weapons (origin at the pommel/grip end)

@asset("weapons")
def sword(b):
    b.ball(0.05, (0, 0, 0.05), "gold")
    b.cyl(0.028, 0.24, (0, 0, 0.2), "leather", sides=8)
    b.box((0.34, 0.07, 0.06), (0, 0, 0.34), "gold", bevel=0.015)
    b.prism([(-0.065, 0), (0.065, 0), (0.055, 0.68), (0, 0.82), (-0.055, 0.68)],
            0.03, (0, 0, 0.36), "steel", bevel=0.008)


@asset("weapons")
def dagger(b):
    b.cyl(0.04, 0.04, (0, 0, 0.02), "iron", sides=8)
    b.cyl(0.026, 0.16, (0, 0, 0.11), "leather", sides=8)
    b.box((0.18, 0.06, 0.04), (0, 0, 0.21), "iron", bevel=0.01)
    b.prism([(-0.05, 0), (0.05, 0), (0.06, 0.2), (0, 0.42), (-0.03, 0.2)],
            0.025, (0, 0, 0.22), "steel", bevel=0.006)


@asset("weapons")
def bow(b):
    pts = [(0.0, 0.0), (0.2, 0.22), (0.27, 0.5), (0.2, 0.78), (0.0, 1.0)]
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        length = math.hypot(x1 - x0, z1 - z0)
        b.cyl(0.03, length + 0.03, ((x0 + x1) / 2, 0, (z0 + z1) / 2), "wood",
              rot=(0, math.degrees(math.atan2(x1 - x0, z1 - z0)), 0), sides=7)
    b.cyl(0.045, 0.18, (0.265, 0, 0.5), "leather", sides=8)
    b.cyl(0.006, 1.0, (0, 0, 0.5), "cloth_cream", sides=5)
    b.cyl(0.012, 0.78, (0.12, 0, 0.5), "wood_dark", rot=(0, 90, 0), sides=6)
    b.cyl(0.035, 0.1, (0.55, 0, 0.5), "steel", rot=(0, 90, 0), top=0.0, sides=4)


@asset("weapons")
def gauntlet(b):
    b.cyl(0.11, 0.26, (0, 0, 0.13), "leather", top=0.09, sides=10, bevel=0.01)
    for z in (0.05, 0.2):
        b.cyl(0.118, 0.04, (0, 0, z), "iron", sides=10)
    b.box((0.25, 0.19, 0.22), (0, 0, 0.36), "iron", bevel=0.05)
    for i in range(4):
        b.box((0.055, 0.21, 0.09), (-0.09 + i * 0.06, -0.005, 0.5), "steel", bevel=0.02)
    b.box((0.09, 0.09, 0.14), (0.15, -0.04, 0.35), "iron", rot=(0, 25, 0), bevel=0.03)


@asset("weapons")
def shield(b):
    face = [(-0.34, 0.86), (0.34, 0.86), (0.34, 0.45), (0.0, 0.0), (-0.34, 0.45)]
    b.prism(face, 0.07, (0, 0, 0), "iron", bevel=0.02)
    b.prism([(x * 0.82, 0.07 + z * 0.84) for x, z in face], 0.05,
            (0, -0.03, 0), "cloth_blue")
    b.ball(0.1, (0, -0.07, 0.55), "gold", scale=(1, 0.55, 1), subdiv=2)
    b.box((0.06, 0.04, 0.62), (0, -0.06, 0.47), "gold")


# --------------------------------------------------------- event and UI props

@asset("props")
def chest(b):
    b.box((1.0, 0.6, 0.45), (0, 0, 0.225), "wood", bevel=0.03)
    b.cyl(0.3, 1.0, (0, 0, 0.45), "wood_dark", rot=(0, 90, 0), sides=12, bevel=0.02)
    for x in (-0.36, 0.36):
        b.box((0.09, 0.64, 0.47), (x, 0, 0.23), "gold", bevel=0.01)
        b.cyl(0.315, 0.09, (x, 0, 0.45), "gold", rot=(0, 90, 0), sides=12)
    b.box((0.16, 0.06, 0.2), (0, -0.31, 0.43), "gold", bevel=0.02)


@asset("props")
def weapon_rack(b):
    for x in (-0.75, 0.75):
        b.box((0.1, 0.1, 1.3), (x, 0, 0.65), "wood_dark")
        b.box((0.16, 0.7, 0.1), (x, 0, 0.05), "wood_dark")
    for z in (0.35, 1.1):
        b.box((1.6, 0.08, 0.1), (0, 0, z), "wood")
    for x, blade in ((-0.45, 0.85), (0.0, 0.65), (0.45, 0.95)):
        b.cyl(0.03, 0.3, (x, -0.09, 0.45), "leather", sides=7)
        b.box((0.24, 0.05, 0.05), (x, -0.09, 0.62), "iron")
        b.prism([(-0.05, 0), (0.05, 0), (0.0, blade)], 0.025, (x, -0.09, 0.64), "iron")


@asset("props")
def tent(b):
    b.cyl(1.3, 1.5, (0, 0, 0.75), "cloth_cream", top=1.05, sides=8)
    b.cyl(1.4, 0.8, (0, 0, 1.9), "cloth_red", top=0.0, sides=8)
    b.cyl(0.04, 0.45, (0, 0, 2.45), "wood_dark", sides=6)
    b.ball(0.08, (0, 0, 2.7), "gold")
    b.prism([(-0.4, 0), (0.4, 0), (0.0, 1.15)], 0.06, (0, -1.27, 0.02), "wood_dark",
            rot=(-8, 0, 0))
    b.box((0.1, 0.05, 0.34), (0.55, -1.17, 1.15), "cloth_red", rot=(-8, 0, 0))
    b.box((0.34, 0.05, 0.1), (0.55, -1.17, 1.15), "cloth_red", rot=(-8, 0, 0))


@asset("props")
def training_dummy(b):
    b.box((0.8, 0.12, 0.1), (0, 0, 0.05), "wood_dark")
    b.box((0.12, 0.8, 0.1), (0, 0, 0.05), "wood_dark")
    b.cyl(0.07, 1.2, (0, 0, 0.65), "wood", sides=8)
    b.cyl(0.24, 0.6, (0, 0, 1.15), "leather", top=0.28, sides=10, bevel=0.04)
    b.box((1.0, 0.09, 0.09), (0, 0, 1.3), "wood", bevel=0.02)
    b.ball(0.17, (0, 0, 1.65), "cloth_cream", subdiv=2)
    b.cyl(0.11, 0.03, (0, -0.27, 1.16), "cloth_red", rot=(90, 0, 0), sides=12)


@asset("props")
def gong(b):
    for x in (-0.8, 0.8):
        b.box((0.14, 0.14, 1.9), (x, 0, 0.95), "wood_dark", bevel=0.02)
        b.box((0.2, 0.7, 0.12), (x, 0, 0.06), "wood_dark", bevel=0.02)
    b.box((1.9, 0.18, 0.16), (0, 0, 1.92), "wood", bevel=0.03)
    for x in (-0.3, 0.3):
        b.cyl(0.015, 0.4, (x, 0, 1.7), "iron", sides=5)
    b.cyl(0.6, 0.08, (0, 0, 0.98), "gold", rot=(90, 0, 0), sides=20, bevel=0.02)
    b.ball(0.18, (0, -0.04, 0.98), "gold", scale=(1, 0.45, 1), subdiv=2)


@asset("props")
def crown(b):
    b.cyl(0.4, 0.22, (0, 0, 0.11), "gold", sides=10, bevel=0.02)
    for i in range(5):
        a = math.radians(-90 + i * 72)
        x, y = math.cos(a) * 0.33, math.sin(a) * 0.33
        b.cyl(0.1, 0.34, (x, y, 0.37), "gold", top=0.0, sides=4)
        b.ball(0.05, (x * 1.22, y * 1.22, 0.12), "cloth_red")


def preview(obj, out, name):
    """Front view beside a 1.8 m proxy, and a 3/4 view."""
    proxy = lib.Builder()
    height = obj.dimensions.z
    wide = obj.dimensions.x
    proxy.box((0.4, 0.25, 1.8), (wide / 2 + 0.5, 0, 0.9), "cloth_cream", bevel=0.1)
    ref = proxy.parts[0]
    cam = lib.render_setup((360, 360))
    tall = max(height, 1.8)
    lib.shoot(cam, (0.3, 0, tall / 2), (0, -1, 0), max(tall, wide + 1.2) * 1.12,
              out / f"{name}_front.png")
    ref.hide_render = True
    size = max(obj.dimensions) * 1.45
    lib.shoot(cam, (0, 0, height / 2), (-0.7, -1, 0.65), size, out / f"{name}_three.png")


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("--previews", type=Path)
    parser.add_argument("names", nargs="*")
    args = parser.parse_args(argv)
    report_path = ROOT / "assets/models/report.json"
    report = json.loads(report_path.read_text()) if report_path.exists() else {}
    for name in args.names or ASSETS:
        category, budget, fn = ASSETS[name]
        lib.reset()
        builder = lib.Builder()
        fn(builder)
        obj, stats = builder.finish(name)
        path = ROOT / "assets/models" / category / f"{name}.glb"
        path.parent.mkdir(parents=True, exist_ok=True)
        lib.export_glb(obj, path)
        stats["path"] = f"res://{path.relative_to(ROOT).as_posix()}"
        report[name] = stats
        over = " OVER BUDGET" if stats["tris"] > budget else ""
        print(f"ASSET {name}: {stats['tris']} tris, {stats['materials']} mats, "
              f"{stats['non_manifold']} non-manifold{over}")
        if args.previews:
            args.previews.mkdir(parents=True, exist_ok=True)
            preview(obj, args.previews, name)
    report_path.write_text(json.dumps(report, indent=1, sort_keys=True) + "\n")


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    main(argv)
