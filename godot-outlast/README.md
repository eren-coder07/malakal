# Asylum Trials (Godot 4.3, Compatibility renderer)

First-person survival-horror prototype in the style of *Outlast*.
Find 3 documents, unlock the east gate, escape the guard, Dr. Rick and the patients.

**Controls:** WASD move · Shift run · Ctrl/C crouch · N night vision (drains battery) · F flashlight · E interact · R restart

## Scenes (all real `.tscn`, editable in the Godot editor)
- `main.tscn` – WorldEnvironment + Level + Player + HUD
- `scenes/level.tscn` – walls, floor, ceiling, door frames, every prop/lamp/pickup/enemy placed as its own node
- `scenes/props/*`, `scenes/items/*`, `scenes/enemies/*`, `scenes/player.tscn`, `scenes/hud.tscn`
- `tools/build_scenes.gd` regenerates all scenes: `godot --headless --path . --script res://tools/build_scenes.gd`

## Tests
`godot --path . -- --selftest` (navmesh, pickups, chase, damage, death, win) · `-- --shots=<dir>` writes screenshots.

## Asset sources
- Outlast characters (Guard, Dr. Rick, Patients) – rips from p3dm.ru/xfsearch/Outlast (model: Red Barrels, rip: devilsnake88, **"Personal use only"**). Not committed to git; place in `assets/chars/`.
- Night-vision frame, vignettes, blood and icons – outlasttrialsstats.com/game-assets (Red Barrels art). Not committed; place in `assets/ui/`.
- Props & textures – Poly Haven (CC0): wheelchair_01, old_bed_frame, wooden_crate_01, barrel_03, metal_office_desk, industrial_storage_cart, vintage_cabinet_01, caged_hanging_light, binder_notebook, medical_box, vintage_video_camera; textures peeling_painted_wall, dirty_tiles, ceiling_interior, rusty_metal_02.
- Sketchfab models were not used (downloads require an API token).
