# Phase 05B.4 Report — Production Character, Hunter & Objective Assets

**Status:** **Complete.** Replaced placeholder circle/diamond actors and square objective outlines with original, cohesive top-down survival-horror sprites integrated with the Phase 05B.2 environment and Phase 05B.3 wall-occluded lighting & visibility gate. Verified visually on Godot `4.7.2.stable.arch_linux.ed1daf0bf`, OpenGL 4.6 Compatibility, Intel UHD Graphics (Mesa 26.2.5), and across all headless regression suites.

## Implemented assets & architecture

- **Survivors** (`assets/lab/actors/survivor_sheet.png`, `192×240` RGBA, `4.9 KiB`, `48×48` frames, 4 directions × 4 frames + captive row):
  - Field technician with padded expedition shoulders, utility backpack, pale respirator helmet, dark visor, swinging left arm, extended right arm holding an aluminum flashlight with warm tip glint, contact shadow, and curled restrained captive pose.
  - Restrained deterministic team tinting in `ui/lab_actors.gd` (no bright neon colors).
- **Hunter** (`assets/lab/actors/hunter_sheet.png`, `256×256` RGBA, `13 KiB`, `64×64` frames, 4 directions × 4 frames):
  - Distinct asymmetric non-human silhouette: hunched dark-sinew ribcage, pale bone spine ridge, elongated narrow skull with sunken dark sockets, long articulated hooked forelimbs, and gaunt hind legs.
- **Objective machinery** (`assets/lab/landmarks/landmarks_sheet.png`, `288×144` RGBA, `1.5 KiB`, `48×48` frames):
  - Signal fragment terminal (CRT screen, keyboard deck, LEDs across ready/working/paused/complete + local progress bar).
  - Cooperative relay cabinet (paired A/B breaker housing across ready/solo/co-op/paused/complete with link bar).
  - Extraction pressure bulkhead (locked red bar vs unlocked mint-green chevron beacon).
  - Dynamic shortcut shutter uses the Phase 05B.2 industrial slatted door (`door_closed` / `door_open`) updated on committed `map_revision`.
- **Animation & visibility** ([ui/lab_actors.gd](../../../ui/lab_actors.gd), [ui/lab_landmarks.gd](../../../ui/lab_landmarks.gd)):
  - Pooled `Sprite2D` actors driven strictly by rendered pose velocity (idle `<8 px/s`, walk `8–160 px/s`, sprint `>160 px/s`); resets stride cleanly on snap, checkpoint, and round reset.
  - **Strict Phase 05B.3 visibility gate preserved:** every nonlocal survivor, hunter sprite, contact shadow, restraint ring, and label is gated by `LabLighting.is_actor_visible(display_pose, current_pose)`. Escaped/eliminated/unavailable actors hide immediately.
  - **Headless isolation:** both modules skip texture loading and sprite creation when `DisplayServer.get_name() == "headless"`.
  - Zero new RPCs, zero network messages, zero changes to `gameplay/`, `networking/`, `Maze.digest()`, or collision.

## Files created and modified

**Created**
- [tools/generate_actor_landmark_assets.py](../../../tools/generate_actor_landmark_assets.py)
- `assets/lab/actors/survivor_sheet.png`
- `assets/lab/actors/hunter_sheet.png`
- `assets/lab/landmarks/landmarks_sheet.png`
- [ui/lab_actors.gd](../../../ui/lab_actors.gd)
- [ui/lab_landmarks.gd](../../../ui/lab_landmarks.gd)
- [tests/actors_landmarks_regression.gd](../../../tests/actors_landmarks_regression.gd)
- [tools/capture_05b4.gd](../../../tools/capture_05b4.gd)
- `docs/phase-05b4-screenshots/01-survivor-terminal-working.png` through `08-blackout-active.png`
- [PHASE_05B4_REPORT.md](PHASE_05B4_REPORT.md)

