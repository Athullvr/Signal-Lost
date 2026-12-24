# SIGNAL LOST — Phase 05 Acceptance

**Date:** 2026-12-25 · **Engine:** Godot `4.7.2.stable.arch_linux.ed1daf0bf` · **Renderer:** Compatibility (`gl_compatibility`), Mesa Intel UHD (ADL-S GT0.5) · **CPU:** i5-13450HX · **OS:** Linux 7.2.15-4-omarchy

**Verdict:** accepted for localhost engineering validation, with open items: hidden-window throttling, human visual and audio review, and physical LAN testing. See sections 6, 8 and 10.

## 1. Feature inventory

Procedural laboratory with authoritative cooperative play, hunter AI, terminals and relays, shortcut door, blackout, flashlight and extraction; wall-occluded lighting; sprites and landmarks; session menus, HUD and settings; spatial audio; cosmetic sectors, environmental effects and transitions.

## 2. Visual corrections

| Weakness | Change |
| --- | --- |
| Tile grid | Softer expansion joints and metal borders, less concrete contrast (`generate_lab_atlas.py`) |
| Flat props | Contact shadows baked into wall props; drawn with the world material, so occlusion applies |
| Blocky tint edges | Corner-blended tint in one cached mesh |
| Faint dust and steam | Larger and brighter; particle counts unchanged; still off in Low mode |

Captures: `docs/phase-05-acceptance-screenshots/` (offscreen 1280×720, staged state, no HUD). The Phase 05D set is unchanged for comparison. Seams and tint edges are visibly softer; the grid is still faintly visible, and the game remains flatter than the references.

## 3. Audio defects

1. **Leaked playback at exit.** Cause: sounds still playing when the engine quit. Stopping and quitting in the same frame still leaked. `LabAudio.shutdown()` now stops and frees every player, and `quit_game()` (window close and Exit Game) waits 0.15 s before quitting. Outcome cues also stop on lobby return and session end, and keep playing while the outcome screen is up.
2. **Wrong outcome cue (found during the investigation).** The outcome is an enum, but audio compared strings, so every real round played the defeat cue. The test passed strings and hid it. Both are fixed; the cue now uses `round_state.outcome`.

Verification: `tools/check_audio_shutdown.gd` (close, lobby, shutdown; three rounds of each, no leaks) and `audio_regression.gd` (53 checks). A forced engine quit that bypasses `quit_game()`, or a killed process, is not covered.

## 4. Git investigation

- Antigravity IDE's Git extension log (`vscode.git/Git.log`) records `git add -A -- .` and `git commit` at times matching the commits, for example `eb211bd` 06:35:55, `26ccfd9` 06:37:42, `318bbb8` 06:41:11, `84e5caf` 06:47:59, `9be6572` 06:50:53.
- The same log records `git push origin master:master` a few seconds after commits (through at least 06:48:05).
- No repository hooks, Claude Code commit hooks, user timers or crontab entries were found. The log does not show whether a person or an IDE agent triggered the commands. The author name comes from global Git config and identifies neither.
- No history was rewritten and no automation was changed.
- **The GitHub repository is public and tracks `visual_refernce/`**, which holds third-party game screenshots (added at 05:41 and 05:44). Removing them, including from history, is the owner's decision.
- `.gitignore` excludes `benchmarks/results/`, so raw measurements exist only on this machine.

## 5. Regression results (final code)

| Suite | Result |
| --- | --- |
| environment / audio / interface / actors_landmarks / lighting | 73 / 53 / 22 / 14 / 15, 0 failures |
| complete / hunter / arena / procedural | 1555 / 46 / 28 / 1855, 0 failures |
| Python `unittest` | 11/11 |
| Headless boot; graphical boot Balanced and Low | exit 0, no errors or leaks |
| `McpBridge` | absent |
| `gameplay/`, `networking/`, `project.godot` since `4e7685d` | no changes |

Map digest, collision stability and actor visibility are covered by the environment and lighting suites.

## 6. Integrated two-peer test

`tools/acceptance_peers.gd`: two graphical processes through `main.tscn` over localhost. **Automated:** join, roster, two rounds, movement, flashlight and interaction through InputMap actions, fragment completion, outcome audio, lobby return, close. **Staged:** host placed on a terminal pad; outcomes forced to time expiry. **Not exercised:** manual play; the hunter was not in view in any sampled frame, so hunter visibility rests on unit tests; teammate visibility was not asserted; close was an injected notification, not a compositor click.

| Run | Result |
| --- | --- |
| Windows tiled by Hyprland (about 930×509 to 930×1042) | host 26/26, guest 18/18, no leaks |
| Guest native fullscreen 1920×1080, host windowed, default vsync | **failed:** both at 1 FPS; repair stalled (host 144/360 ticks) |
| Same, `--disable-vsync` | host 26/26, guest 18/18, 60 FPS, repair complete |

**Finding: hidden-window throttling.** With default vsync, a window that is not being shown runs at about 1 FPS here. A host in that state advances the simulation slowly for everyone. Workaround: keep the host window visible, or launch with `--disable-vsync` (frames stay capped at 60). The default was not changed. Decide this before LAN testing.

## 7. Multiplayer benchmarks

Harness unchanged for the first four runs. `complete`, seed 2026, warm-up 5 s, window 30 s, 60/30/20 Hz, localhost, one repeat.

