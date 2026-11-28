# HOLLOWBROOK (Godot 4.3, Compatibility renderer)

Story-driven first-person survival horror in the style of *Outlast*.
**1987.** An anonymous tip sends freelance journalist Elias Crane to the closed Hollowbrook Sanatorium.

1. **Main menu** (haunted-estate backdrop, rain, thunder, music) → *New Game*
2. **Intro story cards**
3. **The drive** – you drive the REAL Outlast Jeep along a night highway in first person: four separate wheels that spin and
   steer, suspension pitch/roll/bumps, the Jeep's own dashboard (speedometer + RPM needles, radio), a steering wheel that turns
   and real hands that ride the rim. Radio chatter, crows, wolves, a dying engine, someone knocking on the glass…
4. **The estate** – get out, walk up the gravel drive past the iron gate; something watches from the balcony
5. **The asylum** – find 3 founder pages. Page 1 wakes the **Monster**, page 2 cuts the power and wakes the **Priest**.
   Evade the guard, Dr. Rick and the patients, unlock the east gate and escape → ending cards.

**Controls:** WASD move · Shift run · Ctrl/C crouch · N night vision (uses battery) · F flashlight · E interact · Esc pause
Driving: W gas · S brake · A/D steer · mouse looks around the cabin.

## HUD
Camcorder viewfinder (REC + timecode), segmented battery gauge, found-pages tracker, objective card, contextual vitals bar and stamina ring, key-cap interaction prompt, document panels, speedometer + distance bar while driving, danger indicator. Uses the Outlast Trials UI art.

## Mobile / Android
- Touch controls (auto on phones, or Settings → Controls → Touch controls, or `--touch` on desktop): virtual stick, drag-to-look,
  USE / RUN / SNEAK / flashlight / night-vision / pause buttons; steering, gas and brake buttons while driving; RETRY / MENU on game over.
  `touch_input.gd` injects the same key events as the keyboard and feeds analog values to `player.gd` / `car.gd`.
- First run on a phone starts on the Low preset: 60% 3D resolution (the 3D world renders into a SubViewport that is scaled up while
  the HUD stays sharp), no shadows, linear tonemap, no item-glow lights, lamps only light near the player, props/lamps beyond 16 m and
  trees beyond 40 m are not drawn, fewer positional-audio nodes, thinner rain, 60 fps cap. Settings → Graphics → *3D resolution* and
  *Show FPS counter* (Display) help tuning.
- The APK build (`tools/build_android.sh`) additionally: caps textures (512 px), uses single-texture materials (no normal/roughness
  maps, no triplanar), decimates heavy props and enemy meshes (`tools/mesh_decimate.gd`, ~240k -> ~20k visible triangles), and ships a
  pre-baked navmesh (`scenes/level_nav.res`; regenerate after changing the level with `godot --path . res://main.tscn -- --bakenav`).
- Build an APK: install Godot 4.3 + its Android export templates, Android SDK (build-tools 34.0.0, platform 34), a JDK, point
  Editor Settings → Export → Android at them (and at a keystore), then run `tools/build_android.sh /path/to/godot out.apk`.
  It builds from a temp copy with texture caps (512 px, Jeep/hands 1024 px) and unused assets excluded (~120 MB, arm64-v8a, Android 5.0+).
- The APK embeds the Red Barrels rips (personal use only) – do not publish it.

## Settings (main menu and pause menu, saved to `user://settings.cfg`)
Gamma, brightness, contrast, saturation, film grain · fullscreen, V-Sync, FPS cap · quality presets (Low/Med/High/Ultra),
MSAA, shadows, view distance, rain density, FOV · master/music/SFX/ambience volume, subtitles ·
mouse sensitivity, invert Y, head-bob/view-model sway.

## Project layout (everything is a real `.tscn`, editable in the Godot editor)
- `scenes/menu.tscn` (main scene), `scenes/story.tscn`, `scenes/outdoor.tscn` (road, car, estate), `main.tscn` (asylum)
- `scenes/level.tscn` – every wall, prop, lamp, pickup and enemy placed as its own node
- `scenes/world/` house, estate, trees · `scenes/car.tscn` · `scenes/player.tscn` · `scenes/arms.tscn` (IK hands)
- `scenes/enemies/` guard, Dr. Rick, patients, **monster**, **priest** (FBX skeletons posed procedurally)
- Autoloads: `settings.gd` (options + post-processing), `sfx.gd` (audio), `game.gd` (scene flow, fades, subtitles)
- Regenerate scenes (after placing the ripped assets): `godot --headless --path . res://tools/build_runner.tscn` then `res://tools/build_world_runner.tscn`
- Regenerate audio: `python3 tools/synth_audio.py` (all 37 sounds are synthesised, numpy only)

## Tests
- `godot --path . res://main.tscn -- --selftest` – asylum: navmesh, collisions, pickups, enemies (guard/monster/priest), blackout, win
- `godot --path . res://scenes/outdoor.tscn -- --selftest` – drive: acceleration, staying on road, story beats, stall, exit car, door, walls
- touch tests run inside both self-tests (virtual stick, look drag, every button, pedals, steering)
- `godot --path . -- --tour=<dir>` – walks menu → settings → story → drive → estate → asylum and saves screenshots

## Asset sources
- Outlast characters (Guard, Dr. Rick, Patients, Monster, Priest) – rips from p3dm.ru/xfsearch/Outlast
  (model: Red Barrels, rip: devilsnake88, **"Personal use only"**). Not committed; place in `assets/chars/`.
- UI art (night-vision frame, vignettes, blood, icons) – outlasttrialsstats.com/game-assets (Red Barrels art). Not committed; `assets/ui/`.
- Props, trees, gate, door, statues, street lamps, camcorder, textures – Poly Haven (CC0).
- Audio – 57 sounds generated by `tools/synth_audio.py` (footsteps, heartbeat, car, whispers, distant screams, music box, knocks, chains, crows, wolves, radio garble, raspy breathing, risers…). Random 3D scares play around you in the asylum and escalate as you find pages.
- First-person arms – the REAL Outlast player model (Miles, p3dm.ru, Red Barrels): sleeves + hands are cut from the original mesh and bent at the elbow by `arms.gdshader` (IK in `arms.gd`). Not committed (`assets/chars/miles/`).
- Car – the Jeep from Outlast (p3dm.ru, Red Barrels, **personal use only**; not committed, `assets/chars/jeep/`). `tools/build_world.gd` splits its four wheels out of the baked mesh, levels the body, finds the steering-wheel centre/axis, and `car.gd` drives the rig bones (steering wheel, door, speedometer, RPM).
- House and estate – built from primitives (+ Poly Haven door/lamps/statues/gate).
- Sketchfab models were not used (downloads require an API token).
