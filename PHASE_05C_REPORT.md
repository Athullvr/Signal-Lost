# SIGNAL LOST — Phase 05B.6 + Phase 05C Report
## Final Visual Polish, Spatial Audio and Horror Immersion

**Engine:** Godot `4.7.2.stable.arch_linux.ed1daf0bf` (Compatibility renderer, Mesa Intel(R) UHD Graphics ADL-S GT0.5)
**Date:** 2026-12-25
**Scope:** Limited visual review (Phase 05B.6) and modular local spatial audio system (Phase 05C). No changes to `gameplay/`, `networking/`, `project.godot`, ENet settings, snapshot/input frequencies, or the Python benchmark harness. Zero additional network payload.

---

## 1. Final visual review (Phase 05B.6)

Inspected the latest Phase 05B.5 graphical screenshots under `docs/phase-05b5-screenshots/`:
- `01-main-menu.png` — clean typography, backdrop framing, readable actions, no clipping.
- `05-gameplay-hud.png` — laboratory atlas, wall-occluded flashlight cone, actor sprites, objective landmarks, and HUD readout align cleanly with no overlap or visibility leaks.
- `08-blackout.png` — blackout darkening and reduced readability match intent; HUD remains legible.
- `14-settings.png` — Settings modal is balanced and unclipped.

No significant visual defects required asset rebuilds. Noncritical polish items are deferred cleanly past Phase 05C.

---

## 2. Audio architecture

