# Asset Provenance

All distributed visual assets in `assets/lab/` are original, project-authored assets created specifically for **SIGNAL LOST**. No pixels, compositions, logos, or UI elements from `visual_refernce/` are copied or embedded in the game.

| Asset path | Author / origin | Generator / version / date | License | Notes & edits |
| --- | --- | --- | --- | --- |
| `assets/lab/environment/lab_atlas.png` | SIGNAL LOST project (original procedural raster) | `tools/generate_lab_atlas.py` (Python stdlib `zlib`/`struct`/`math`/`random`), 2026-12-25 | Project license (original work, redistribution permitted) | 1024×1024 RGBA atlas, 44 regions, 48×48 visible tile size with 4 px extruded gutters (56 px pitch). Contains concrete/metal/grate/threshold floors, 16-mask beveled walls, conduit pipes, closed/open shortcut shutter, floor AO edges, 6 decals, and 6 wall-adjacent prop clusters. |
| `assets/lab/environment/atlas_manifest.json` | SIGNAL LOST project | `tools/generate_lab_atlas.py`, 2026-12-25 | Project license | Exact pixel-region manifest and wall adjacency mask mapping (`N=1, E=2, S=4, W=8`). |
| `assets/lab/actors/survivor_sheet.png` | SIGNAL LOST project (original procedural sprite sheet) | `tools/generate_actor_landmark_assets.py` (Python stdlib), 2026-12-25 | Project license | 192×240 RGBA, 48×48 frames (4 dirs × 4 frames + captive row). Field technician with respirator, backpack, expedition coat, and flashlight arm. |
| `assets/lab/actors/hunter_sheet.png` | SIGNAL LOST project (original procedural sprite sheet) | `tools/generate_actor_landmark_assets.py` (Python stdlib), 2026-12-25 | Project license | 256×256 RGBA, 64×64 frames (4 dirs × 4 frames). Asymmetric hunched creature with bone ridge, elongated skull, and hooked forelimbs. |
| `assets/lab/landmarks/landmarks_sheet.png` | SIGNAL LOST project (original procedural sprite sheet) | `tools/generate_actor_landmark_assets.py` (Python stdlib), 2026-12-25 | Project license | 288×144 RGBA, 48×48 frames. Signal terminal (4 states), cooperative relay cabinet (5 states), extraction pressure bulkhead (locked/unlocked). |

## Phase 05B.5 interface

- `assets/ui/lab-backdrop.png` is an original Signal Lost viewport still. It was rendered from generator-v2 seed 2026 with the existing Phase 05B.2 atlas, Phase 05B.3 beam and Phase 05B.4 original actor art. The staged camera closes in on the open shortcut, with player nameplates omitted. No external screenshot pixels are included.
- The interface uses the engine's embedded default typeface. Headings use Godot's `FontVariation` emboldening of the same fallback resource. No separate font files are distributed by this stage. Retain the engine's notices for the default Open Sans and embedded fallback fonts when packaging. [Godot font documentation](https://docs.godotengine.org/en/4.7/tutorials/ui/gui_using_fonts.html) · [Godot third-party notices](https://github.com/godotengine/godot/blob/master/COPYRIGHT.txt)

## Phase 05C audio assets

All 26 audio assets under `assets/audio/` (1,004 KiB total) are original, project-authored procedural WAV files synthesized at 22,050 Hz, 16-bit mono PCM using Python stdlib (`wave`, `struct`, `math`, `random`) via `tools/generate_audio_assets.py`. No external recordings, samples, copyrighted game audio, or paid dependencies are included.

| Group | Asset paths | Count | Duration / loop | License |
| --- | --- | --- | --- | --- |
| Ambience | `assets/audio/ambience/lab_hum.wav`, `blackout_drone.wav` | 2 | 4.0 s seamless loop (`LOOP_FORWARD`) | Project license (original work) |
| Footsteps (concrete & metal) | `assets/audio/sfx/step_concrete_0..2.wav`, `step_metal_0..1.wav` | 5 | One-shot variations | Project license (original work) |
| Hunter | `assets/audio/sfx/hunter_step_0..1.wav`, `hunter_breath.wav`, `hunter_pursue.wav`, `hunter_capture.wav` | 5 | One-shot cues | Project license (original work) |
| Machinery & world events | `assets/audio/sfx/machinery_loop.wav` (2.0 s loop), `fragment_complete.wav`, `door_servo.wav`, `lamp_click.wav`, `battery_low.wav`, `blackout_drop.wav`, `blackout_restore.wav`, `exit_unlock.wav`, `extracted.wav` | 9 | Loop / one-shot | Project license (original work) |
| Interface & outcomes | `assets/audio/ui/ui_click.wav`, `countdown_tick.wav`, `outcome_victory.wav`, `outcome_partial.wav`, `outcome_defeat.wav` | 5 | One-shot cues | Project license (original work) |

## Phase 08B release icon

- `assets/ui/app_icon.png`: original 256×256 RGBA desktop application icon synthesized with Python stdlib (`zlib`/`struct`/`math`) via `tools/generate_app_icon.py` in the `Industrial` palette. Project license (original work).

## Phase 05D sector props

| Asset path | Author / origin | Generator / date | License | Notes |
| --- | --- | --- | --- | --- |
| `assets/lab/environment/sector_props.png` | SIGNAL LOST project (original procedural raster) | `tools/generate_sector_props.py` (Python stdlib), 2026-12-25 | Project license (original work) | 288×288 RGBA, 36 frames of 48 px: five sector rows of wall props and floor details plus one row of shared floor markings. No reference-image pixels. |

Phase 05 acceptance (2026-12-25): `lab_atlas.png` and `sector_props.png` were regenerated from their original project generators with softer floor seams and baked contact shadows. No external material was added.

## Phase 05E.2 Forgotten Bunker assets (2026-12-25)

Project-authored procedural originals under the project license; Python stdlib only, no external pixels, recordings or samples.

| Asset paths | Generator |
| --- | --- |
| `assets/bunker/bunker_atlas.png`, `bunker_regions.png`, `bunker_landmarks.png` | `tools/generate_bunker_assets.py` |
| `assets/audio/ambience/bunker_vent.wav`, `bunker_blackout.wav`; `assets/audio/sfx/bunker_transformer.wav`, `bunker_door.wav`, `bunker_radio.wav`, `step_bunker_concrete_0..2.wav`, `step_bunker_plate_0..1.wav` | `tools/generate_bunker_audio.py` |

## Phase 05E.3 Hollow Woods assets (2026-12-25)

Project-authored procedural originals under the project license; Python stdlib only, no external pixels, recordings or samples.

| Asset paths | Generator |
| --- | --- |
| `assets/woods/woods_atlas.png`, `woods_regions.png`, `woods_landmarks.png`, `woods_canopy.png` | `tools/generate_woods_assets.py` |
| `assets/audio/ambience/woods_wind.wav`, `woods_blackout.wav`; `assets/audio/sfx/woods_generator.wav`, `woods_gate.wav`, `woods_signal.wav`, `step_woods_soil_0..2.wav`, `step_woods_gravel_0..1.wav`, `step_woods_timber_0..1.wav` | `tools/generate_woods_audio.py` |