| Run | Client ENet B/s | Client app down / up | Host ENet B/s (down / up) | Snapshot Hz | RTT p50 / p95 ms | Host tick p95 / p99 / max ms |
| --- | --- | --- | --- | --- | --- | --- |
| 4 headless | 3307–3308 | 1976 / 602 | 9922 (3090 / 6832) | 19.8 | 19–23 / 19–23 | 0.304 / 0.588 / 1.656 |
| 7 headless | 4288–4289 | 2953 / 602 | 25731 (6186 / 19545) | 19.6 | 16–23 / 16–25 | 0.346 / 0.814 / 2.308 |
| 10 headless | 5285–5295 | 3938–3944 / 602 | 47577 (9302 / 38276) | 19.5 | 18–23 / 19–24 | 0.443 / 1.062 / 3.321 |
| 7 rendered host | 4276–4290 | 2955 / 602 | 25673 (6120 / 19552) | 19.7 | 22–23 / 22–25 | 0.395 / 0.842 / 3.177 |
| 7 rendered, full presentation | 4158–4291 | 2846–2955 / 602–603 | 25456 (6022 / 19434) | 19.0–19.7 | 15–23 / 18–26 | 0.354 / 0.823 / 3.327 |

All runs: 7/7 checks, outcome `PARTIAL_ESCAPE`, map revision 2 on all peers, position error 0.0 px (20 matching ticks; 16 in full presentation), inputs about 30 Hz per client, 0 recovery requests, no unexpected disconnects, clean exits. The only stderr lines in the rendered runs are the Mesa/NVIDIA DRI3 driver messages also seen in Phase 04C. In the full-presentation run one client got 18.98 Hz snapshots against 19.73 for the others; one run, cause unknown.

Rendered host frame time at the 60 FPS cap (1800 frames, p50 / p95 / p99 / max ms): standard 16.668 / 17.125 / 17.619 / 20.173; full presentation 16.676 / 17.007 / 17.302 / 19.926.

Raw results (local, not in Git), under `benchmarks/results/2026-12-24/`:
- `84e5caf032b9d2e61d5fb369e52b4769e78c6e8f/`: `complete-4-81c39caf…`, `complete-7-a0837029…`, `complete-10-0378c062…`
- `9be65729f6efa5e009f3cfd862d29ca84f44fb57/`: `complete-7-e54976ec…` (rendered), `complete-7-82e398ce…` (full presentation)

The revision changes between rows because the IDE committed screenshots during the run; game code was the same. The headless runs were marked dirty (capture tool path and screenshots only). The full-presentation run was dirty with the opt-in mode itself.

### Against Phase 04C

**Network workload (same parameters):** client ENet 3.31 / 4.29 / 5.29 KB/s now, against 3.31 / 4.29 / 5.28–5.29. Host ENet 9.9 / 25.7 / 47.6 KB/s, essentially equal. Host tick p95 0.30 / 0.35 / 0.44 ms against 0.30 / 0.31–0.34 / 0.36–0.39; single runs, not attributed.

**Rendering workload (not the same):** Phase 04C drew less. Rendered host frame p95 / max was 17.080 / 20.657 ms then and 17.125 / 20.173 ms now. No feature-level conclusion follows.

## 8. Production presentation coverage

| Component | Standard `--render-host` | `--full-presentation` (new, opt-in) |
| --- | --- | --- |
| Laboratory, lighting, actors, landmarks, 05D effects | yes | yes |
| Production HUD and interface | no | yes: visible 3863 of 3906 frames |
| Spatial audio | no | yes: PulseAudio, unmuted, voices playing in 3809 frames, up to 4, bus peak −10.5 dB |

Command: the rendered-host command plus `--full-presentation`. Only the host has presentation; clients stay headless. Peak level shows signal reached the bus, not that it sounded right.

## 9. Resolution and graphics

| Case | Type | Result |
| --- | --- | --- |
| 1920×1080 fullscreen on a 1920×1080 144 Hz panel | native window | ran (guest); logical viewport 880×675, letterboxed; frame time not measured |
| 1280×720 | **offscreen only** | captures and uncapped timing; a native window request was tiled by Hyprland |
| Default window | native | benchmarks, 880×675 viewport, Balanced, `max_fps` 60 |
| Low graphics | native boot and offscreen capture | no errors |

Uncapped offscreen timing (vsync off, `max_fps=0`, static scene, not comparable with capped figures): median cost of the sector art and effects about 0.2 ms. One run reported CPU times of about 0.6–0.8 ms in three passes; two repeats returned about 0.19 ms. Cause not established.

## 10. Targets

| Target | Status | Evidence and limit |
| --- | --- | --- |
| Ten total players | **Passed (localhost, headless)** | one 10-peer run; ten graphical peers and LAN unverified |
| Client ENet below 10 KB/s | **Passed (localhost)** | highest 5.29 KB/s; ENet counters, not wire bytes |
| About 60 FPS on target hardware | **Passed with a condition** | visible window: p50 16.67 ms, p95 about 17.0–17.1 ms. Fails when the window is hidden with default vsync |
| p95 RTT below 20 ms on healthy physical LAN | **Unverified** | no second device; localhost p95 16–26 ms is not LAN evidence |

## 11. Outstanding

- Human review of effects in motion, and a listening pass (mix, stereo, muffling, outcome cues).
- Physical LAN round on separate devices, with seven players.
- Decision on hidden-window vsync behaviour.
- Manual multiplayer play, including hunter and teammate visibility.
- Repeated benchmark trials; native 1280×720 and fullscreen frame timing.
- Reference images in the public repository.

## 12. Phase 06 starting baseline

The first four rows of section 7 (one trial each) on this code. Before judging an optimization, take at least three trials per condition from a clean tree and a stable commit, with IDE auto-commit paused.