Implemented in [ui/lab_audio.gd](file:///home/athulvr/Documents/Signal%20Lost/ui/lab_audio.gd), attached inside [ui/main.gd](file:///home/athulvr/Documents/Signal%20Lost/ui/main.gd) **only in normal graphical mode** (never instantiated by `arena-bench`, `procedural-bench`, `hunter-bench`, or `complete-bench`).

- **Audio buses (created idempotently):** `Ambience`, `SFX`, `UI` → routed to `Master`.
- **Headless isolation:** When `DisplayServer.get_name() == "headless"`, `LabAudio` does not load `.wav` files or create audio players (`has_audio() == false`), keeping headless benchmarks and unit tests fast and clean.
- **Bounded voice pool:**
  - `1 × AudioListener2D` anchored to the local player.
  - `2 × AudioStreamPlayer` ambience loops (`lab_hum`, `blackout_drone`), crossfaded smoothly during blackout transitions.
  - `10 × AudioStreamPlayer2D` pooled spatial one-shots (`max_distance = 420.0`, `attenuation = 1.6`, `panning_strength = 1.0`).
  - `2 × AudioStreamPlayer2D` pooled machinery loops (`max_distance = 360.0`, `attenuation = 1.5`), bound to the 2 closest `StationState.WORKING` stations.
  - `2 × AudioStreamPlayer` non-positional players (`_ui_player`, `_personal_player`) for interface cues, local footsteps, flashlight click, low-battery warning, blackout transitions, and extraction.
- **Event & lifecycle safety:**
  - Subscribes to existing replicated signals: `session.changed`, `session.complete_changed`, `session.hunter_changed`, `session.session_ended`.
  - Deduplicates reliable events by `(round_id, event_key)` so duplicate network events cannot double-play audio.
  - `checkpoint` recovery silently re-anchors internal baselines without replaying historical one-shots.
  - Stops all gameplay loops on `ROUND_ENDED`, `LOBBY`, and `session_ended`.
  - Prunes disconnected actors from footstep tracking (`_prev_pos`, `_step_accum`, `_step_cooldown`).
  - Suppresses footsteps when an actor is idle or in any non-`ACTIVE` state (`CAPTURED`, `ELIMINATED`, `UNAVAILABLE`, `ESCAPED`).
  - Zero microphone input, zero audio network streaming, zero new protocol messages.

---

## 3. Sound asset inventory and provenance

Generated **26 original WAV files** (`1,004 KiB` total, 22,050 Hz, 16-bit mono PCM) via [tools/generate_audio_assets.py](file:///home/athulvr/Documents/Signal%20Lost/tools/generate_audio_assets.py) using Python stdlib only (`wave`, `struct`, `math`, `random`). Recorded in [assets/PROVENANCE.md](file:///home/athulvr/Documents/Signal%20Lost/assets/PROVENANCE.md).

- **Ambience (2):** `lab_hum.wav` (4 s loop), `blackout_drone.wav` (4 s loop).
- **Player footsteps (5):** `step_concrete_0..2.wav`, `step_metal_0..1.wav` (cadence driven by interpolated displacement, surface variation from deterministic tile index).
- **Hunter (5):** `hunter_step_0..1.wav`, `hunter_breath.wav`, `hunter_pursue.wav`, `hunter_capture.wav`.
- **Machinery & world (9):** `machinery_loop.wav` (2 s loop), `fragment_complete.wav`, `door_servo.wav`, `lamp_click.wav`, `battery_low.wav`, `blackout_drop.wav`, `blackout_restore.wav`, `exit_unlock.wav`, `extracted.wav`.
- **UI & outcomes (5):** `ui_click.wav`, `countdown_tick.wav`, `outcome_victory.wav`, `outcome_partial.wav`, `outcome_defeat.wav`.

---

## 4. Spatial audio and wall muffling

- Distance-based attenuation and stereo panning are handled natively by `AudioStreamPlayer2D` relative to the local `AudioListener2D`.
- Lightweight wall occlusion checks `HunterNavigation.visible(listener_pos, source_pos)` **once per trigger** (no per-frame acoustic raycasting for one-shots). Occluded sounds receive `-7.0 dB` attenuation and `0.88` pitch scaling.
- Nearby hunter steps (`≤ 360 px`), pursuit cue (`≤ 360 px`), and restrained breath (`≤ 260 px`, 4.0–6.5 s cooldown) create local tension without ever revealing distant global hunter locations.

---

## 5. Existing authoritative hunter noise-detection behavior

Verified in [gameplay/hunter_round.gd](file:///home/athulvr/Documents/Signal%20Lost/gameplay/hunter_round.gd) (unchanged):

- **Sprint noise:** `sprint_step()` requires an `ACTIVE` actor outside `_sanctuary`, `>= 12.0 px` accumulated displacement, cooldown `ceili(hz * 0.6)` (0.6 s at 60 Hz), strength `6`.
- **Machinery noise:** `machinery_noise()` fires on host-validated advancing station ticks, cooldown `hz` (1.0 s) per station, strength `10`.
- **Decay & scoring:** Lifetime 2 s, max 24 events, newest per source, scored by `strength + hearing - graph_steps - floori(2.0 * age / hz) > 0`.
- **Silent actions:** Walking, idle input, and microphones produce zero authoritative noise.
- Local audio volume, mute state, and sound playback never influence host hunter detection. Verified in `tests/audio_regression.gd`.

---

## 6. Audio settings

Added to `_build_settings()` in [ui/screens/session_interface.gd](file:///home/athulvr/Documents/Signal%20Lost/ui/screens/session_interface.gd), persisted locally in `user://display.cfg` under `[audio]`:

- **Master volume** (`master`, default `0.85`) → `Master` bus.
- **Effects volume** (`sfx`, default `0.85`) → `SFX` and `UI` buses.
- **Ambience volume** (`ambient`, default `0.70`) → `Ambience` bus.
- **Mute all audio** (`mute`, default `false`) → mutes `Master` bus.
- Subtle `ui_click` wired to interface buttons created through `_button()`.

---

## 7. Files created and modified

**Created:**
- `tools/generate_audio_assets.py`
- `assets/audio/ambience/*.wav` (2), `assets/audio/sfx/*.wav` (19), `assets/audio/ui/*.wav` (5)
- `ui/lab_audio.gd`
- `tests/audio_regression.gd`
- `PHASE_05C_REPORT.md`

**Modified:**
- `ui/main.gd` — attach `LabAudio` in normal mode and connect session signals / per-frame update.
- `ui/screens/session_interface.gd` — add functional audio controls and `ui_click` feedback.
- `assets/PROVENANCE.md` — document the 26 procedural WAV files.
- `PROGRESS.md` — record Phase 05C handoff.

---

## 8. Regression & launch validation

| Suite | Result |
| --- | --- |
| `tests/audio_regression.gd` | **50 checks, 0 failures** |
| `tests/interface_regression.gd` | **22 passed, 0 failed** |
| `tests/actors_landmarks_regression.gd` | **14 passed, 0 failed** |
| `tests/lighting_regression.gd` | **15 passed, 0 failed** |
| `tests/complete_regression.gd` | **1,555 passed, 0 failed** |
| `tests/hunter_regression.gd` | **46 passed, 0 failed** |
| `tests/arena_regression.gd` | **28 passed, 0 failed** |
| `tests/procedural_regression.gd` | **1,855 passed, 0 failed** |
| `python3 -m unittest discover -s tests -v` | **11/11 OK** |
| `godot --headless --path . --quit-after 5` | **Exit 0** |
| `godot --path . --quit-after 30` (OpenGL 4.6 Compatibility, Intel UHD) | **Exit 0, zero script/audio errors** |
| `grep -n McpBridge project.godot` | **Absent** |

---

## 9. Playback initialization vs subjective listening caveat

Graphical launch (`godot --path . --quit-after 30`) verified **initialization only**: buses, `.wav` imports, stream loading, and player pooling succeed with zero errors on the Compatibility renderer. **Subjective audio quality, stereo balance, muffling feel, and mix levels have NOT been listened to by the agent** and require manual human verification.

---

## 10. Known limitations

- Synthesized PCM effects are functional horror placeholders; dedicated foley/recordings could enrich realism further.
- Surface type (`is_metal_tile`) uses a deterministic tile-coordinate heuristic rather than reading the exact visual atlas tile region.
- On remote clients, `session.hunter` is null, so `hunter_pursue` mode-edge cues only fire on the host; remote clients still hear spatial hunter footsteps and breath when nearby.
- Wall muffling uses gain + pitch attenuation rather than a dynamic low-pass filter effect per voice.
- No multiplayer performance matrix or Wi-Fi benchmark was run in this phase (deferred per scope).

---

## 11. Manual gameplay and listening instructions

1. Launch normally: `godot --path . -- --development` (or host with 4–10 players for a full LAN session).
2. Open **Settings** and verify **Master volume**, **Effects volume**, **Ambience volume**, and **Mute all audio** persist across restart (`user://display.cfg`).
3. Start a round and check:
   - Countdown ticks (3–2–1) and transition into low industrial ambience (`lab_hum`).
   - Concrete vs metal footstep variation while walking/sprinting, and silence when standing still.
   - `F` flashlight click and low-battery warning near `<= 15 s`.
   - Objective repair machinery loop (`E`), fragment completion chime, and exit unlock cue.
   - Shortcut door servo cue when the shortcut opens/closes (muffled behind walls).
   - Blackout drop/restore cues and smooth drone crossfade.
   - Nearby hunter footsteps/breath attenuation and stereo panning.
   - Distinct round-end outcome cues (`VICTORY`, `PARTIAL_ESCAPE`, `DEFEAT`), and complete silence upon returning to Lobby.
4. Confirm muting audio does not alter hunter detection.

---

## 12. Handoff to Phase 05B.7

Ready for consolidated Phase 05B.7 validation (manual listening pass + multiplayer visual/audio acceptance check) before Phase 06 networking optimization.
