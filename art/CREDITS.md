# Art credits and licences

Every image the game ships, or shows on the Steam page and in trailers, needs
clear permission for commercial use: one you made, one bought with a commercial
licence, or one in the public domain. Record each one here before it goes in.

Card and event images in `art/cards/` are renders of this repository's own
models (`tools/blender/render_art.py` and `build_fighters.py`). Champion and enemy
bodies start from Blender Studio's CC0 Human Base Meshes.

## How to add a card image

1. Save it as `art/cards/<id>.png`, where `<id>` is the champion or card id from
   `data/champions.json` or `data/actions.json` (for example `marksman.png` or
   `power_strike.png`). For an arena event's picture, use `event_<id>.png` with
   the id from `data/events.json` (for example `event_sponsor.png`).
2. Open the project in Godot once so it imports the image.
3. Add a row below.

| File | Used for | Source (link or "made by me") | Licence | Commercial use OK? | Date added |
|------|----------|-------------------------------|---------|--------------------|------------|
| `art/cards/*.png` | card and event art | made for this project by `tools/blender/render_art.py` | Project's own | Yes | 2026-12-22 |
| `assets/models/**/*.glb` | 3D arenas, weapons, props | made for this project by `tools/blender/build_assets.py` | Project's own | Yes | 2026-12-22 |
| `assets/models/{champions,enemies}/*.glb`, their portraits | champions and enemies | body: [Human Base Meshes v1.4.1](https://download.blender.org/demo/asset-bundles/human-base-meshes/) (Blender Studio); gear made for this project | CC0 (body) | Yes | 2026-12-22 |
