"""Renders card and event art from the same models the game uses.

    python tools/blender/render_art.py [id ...]
"""
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import lib  # noqa: E402
import build_assets  # noqa: E402

ROOT = build_assets.ROOT
RED, BLUE, GREEN = "5a1f1c", "1f3052", "1e4030"
GOLD, VIOLET, OLIVE = "5a4318", "352452", "3b4a18"

# id -> (background, [(model, x, z, tilt degrees, scale)])
CARDS = {
    "strike": (RED, [("sword", 0, 0, 40, 1)]),
    "guard": (BLUE, [("shield", 0, 0, 0, 1)]),
    "mend": (GREEN, [("brazier", 0, 0, 0, 1)]),
    "tag_out": (VIOLET, [("sword", -0.2, 0, -30, 1), ("dagger", 0.25, 0, 30, 1.6)]),
    "rally": (GOLD, [("banner", 0, 0, 0, 1)]),
    "quick_jab": (RED, [("dagger", 0, 0, -55, 1)]),
    "sweeping_blow": (RED, [("sword", 0, 0, 75, 1)]),
    "toxic_barb": (OLIVE, [("bow", 0, 0, 25, 1)]),
    "disarm": ("33363c", [("gauntlet", -0.2, 0, 0, 1), ("dagger", 0.3, 0.1, 70, 1)]),
    "power_strike": (RED, [("gauntlet", -0.25, 0, -20, 1), ("sword", 0.25, 0, 30, 1)]),
    "shield_wall": (BLUE, [("shield", -0.5, 0, 0, 1), ("shield", 0.5, 0, 0, 1), ("shield", 0, -0.12, 0, 1.1)]),
    "concussive_blow": (GOLD, [("gong", 0, 0, 0, 1)]),
    "venom_coat": (OLIVE, [("dagger", -0.12, 0, 35, 1), ("dagger", 0.12, 0, -35, 1)]),
    "healing_light": (GREEN, [("tent", 0, 0, 0, 1)]),
    "second_line": (VIOLET, [("shield", -0.3, 0, 8, 1), ("shield", 0.3, 0.15, -8, 0.8)]),
    "focus": ("1d4650", [("training_dummy", 0, 0, 0, 1)]),
    "flurry": (RED, [("sword", -0.2, 0, -35, 1), ("sword", 0.2, 0, 35, 1)]),
    "war_cry": (GOLD, [("banner", -0.7, 0, -8, 1), ("banner", 0.7, 0, 8, 1)]),
    "deathcap": (OLIVE, [("bow", -0.15, 0, -20, 1), ("dagger", 0.35, 0.1, 25, 1.4)]),
    "second_wind": (GREEN, [("brazier", -0.45, 0, 0, 1), ("brazier", 0.45, 0, 0, 1)]),
    "rending_cut": (RED, [("dagger", 0, 0, 125, 1)]),
    "purge": (GREEN, [("brazier", 0, 0, 0, 1), ("shield", 0.6, 0, 12, 0.8)]),
    "counterstance": (BLUE, [("shield", -0.2, 0, -10, 1), ("sword", 0.3, 0.05, 30, 1)]),
    "adrenaline": (GOLD, [("gauntlet", 0, 0, 0, 1)]),
    "executioner": (RED, [("sword", 0, 0, 180, 1.2), ("crown", 0, -0.3, 0, 0.5)]),
    "whirlwind": (RED, [("sword", 0, 0.3, 0, 1), ("sword", 0, 0.3, 120, 1), ("sword", 0, 0.3, 240, 1)]),
    "iron_oath": (BLUE, [("shield", 0, 0, 0, 1), ("crown", 0, 0.92, 0, 0.7)]),
    "kingslayer": (RED, [("crown", -0.2, 0, -25, 0.9), ("sword", 0.2, 0, 45, 1)]),
    "last_stand": (GOLD, [("shield", 0, 0, 0, 1), ("sword", -0.45, 0, -25, 1), ("sword", 0.45, 0, 25, 1)]),
    "royal_remedy": (GREEN, [("chest", 0, 0, 0, 1), ("crown", 0, 0.77, 0, 0.7)]),
}
EVENTS = {
    "sponsor": (GOLD, [("chest", 0, 0, 0, 1), ("crown", 1.0, 0, -12, 0.7)]),
    "armory": ("33363c", [("weapon_rack", 0, 0, 0, 1), ("shield", 1.25, 0, 8, 1)]),
    "healer": (GREEN, [("tent", 0, 0, 0, 1), ("brazier", 2.0, 0, 0, 1)]),
    "sparring": (BLUE, [("training_dummy", 0, 0, 0, 1), ("sword", 0.9, 0.4, 25, 1.2)]),
    "exhibition": (RED, [("gong", 0, 0, 0, 1), ("banner", -1.8, 0, 0, 0.8), ("banner", 1.8, 0, 0, 0.8)]),
    "royal_box": (VIOLET, [("throne", 0, 0, 0, 1), ("banner", -1.9, 0, 0, 1), ("banner", 1.9, 0, 0, 1)]),
    "old_champion": ("4a3522", [("shield", -0.5, 0, -8, 1.2), ("sword", 0.4, 0, 15, 1.2), ("pillar", 1.6, 0, 0, 0.45)]),
}


def import_model(name):
    category = build_assets.ASSETS[name][0]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / "assets/models" / category / f"{name}.glb"))
    return [o for o in bpy.data.objects if o not in before and o.type == "MESH"][0]


def render(out_name, background, items, size):
    lib.reset()
    placed = []
    for model, x, z, tilt, scale in items:
        obj = import_model(model)
        obj.rotation_mode = "XYZ"
        height = obj.dimensions.z
        # Tilt about the model's middle; a layer further from 0 sits behind.
        centre = Vector((0, 0, height / 2))
        matrix = (Matrix.Translation((x, len(placed) * 0.05, z + height / 2 * scale))
                  @ Matrix.Rotation(math.radians(tilt), 4, "Y")
                  @ Matrix.Scale(scale, 4) @ Matrix.Translation(-centre))
        obj.matrix_world = matrix
        placed.append(obj)
    bpy.context.view_layer.update()
    corners = [o.matrix_world @ Vector(c) for o in placed for c in o.bound_box]
    lo = Vector(map(min, zip(*corners)))
    hi = Vector(map(max, zip(*corners)))
    mid = (lo + hi) / 2
    aspect = size[0] / size[1]
    span = max(hi.x - lo.x, (hi.z - lo.z) * aspect) * 1.3
    cam = lib.render_setup(size, samples=48, world=lib._linear(background)[:3])
    lib.shoot(cam, mid, (-0.25, -1, 0.3), span, ROOT / "art/cards" / f"{out_name}.png")


def main(wanted):
    cards = json.loads((ROOT / "data/actions.json").read_text())["cards"]
    events = json.loads((ROOT / "data/events.json").read_text())["events"]
    missing = [c["id"] for c in cards if c["id"] not in CARDS]
    missing += [e["id"] for e in events if e["id"] not in EVENTS]
    if missing:
        sys.exit(f"No art recipe for: {missing}")
    for name, (bg, items) in CARDS.items():
        if not wanted or name in wanted:
            render(name, bg, items, (260, 128))
    for name, (bg, items) in EVENTS.items():
        if not wanted or name in wanted:
            render(f"event_{name}", bg, items, (1240, 170))


if __name__ == "__main__":
    main(sys.argv[1:])