**Modified**
- [ui/arena_view.gd](../../../ui/arena_view.gd) — integrates `LabActors`, hides circle/diamond placeholders when art is loaded, resets stride on hunter events/checkpoints/door commits, adds explicit `: bool` types.
- [ui/laboratory_view.gd](../../../ui/laboratory_view.gd) — integrates `LabLandmarks` with `marker_material`, suppresses old square outlines when art is loaded, refreshes on `complete_changed`.
- [assets/PROVENANCE.md](../../../assets/PROVENANCE.md) — added provenance for all three new sprite sheets.
- [PROGRESS.md](../../PROGRESS.md) — Phase 05B.4 handoff entry.

## Screenshot verification (`930×713`, Intel UHD Compatibility)

| Screenshot | Observation |
| --- | --- |
| [01-survivor-terminal-working.png](../../screenshots/phase-05b4-screenshots/01-survivor-terminal-working.png) | Two technicians in flashlight cone next to modeled working terminal with CRT glow and progress bar. |
| [02-hunter-visible-open-door.png](../../screenshots/phase-05b4-screenshots/02-hunter-visible-open-door.png) | Hunter creature clearly visible inside the warm wall-occluded cone through the open hazard-striped shortcut doorway. |
| [03-hunter-hidden-closed-door.png](../../screenshots/phase-05b4-screenshots/03-hunter-hidden-closed-door.png) | Same doorway closed: flashlight stops cleanly at the shutter and the hunter is completely hidden. |
| [04-captured-rescue.png](../../screenshots/phase-05b4-screenshots/04-captured-rescue.png) | Curled restrained captive with muted lavender ring & `34s · Rescue` label next to teammate. |
| [05-coop-relay.png](../../screenshots/phase-05b4-screenshots/05-coop-relay.png) | Modeled relay breaker cabinet (`A`) with amber indicator and progress bar. |
| [06-exit-locked.png](../../screenshots/phase-05b4-screenshots/06-exit-locked.png) | Heavy pressure bulkhead with red lock bar lit cleanly by flashlight. |
| [07-exit-unlocked.png](../../screenshots/phase-05b4-screenshots/07-exit-unlocked.png) | Same bulkhead unlocked with mint-green chevron beacon. |
| [08-blackout-active.png](../../screenshots/phase-05b4-screenshots/08-blackout-active.png) | Completed green terminal, two technicians, exit arrow, and subtle red emergency blackout floor pool. |

## Regression results & standalone timing

- `actors_landmarks_regression.gd`: **14 passed, 0 failed**
- `lighting_regression.gd`: **15 passed, 0 failed** (all Phase 05B.3 checks preserved)
- `complete_regression.gd`: **1,555 passed, 0 failed**
- `hunter_regression.gd`: **46 passed, 0 failed**
- `arena_regression.gd`: **28 passed, 0 failed**
- `procedural_regression.gd`: **1,855 passed, 0 failed** (seed-0 digests unchanged)
- Python unit tests (`unittest discover -s tests -v`): **11 passed, 0 failed**
- Headless main-scene boot: **exit 0**
- Standalone 360-frame capture loop (`930×713`, uncapped without `Engine.max_fps = 60` in capture script): **P50 `6.935 ms`, P95 `7.291 ms`, P99 `7.460 ms`, max `7.551 ms`**. *(Standalone fixture only — does not establish 7-player multiplayer or 1080p performance.)*

## Remaining limitations & Phase 05B.5 integration

- Floating actor names and old HUD panel styling remain placeholder text (owned by **Phase 05B.5**).
- Remote survivor facing uses observed motion delta (standing remote players retain their last facing).
- In `tools/capture_05b4.gd`, calling `set_physics_process(false)` on `_step == 0` pauses the live tick after `_ready()`; real gameplay does not use this script.
- Next stage (**Phase 05B.5**) owns the professional menu, lobby, focused HUD, and individual outcome screens, reading `complete_summary.rows`, `signal_round`, and client-local LOS hints.
