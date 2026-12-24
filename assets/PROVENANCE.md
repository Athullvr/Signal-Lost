# Asset Provenance

All distributed visual assets in `assets/lab/` are original, project-authored assets created specifically for **SIGNAL LOST**. No pixels, compositions, logos, or UI elements from `visual_refernce/` are copied or embedded in the game.

| Asset path | Author / origin | Generator / version / date | License | Notes & edits |
| --- | --- | --- | --- | --- |
| `assets/lab/environment/lab_atlas.png` | SIGNAL LOST project (original procedural raster) | `tools/generate_lab_atlas.py` (Python stdlib `zlib`/`struct`/`math`/`random`), 2026-12-25 | Project license (original work, redistribution permitted) | 1024×1024 RGBA atlas, 44 regions, 48×48 visible tile size with 4 px extruded gutters (56 px pitch). Contains concrete/metal/grate/threshold floors, 16-mask beveled walls, conduit pipes, closed/open shortcut shutter, floor AO edges, 6 decals, and 6 wall-adjacent prop clusters. |
| `assets/lab/environment/atlas_manifest.json` | SIGNAL LOST project | `tools/generate_lab_atlas.py`, 2026-12-25 | Project license | Exact pixel-region manifest and wall adjacency mask mapping (`N=1, E=2, S=4, W=8`). |
