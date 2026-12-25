# Phase 05B.2 Report — Production Environment Rendering & Laboratory Assets

**Status:** **Complete (standalone Phase 05B.2 slice verified visually on Intel UHD Compatibility and headless regressions passed).** Ready for Phase 05B.3 (lighting, shadows, and visibility). Phase 05B.3 has not been started.

## Implemented environment features

- **Original 1024×1024 RGBA atlas** (`assets/lab/environment/lab_atlas.png`, **59,308 B** compressed, **~4 MiB** uncompressed — well under the 16 MiB budget) with **44 regions** on a 56 px pitch (`48×48` visible + `4 px` extruded gutters):
  - **Floors:** 4 matte sealed concrete variants (mottling, expansion joints, softened hairline crack, double seam, damp stain), 2 worn brushed-steel deck plates with corner rivets, recessed floor drain grate, muted amber hazard threshold.
  - **Walls:** All 16 cardinal adjacency masks (`N=1, E=2, S=4, W=8`) with deep dark void/charcoal core (`#0A0E10`–`#12181B`), 7 px inward beveled concrete/steel face, crisp `#737B78` specular edge lip, structural seams, and corner brackets.
  - **Dynamic door & trims:** Closed slatted industrial shutter with amber warning strips, open doorway threshold with green side rails, horizontal/vertical twin conduit pipes, and 4-edge floor ambient occlusion gradients.
  - **Decals & prop clusters:** 6 low-profile floor decals (branching crack, oil/coolant stain, scattered lab papers, curved cable, restrained debris, boot scuffs) and 6 wall-adjacent prop clusters (steel cabinet, analyzer console with dark CRT & trailing cable, stacked sample cases, drain/pipe patch, utility vent grille, coiled cable bundle).
- **TileMapLayer integration** in [ui/laboratory_view.gd](../../../ui/laboratory_view.gd) with explicit layer ordering:
  1. `LaboratoryView._draw()` (`z=0`): `#080B0D` void exterior surround (eliminates off-map gray margins) and headless fallback.
  2. `_floor_layer` (`z=1`): batched `TileMapLayer` floor foundation.
  3. `_detail_layer` (`z=2`): baked AO edges, sparse decals (~1 per 5 eligible floor cells), corridor conduits, and room prop clusters (`deg >= 3`, keeping 1-tile corridors clear and reserving pads/exit/spawns/door).
  4. `_wall_layer` (`z=3`): batched `TileMapLayer` beveled walls & shortcut shutter (refreshes only the door cell + 4 cardinal neighbors on committed `map_revision` changes).
  5. `_marker_layer` (`z=4`): existing functional station (`T`/`R`/`OK`) and exit (`LOCK`/`EXIT`) markers retained until Phase 05B.4.
- **Camera framing & bounds** in [ui/arena_view.gd](../../../ui/arena_view.gd): clamps camera to map extent when larger than view, centers on axis when smaller, scales zoom to target ~17–19 × 9–11 tiles at 16:9, and calls `refresh_markers()` on `complete_changed`.
- **Headless isolation:** Atlas loading and `TileMapLayer` creation are skipped when `DisplayServer.get_name() == "headless"`. Zero tile collision/navigation, zero network replication, zero changes to `Maze.digest()`, generator v2, or protocol v4.

## Files created and modified

**Created**
- [tools/generate_lab_atlas.py](../../../tools/generate_lab_atlas.py) — deterministic Python stdlib atlas generator.
- `assets/lab/environment/lab_atlas.png` — 1024×1024 RGBA atlas (44 regions).
- [assets/lab/environment/atlas_manifest.json](../../../assets/lab/environment/atlas_manifest.json) — exact region coordinates and wall mask bits.
- [assets/PROVENANCE.md](../../../assets/PROVENANCE.md) — asset origin, generator, and license record.
- [tools/capture_05b2.gd](../../../tools/capture_05b2.gd) — standalone visual capture script.
- `docs/phase-05b2-screenshots/01-room-seed2026.png` through `05-room-seed42-7p.png`.
- [PHASE_05B2_REPORT.md](PHASE_05B2_REPORT.md) (this file).

