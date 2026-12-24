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