**Modified**
- [ui/laboratory_view.gd](../../../ui/laboratory_view.gd) — TileMapLayer + overlay rendering, deterministic per-cell cosmetic hashing (`COSMETIC_SALT`), incremental door-region refresh, `_ready()` rebuild guard, void surround.
- [ui/arena_view.gd](../../../ui/arena_view.gd) — camera bounds/zoom in `_follow_player()`, `refresh_markers()` call on `complete_changed`.
- [PROGRESS.md](../../PROGRESS.md) — Phase 05B.2 handoff entry.

## Visual review (Godot 4.7.2 Compatibility, Intel UHD Graphics, Mesa 26.2.5)

Window requests of `1280×720` were compositor-clamped to `930×713` (matching Phase 05A baseline resolution for direct comparison). Zero Godot rendering warnings or runtime errors.

| Screenshot | Path | Observation |
| --- | --- | --- |
| Baseline (before) | [03-lamp-off.png](../../screenshots/visual-baseline/03-lamp-off.png) | Flat blue-gray grid with uniform seams, no wall depth, no props/decals, gray off-map margins. |
| Representative room (seed 2026) | [01-room-seed2026.png](../../screenshots/phase-05b2-screenshots/01-room-seed2026.png) | Sealed concrete, steel plates, recessed drain grates, wall-hugging consoles with cables, 7 px beveled walls with `#737B78` lip, AO edges, and `#080B0D` void surround. |
| Shortcut door closed (rev 0) | [02-door-closed-seed2026.png](../../screenshots/phase-05b2-screenshots/02-door-closed-seed2026.png) | Heavy slatted shutter with amber strips flanked by hazard thresholds, conduit pipes, grates, papers, scuffs, coiled cable. |
| Shortcut door open (rev 1) | [03-door-open-seed2026.png](../../screenshots/phase-05b2-screenshots/03-door-open-seed2026.png) | Same camera: shutter replaced by open threshold with green side rails; adjacent wall trims updated cleanly. |
| Exterior boundary | [04-edge-boundary-seed2026.png](../../screenshots/phase-05b2-screenshots/04-edge-boundary-seed2026.png) | Clean dark `#080B0D` void beyond outer walls; zero gray margins. |
| Second pinned seed (seed 42, 7p) | [05-room-seed42-7p.png](../../screenshots/phase-05b2-screenshots/05-room-seed42-7p.png) | Distinct deterministic cosmetic variation across a larger 27×21 map. |

## Remaining differences vs reference images (deferred to 05B.3–05B.6)

- Real darkness, dynamic wall-occluded flashlight shadows, emergency red practicals, and hunter LOS hiding belong to **Phase 05B.3**.
- Dedicated technician/hunter sprites and modeled landmark cabinets/bulkheads belong to **Phase 05B.4**.
- Menu, lobby, HUD, and outcome screen redesigns belong to **Phase 05B.5**.
- Minor geometry polish: wall inner corners use clean squared 4-cardinal bevels (no diagonal corner miters yet); conduit pipes can be nudged closer to wall lips in 05B.6.

## Regression verification

- `complete_regression.gd`: **1,555 passed, 0 failed** (unchanged digests & descriptors across 300 seed/band pairs).
- `procedural_regression.gd`: **1,855 passed, 0 failed** (seed-0 frozen digests unchanged).
- `hunter_regression.gd`: **46 passed, 0 failed**.
- `arena_regression.gd`: **28 passed, 0 failed**.
- Python unit tests (`unittest discover -s tests -v`): **11 passed, 0 failed**.
- Headless main-scene boot (`--quit-after 5`): **exit 0**.
- `project.godot` verified free of `McpBridge`.

## Exact integration points for Phase 05B.3

1. Bind lighting/occluders to `LaboratoryView.show_map(map, revision, signal_round)` and rebuild affected `LightOccluder2D` edges whenever `revision` or `signal_round.door_value` changes.
2. Read `Maze.floor_at()` and committed `Maze.tiles` (read-only) using `Maze.CELL_SIZE = 48` so occluders align exactly with `_wall_layer`.
3. Keep `CanvasModulate` + `PointLight2D` + `LightOccluder2D` on world canvas layers and leave HUD unmodulated.
4. Expose `is_actor_visible(display_pose, current_pose)` from `ui/lab_lighting.gd` for `ui/arena_view.gd` and Phase 05B.4.
