# SIGNAL LOST progress

**Current phase:** Phase 06A network diagnostic. Localhost multiplayer is functional. Hidden rendered-host stability, independent manual graphical play and physical Wi-Fi remain open.

## Earlier phases

- Phase 02 localhost smoke artifacts passed at 2, 4, 7 and 10 total processes on Godot `4.7.2.stable.arch_linux.ed1daf0bf`.
- Phase 03 has a direct-IP lobby, authoritative movement and collision, reliable roster and lifecycle, full snapshots with input acknowledgments, and remote interpolation. The offline suite recorded nine passing Python tests and 28 passing Godot assertions.
- Independently audited 12 external production trial manifests and the raw per-peer logs and samples. Three trials each passed at 1, 4, 7 and 10 total localhost processes. Verified 66 successful process exits and 20 matching authoritative checkpoints per trial with 0 px position difference. The nine multiplayer trials passed planned client departure and host shutdown checks.
- The [baseline report](reports/phase-03/PHASE_03_BASELINE.md) records the aggregated results, reproduction commands and raw evidence index. All measured runs used clean revision `f695f43dccd33304ac7d45f4106280970e417862`. The separate three-second sanity run is excluded. Keep the baseline implementation and report for controlled optimization comparisons.

## Phase 04A starting tree

- HEAD and origin/master pointed to `f695f43dccd33304ac7d45f4106280970e417862`.
- Existing user changes were modifications to `BENCHMARK_SPEC.md` and `PROGRESS.md`, and the untracked `benchmarks/PHASE_03_BASELINE.md`. The baseline report and prior evidence were retained.

## Phase 04A implementation

- Added `gameplay/maze.gd` and `gameplay/round_state.gd` for generator v2, graph validation, grid collision, lifecycle and outcomes. The generator uses a deterministic corridor backbone, extra cross-links, room cuts and graph-based placement.
- Updated `networking/session.gd` and `networking/protocol.gd` for the protocol v2 map barrier, round-scoped input and snapshots, phase deadlines and lobby reset. The Phase 03 workload retains its protocol v1 arena and frozen revision.
- Added `ui/laboratory_view.gd` and updated `ui/arena_view.gd`, `ui/main.gd` and `project.godot` for the local theme catalog, camera, input actions and HUD.
- Added `tests/procedural_regression.gd` and extended `tests/arena_workload.gd` and `tools/arena_bench.py` with an opt-in procedural scenario. Updated `ARCHITECTURE.md`, `GAME_DESIGN.md`, `IMPLEMENTATION_PLAN.md`, `BENCHMARK_SPEC.md`, `tests/README.md` and this handoff.

## Phase 04A evidence

Godot `4.7.2.stable.arch_linux.ed1daf0bf` passed the main-scene headless boot, headless smoke, 28 existing arena assertions and 1,855 procedural assertions. All nine Python regressions passed. The procedural suite exercised 300 seed/config pairs, repeated generation and canonical digests, checked cell collision and required routes, drove the round protocol through serialized messages in one process, and exercised camera and HUD state in the normal scene. The seven-player acknowledgement test covers the host's barrier logic. It supplies no ENet transport measurement. [Final procedural log](../benchmarks/results/phase-04a-offline/procedural-final.log) · [Offline artifacts](../benchmarks/results/phase-04a-offline)

| Players | Floor tiles | Grid cycles | Longest spawn-to-candidate route | Mean / max generation |
| --- | ---: | ---: | ---: | ---: |
| 4 | 200–250 | 39–139 | 66 tiles | 3.87 / 6.01 ms |
| 7 | 296–353 | 58–174 | 84 tiles | 7.60 / 12.01 ms |
| 10 | 402–478 | 63–214 | 94 tiles | 12.55 / 15.36 ms |

Generation times cover the first generate-and-validate call per seed. Grid cycles count independent cycles in the four-neighbor tile graph, including room interiors. All tested layouts passed on the first attempt. The longest-route entry is the maximum shortest-path length from a spawn to any required candidate tested in that band. These are geometry and generation measurements. Objective completion and human pacing still require a playtest.

The earlier sandbox attempts for procedural seven-player and arena four-player runs were blocked at socket creation. The successful external runs below supply the runtime evidence. Godot MCP statically verified the main scene and Session child.

- [Blocked procedural run](../benchmarks/results/2026-12-24/2d1c621d6fd6341bac0eab04245d4e88d885fd78/procedural-7-5f188b9f588c4c3aa549e7a35806e5cf/result.json)
- [Blocked arena rerun](../benchmarks/results/2026-12-24/2d1c621d6fd6341bac0eab04245d4e88d885fd78/arena-4-855e4238ee1645feae1c546f046d5197/result.json)

## Localhost runtime acceptance closed

The audit passed all applicable functional checks in six external runs on clean revision `c785d91fc622791d07088718ca82b11440ddbea1`. These include the headless procedural 1/4/7/10 matrix, the seven-player X11 host run with six headless clients, and the original four-player arena regression. All 33 processes exited successfully. All procedural peers agreed on both round digests and completed initialization, spawning, countdown, workload, expiry and restart. The raw matched-tick comparisons found 0 px divergence, and each multiplayer run passed planned client departure and host shutdown. [Audit and raw manifests](reports/phase-04/PHASE_04A_LOCALHOST.md)

The rendered host observed a 16.894 ms frame interval P95 against the provisional 16.67 ms target. The headless seven-player run recorded one client's 40/60 accepted snapshots, and the rendered host accepted 133 inputs against 539 client application sends. The trials still passed the functional gate. Sustained performance and the causes of the observed rate shortfalls remain unassessed.

## Phase 04B hunter handoff

- Implemented host-only patrol, investigation, pursuit, search, capture and recovery. The hunter uses a cached BFS field, grid sight and host-generated sprint noise. The host validates held E rescue, a 45-second captive window, three-second holds and two seconds of immunity after rescue.
- The normal menu uses protocol v3 with a 12-byte snapshot trailer and reliable capture/rescue state. The arena and procedural workloads keep their v1 and v2 contracts. The opt-in hunter workload exercises real sight, pursuit, host capture and remote rescue with an interrupted hold.
- Godot `4.7.2.stable.arch_linux.ed1daf0bf` passed 46 hunter assertions, 1,855 procedural assertions and 28 arena assertions. Nine Python regressions passed. Short headless localhost trials passed at 4, 7 and 10 total players with 20 matching hunter and player checkpoints per trial, zero reported player position error, and planned disconnects. Both legacy four-player runs passed. The rendered seven-player retry passed its functional checks, with one all-peer checkpoint, a 16.990 ms frame P95, and one client receiving only two measured snapshots. The earlier rendered run disconnected before expiry. The measured windows used three seconds and primarily covered hold/recovery, so sustained pursuit and update delivery remain uncharacterized. [Phase 04B evidence](reports/phase-04/PHASE_04B_RUNTIME.md)

## Rendered-host diagnostic

Matched seven-player hunter trials passed with five seconds of warm-up and a nominal 30-second window. The rendered trial had three roughly one-second frame intervals and a 32.6-second wall-clock measurement. The historical severe snapshot deficit occurred before game validation and reduced the shared trace to one tick. Temporary instrumentation reproduced input suppression on two low-throttle ENet sender links with zero game-level input rejections. The first rendered host exit and the exact historical downlink suppression cause remain unresolved. The benchmark now treats unplanned host loss as a failed client exit and reports all exit codes observed during a failed polling pass. [Diagnostic and raw evidence](reports/phase-04/RENDERED_HOST_DIAGNOSTIC.md)

## Next action

Run independent manual graphical gameplay, including a lost-target chase, concurrent captives and rescue during a disconnect. Complete and archive a human seven-player physical Wi-Fi session before claiming Wi-Fi acceptance. [Validation procedure](../tests/README.md#phase-04b-hunter)

## Phase 04C complete cooperative loop

- Implemented `gameplay/signal_round.gd` with shared objectives (3/4/5 stations by roster band), cooperative relay (18 s solo / 6 s co-op, fallback preserved), single-action `E` resolution (rescue → unlocked exit → station pad), machinery noise hook, constrained single-shortcut door mutation (occupancy, captive/pad/exit, rescue/interaction LOS, full floor connectivity, BFS invalidation, revision+digest), flashlight battery (120 s charge, 0.5 s cooldown, forced-off rearm), scheduled blackouts (10 s each, roster-band starts), exit unlocking, 1 s extraction holds, and team outcomes (`VICTORY`, `PARTIAL_ESCAPE`, `DEFEAT`, `TIME_EXPIRED`).
- Integrated protocol v4 (`complete_mode`, implies `hunter_mode`) in `networking/protocol.gd`, `networking/session.gd`, and `networking/telemetry.gd` with **0 additional steady-state bytes** per input or snapshot, descriptor digest agreement, widened shared `hunter_watermark`, reliable binary `complete_delta` events, atomic `complete_state` checkpoints (10-player initial checkpoint = 2,280 B < 4,096 B), `door_ack` tracking (2 s resend / 5 s timeout), and `complete_recover` (including terminal recovery).
- Updated `ui/laboratory_view.gd`, `ui/arena_view.gd`, `ui/main.gd`, and `project.godot` (added `flashlight` on `F`) with readable placeholder station/relay/door/exit markers, directional flashlight cone, blackout faint radius (≥1.5 cells), contextual prompts, HUD gauges, and results summary.
- Extended `tests/arena_workload.gd` and `tools/arena_bench.py` with opt-in `--world complete`, preserving all legacy `arena`, `procedural`, and `hunter` workloads and the benchmark exit-status correction.
- **Offline verification passed** on Godot `4.7.2.stable.arch_linux.ed1daf0bf`: `complete_regression.gd` (1,554 passed, 0 failed), `hunter_regression.gd` (46 passed, 0 failed), `arena_regression.gd` (28 passed, 0 failed), `procedural_regression.gd` (1,855 passed, 0 failed), plus Python unit tests and headless main-scene boot.
- **Pending external validation:** Localhost multiplayer acceptance for `--world complete` (4/7/10 headless and 7-player rendered host) and physical Wi-Fi seven-player playtest remain pending external UDP execution. Do not start Phase 05 until authorized. [Phase 04C commands](../tests/README.md#phase-04c-complete-cooperative-loop)

## Phase 04C.1 diagnosis and fix

- Inspected failed runs on revision `a158e2c6c9e4e79e927bc3a379b348905a307730`: `complete-4-bbb743c1f24549dd8a6688488a7dfce0` and `complete-7-29761495e2984a5e85d7f118ddcf0f5e`.
- **Established root cause (benchmark harness defect, not networking):** Every gameplay transition completed and agreed across peers in both runs (stations, co-op relay, shortcut open rev 1 and close rev 2, blackouts, lamps, exit holds, captures at ticks 656/312, and `WORLD expired round=1`). However, `tests/arena_workload.gd` gated checkpoint collection and `_write_sample(tick)` on `not session.hunter_mode or _rescue_tick > 0`. Because `complete-bench` sets `session.hunter_mode = true` and does not stage/execute a rescue, `_rescue_tick` stayed `0`, so no peer ever wrote `peer-*.json` and both runs timed out at `ARENA failure: workload deadline expired`.
- **Secondary cosmetic warning fixed:** `ui/laboratory_view.gd` passed width `2.0` to `draw_rect(..., filled=true, 2.0)` on active stations, triggering Godot's filled-width warning in `complete-7/peer-0.stderr`.
- **Fixes applied:** Added `wait_rescue := session.hunter_mode and not session.complete_mode` in `tests/arena_workload.gd` (plus `"escape"` event logging), fixed `draw_rect` width in `ui/laboratory_view.gd`, and added a deterministic regression test in `tests/complete_regression.gd`. Legacy `arena`, `procedural`, and `hunter` workloads and passing 4p runs (`2794.1`, `3000.2`, `3297.9` B/s) were preserved.
- **Runtime acceptance status:** Offline verification passed (results recorded below); external UDP rerun of `--world complete` at 4/7/10 and 7p rendered host remains pending.

## Phase 04C.2 terminal outcome & lifecycle correction

- Inspected `complete-4-8f13c280434e4393b2ed751cc1fbe19c` (dirty worktree with Phase 04C.1 fix). **The Phase 04C.1 checkpoint fix worked:** `roster`, `movement_and_convergence` (20 matching ticks, `0.0 px` max error, `latest_tick: 2160`), `instrumentation` (`duration_seconds: 29.998607`), and `map_agreement` all **passed**. `complete_measurement` recorded `door_attempts=2`, `door_rejections=0`, `door_validation_us=[626, 614]`, `door_ack_delays_ms=[17, 17, 17]`, `recovery_requests=0`, `map_revision=2`, `fragments=3`, `exit_unlocked=true`, and 3 escapes + 1 capture (`tick=646`).
- **Root cause of `timed out waiting for round expiry`:** In `tools/arena_bench.py`, `round_lifecycle` used `36 if args.world == "hunter" else 12`, so `complete` only waited **12 s** after measurement ended at tick 2160 (36 s), whereas the captured player's 45 s rescue window (captured at 10.77 s) wouldn't expire until ~55.8 s (~19.8 s after measurement ended). In addition, `complete-bench` logged the misleading marker `WORLD expired round=1` for all terminal outcomes rather than recognizing `VICTORY`, `PARTIAL_ESCAPE`, `DEFEAT`, and `TIME_EXPIRED`.
- **Fixes applied:**
  - `tests/arena_workload.gd`: logs `WORLD ended round=<id> outcome=<NAME>` for `complete_mode` (keeping `WORLD expired round=<id>` untouched for legacy `procedural` and `hunter`). Added safe early-end handling (`early_end: true`, finalizes active telemetry without fabricating missing data).
  - `tools/arena_bench.py`: sets `end_timeout = 36 if args.world in ("hunter", "complete") else 12`, validates `outcome_agreement` across all peers for `complete`, records `round_outcome`, and rejects `early_round_end` rather than silently passing a shortened performance sample.
  - `tests/test_arena_bench.py`: added `test_outcome_agreement_for_complete_world`.
- **Runtime acceptance status:** **Phase 04C localhost acceptance CLOSED (PASSED)** — see [PHASE_04C_ACCEPTANCE.md](reports/phase-04/PHASE_04C_ACCEPTANCE.md). Audited 5 headless runs (`4p×1`, `7p×2`, `10p×2`) plus 1 X11 rendered-host `7p` run (45/45 clean exits, 7/7 checks each, `20` matching checkpoints, `0.0 px` max error, `PARTIAL_ESCAPE`, `map_revision: 2`, `recovery_requests: 0`). Peak client ENet: `3,307.5` (4p), `4,291.2` (7p headless), `4,290.6` (7p X11), `5,286.1 B/s` (10p). Remaining: physical Wi-Fi seven-player validation, independent manual graphical multiplayer playtest, and X11 frame P95 `17.080 ms` vs provisional `16.67 ms` target. Do not start Phase 05 until authorized.

## Phase 05A visual design handoff

- [Visual design](reports/phase-05/PHASE_05A_VISUAL_DESIGN.md) specifies the laboratory art direction, Compatibility rendering and LOS, player and hunter presentation, menu and HUD, local audio, asset provenance and performance gates. Production scripts and scenes were left as found.
- Captured [the menu](screenshots/visual-baseline/01-menu.png), [two-peer localhost development lobby](screenshots/visual-baseline/09-multiplayer-lobby.png), and an accelerated solo scenario with [terminal interaction](screenshots/visual-baseline/05-terminal-working.png), [blackout](screenshots/visual-baseline/06-blackout-lamp-off.png), and [timeout](screenshots/visual-baseline/08-time-expired.png) on Godot 4.7.2 Compatibility and Intel UHD Graphics. The 930×713 captures are a presentation baseline. Independent graphical multiplayer and physical Wi-Fi validation remain pending.
- When Phase 05B is authorized, start with the representative 48 px laboratory tile, wall treatment and occluded beam, and compare screenshots before expanding across the generated map. The 1080p performance target still requires measurement.

## Phase 05B.1 visual reference handoff

- Reviewed the four unique user reference images in `visual_refernce/` and all nine Phase 05A baseline viewport captures. The [implementation plan](reports/phase-05/PHASE_05B_IMPLEMENTATION_PLAN.md) assigns ownership, dependencies and measurable gates to 05B.2–05B.7.
- Start with 05B.2 when authorized. Prove the wall, floor and prop treatment on a pinned laboratory seed before lighting integration. This review changed only documentation.

## Phase 05B.2 environment rendering handoff

- Generated original 1024×1024 RGBA atlas (`assets/lab/environment/lab_atlas.png`, 59,308 B compressed, 44 regions, 4 px extruded gutters) via `tools/generate_lab_atlas.py`, with manifest and `assets/PROVENANCE.md`.
- Upgraded `ui/laboratory_view.gd` to batched `TileMapLayer` floors/walls (16 cardinal adjacency masks, 7 px beveled faces, `#737B78` edge lip, closed/open shortcut shutter with incremental 5-cell revision refresh), baked floor AO edges, sparse deterministic decals, conduit pipes, room prop clusters (`deg >= 3` only), and `#080B0D` void surround. Kept headless paths lightweight and preserved `Maze.digest()`.
- Added camera bounds/zoom framing in `ui/arena_view.gd` and `refresh_markers()` on `complete_changed`.
- Visually verified 5 screenshots (`930×713`, compositor-clamped) on Godot `4.7.2.stable.arch_linux.ed1daf0bf` Intel UHD Compatibility with zero rendering warnings. All Godot/Python regressions passed with zero failures. See [PHASE_05B2_REPORT.md](reports/phase-05/PHASE_05B2_REPORT.md).
- **Next action:** On authorization, start **Phase 05B.3 — Flashlight, Wall Occlusion, Visibility, Shadows and Shaders**.

## Phase 05B.4 actors & objective assets handoff

- Created original sprite sheets (`assets/lab/actors/survivor_sheet.png`, `hunter_sheet.png`, `assets/lab/landmarks/landmarks_sheet.png`) via `tools/generate_actor_landmark_assets.py` and documented them in `assets/PROVENANCE.md`.
- Implemented `ui/lab_actors.gd` (pooled `Sprite2D` technicians & hunter, velocity-driven stride animation, snap/checkpoint/reset helpers, restrained team tints) and `ui/lab_landmarks.gd` (terminal, relay A/B, and locked/unlocked exit bulkhead bound to `marker_material`). Integrated into `ui/arena_view.gd` and `ui/laboratory_view.gd` while keeping headless rendering isolated and all Phase 05B.3 visibility checks intact.
- Visually verified all 8 screenshots (`930×713`, Intel UHD Compatibility), including visible hunter through the open shortcut doorway and completely hidden hunter when closed.
- All regressions passed: `actors_landmarks_regression.gd` (14), `lighting_regression.gd` (15), `complete_regression.gd` (1,555), `hunter_regression.gd` (46), `arena_regression.gd` (28), `procedural_regression.gd` (1,855), and Python unit tests (11). See [PHASE_05B4_REPORT.md](reports/phase-05/PHASE_05B4_REPORT.md).
- **Next action:** On authorization, start **Phase 05B.5 — Professional Main Menu, Lobby, HUD and Round Outcome Screens**.

## Phase 05B.3 lighting handoff

- Implemented a Compatibility CanvasItem beam and local visibility against committed maze tiles. Shortcuts update the cached occupancy texture and visibility in the same presentation update. Balanced and Low preserve local geometry and conceal hunter poses through walls.
- Intel UHD graphical fixture captured the active view, blackout, corner and closed/open/reclosed shutter. The far-side floor brightened only while open, and the hunter visibility probe switched false/true/false. Standalone Balanced frame P95 was 17.073 ms at 930×713. This was not a multiplayer timing run.
- Passed 15 lighting assertions, 3,484 existing Godot assertions, 11 Python tests, headless boot and smoke. The exact seven-player benchmark command and the sprite integration contract are in [PHASE_05B3_REPORT.md](reports/phase-05/PHASE_05B3_REPORT.md). Continue with 05B.4 when authorized; rendered multiplayer and 1080p timing remain pending.

## Phase 05B.5 interface handoff

- Replaced the prototype menu stack with a themed title, separate host and join forms, LAN lobby, peripheral HUD, settings and authoritative outcome screens. The title uses an original still from the production laboratory renderer. Balanced/Low lighting, windowed/fullscreen and remote interpolation controls use the existing view.
- Verified real two-process localhost admission, countdown, active round, forced expiry, lobby return and second round. A restart uncovered stale sprite animation state for retained peer IDs. Reinitializing that local state fixed the restart without changing gameplay or networking.
- Passed 22 interface checks, 15 lighting, 14 actor/landmark, 1,555 complete, 1,855 procedural, 46 hunter, 28 arena and 11 Python checks. Captured the compositor-clamped window and exact 720p/1080p offscreen layouts. [Interface report](reports/phase-05/PHASE_05B5_REPORT.md)
- Phase 05B.6 visual comparison and integration review is next when authorized. Native 1080p, the full performance matrix and physical LAN play remain pending.

## Phase 05B.6 + Phase 05C audio & horror immersion handoff

- Completed limited visual review of Phase 05B.5 screenshots (`01-main-menu.png`, `05-gameplay-hud.png`, `08-blackout.png`, `14-settings.png`): no clipping, overlap, visibility leaks, or distracting artifacts required asset rebuilds.
- Generated 26 original 22,050 Hz 16-bit mono PCM WAV files (1,004 KiB total) under `assets/audio/` via `tools/generate_audio_assets.py` (Python stdlib only) and documented provenance in `assets/PROVENANCE.md`.
- Implemented `ui/lab_audio.gd` (Ambience/SFX/UI buses, headless isolation, bounded voice pools, distance attenuation, stereo panning, one-shot wall muffling via `HunterNavigation.visible()`, `(round_id, key)` deduplication, silent checkpoint re-anchoring, actor pruning, and clean round/lobby stop). Wired into `ui/main.gd` (normal mode only, excluded from benchmark paths).
- Added functional **Master volume**, **Effects volume**, **Ambience volume**, and **Mute all audio** controls to `ui/screens/session_interface.gd` (persisted under `[audio]` in `user://display.cfg`), plus subtle `ui_click` button cues.
- Preserved `gameplay/`, `networking/`, `project.godot`, ENet configuration, send frequencies, and the Python benchmark harness. Verified `McpBridge` absent from `project.godot`.
- Passed all regressions: `audio_regression.gd` (50), `interface_regression.gd` (22), `actors_landmarks_regression.gd` (14), `lighting_regression.gd` (15), `complete_regression.gd` (1,555), `hunter_regression.gd` (46), `arena_regression.gd` (28), `procedural_regression.gd` (1,855), Python unit tests (11), headless boot, and graphical Compatibility launch (`godot --path . --quit-after 30`, exit 0, zero script/audio errors). Note: initialization passed; subjective audio listening requires manual verification. See [PHASE_05C_REPORT.md](reports/phase-05/PHASE_05C_REPORT.md).
- **Next action:** Consolidated Phase 05B.7 validation (manual listening pass + multiplayer visual/audio acceptance check) before Phase 06 networking optimization.

## Phase 05D handoff (2026-12-25)

- Added cosmetic sector identities (`ui/lab_sectors.gd`), local effects and transitions (`ui/lab_effects.gd`), an original prop atlas and `tests/environment_regression.gd`. No gameplay, protocol or configuration changes. Details and evidence: [PHASE_05D_REPORT.md](reports/phase-05/PHASE_05D_REPORT.md).
- Evidence: all Godot suites and 11 Python tests pass; Compatibility launch in Balanced and Low; localhost host + guest round with no script errors; median frame cost about 0.16–0.23 ms in one static uncapped scene.
- Open: manual in-motion visual review and listening pass; multiplayer performance matrix; graphical bench render load changed by the new effects.
- Next action: consolidated Phase 05 validation (two-machine play with visual and audio acceptance). Phase 06 not started.

## Phase 05 final acceptance (2026-12-25)

- Fixed leaked audio playback at exit and the wrong outcome cue; softened floor seams and tint edges, added prop contact shadows, raised dust and steam visibility; added opt-in `--full-presentation` benchmarking. No gameplay, protocol or configuration changes.
- Evidence, targets and limits: [PHASE_05_ACCEPTANCE.md](reports/phase-05/PHASE_05_ACCEPTANCE.md).
- Blockers for LAN acceptance: a hidden host window throttles to about 1 FPS with default vsync (workaround `--disable-vsync`).
- Open decisions: vsync behaviour; third-party reference images in the public repository; Antigravity IDE auto commit and push.
- Next action: two-device LAN round with manual visual and audio review. Phase 06 not started.

## Phase 05E.1 environment architecture handoff

- Added a typed generator registry, Facility compatibility, two deterministic preview profiles and separate local presentation/audio data. Normal play remains Facility-only; preview selection is gated and reuses the v4 world payload and digest checks. [Architecture and file ownership](reports/phase-05/PHASE_05E_ARCHITECTURE.md)
- Existing regressions and 1,454 preview layout, acknowledgment and recovery checks passed. Facility world-init messages at seed 2026 matched checkpoint `4b7d0de` byte-for-byte at 4/7/10 players. Four-player rendered localhost smoke passed all checks with the full presentation enabled.
- The `phase-05e-environments` branch isolates these changes. External repository automation pushed `265f33d` despite a branch-level guard. Further pushes to origin from this clone are blocked locally. Stable `master` remains `4b7d0de`; the remote branch was left in place. When authorized, start 05E.2 with the Bunker atlas and distinct chamber presentation while keeping its production selector gated. Preview art/audio, the expanded matrix and physical LAN validation remain pending.

## Phase 05E.2 Forgotten Bunker handoff (2026-12-25)

- Added original Bunker art and audio, five sector identities, military objective presentation and warm lighting on the 05E.1 profile. No `gameplay/` or `networking/` changes. Bunker remains gated (`released=false`). Details: [PHASE_05E2_REPORT.md](reports/phase-05/PHASE_05E2_REPORT.md).
- Evidence: all Godot suites, the new bunker suite (687) and 11 Python tests pass; one 4-player localhost Bunker smoke passed all checks (outcome `TIME_EXPIRED`, extraction not reached).
- Open: human in-motion visual review and listening pass; two-device LAN round; release decision. Work is uncommitted and not pushed.
- Next action: manual two-peer Bunker round with `-- --development --preview-bunker`. Woods and Phase 06 not started.

## Phase 05E.3 Hollow Woods handoff (2026-12-25)

- Added original forest art and audio, canopy layer, five region identities, field objective presentation, mist and leaves. No `gameplay/` or `networking/` changes. Forest remains gated. Details: [PHASE_05E3_REPORT.md](reports/phase-05/PHASE_05E3_REPORT.md).
- Evidence: all Godot suites including the new forest suite (844) and 11 Python tests pass; one 4-player localhost forest smoke passed all checks and reached `PARTIAL_ESCAPE`.
- **Git blocker:** external automation committed and pushed `2366619` to `origin/phase-05e-environments`; the two local push guards are gone from `.git/config`. `master` is still `4b7d0de`. Owner decision needed.
- Open: manual visual review and listening pass for Bunker and Woods; two-device LAN round; release decisions.
- Next action: settle the Git automation, then manual two-peer preview rounds. Phase 05E.4 and Phase 06 not started.

## Phase 05E.4 map selection handoff (2026-12-25)

- Lobby environment cards, host-only selection mirrored to guests, persistence and locking, cleanup on map switches. Bunker and Woods stay gated; `--development` unlocks them. Details: [PHASE_05E4_REPORT.md](reports/phase-05/PHASE_05E4_REPORT.md).
- Evidence: all Godot suites including `selection_regression.gd` (34), 11 Python tests, a successive three-map localhost session and a 4-player Bunker smoke pass.
- Git: push guards restored with owner approval. Automation still commits locally.
- Next action: Phase 05E.5 manual and LAN acceptance, then release flags and the performance matrix. Phase 06 not started.

## Phase 05E.5 final acceptance handoff (2026-12-25)

- All suites pass; staged four-peer rounds pass in all three environments and on switching back to Facility. Details and tables: [PHASE_05E_ACCEPTANCE.md](reports/phase-05/PHASE_05E_ACCEPTANCE.md).
- Benchmarks (localhost): Facility and Woods pass at 4/7/10, Bunker at 4/7; all three pass 7-player full presentation (Facility on rerun). Bunker 10 failed twice: the staged round ends before the measurement window.
- Blockers to release: manual visual and listening acceptance, physical LAN round. Bunker and Woods stay gated.
- Open: hidden-host VSync throttling (high priority); Git push guards were removed externally and pushes occurred; third-party reference images are tracked.
- Next action: owner settles Git automation and performs manual rounds, then applies the release flags or starts Phase 06. Phase 06 not started.

## Phase 06A network diagnostic handoff (2026-12-25)

- Confirmed the pinned Godot ENet server wrapper advertises 5 B/s when the project requests three explicit server channels. A standalone loopback control delivered 72/181, 181/181 and 74/181 unreliable submissions with the server channel argument set to 3, 0 and 3 respectively. All negotiated five underlying channels. No production ENet settings were changed.
- Verified the hidden-host failure with seven peers on Hyprland/XWayland both on an inactive workspace and under a same-workspace fullscreen cover. VSync enabled produced roughly one process iteration and eight physics callbacks per second while the wall clock continued. The matched VSync-off probes sustained about 60 host ticks/s. A separate full-presentation trace took 45.698 wall seconds for a nominal 30-second window and still converged at 19 shared ticks with zero position error.
- The first Facility full-presentation failure went through the application leave path. Its caller remains unresolved. The earlier severe downlink gap and the isolated Bunker RTT outlier remain unexplained. Physical Wi-Fi and wire capture remain outstanding.
- Added the opt-in complete v2 benchmark workload, which defers exit holds until sampling and convergence are complete. Bunker 10 passed a full 30.014-second instrumented trial with 20 matched ticks and zero divergence. Preserve the Phase 05E shortened results under v1.
- Three trace-free Facility 7 v2 baseline runs passed at about 30 wall seconds with 20 matching ticks and zero position error each, peak guest ENet 4,242–4,249 B/s and worst guest RTT P95 23–25 ms. The 10-player Bunker and four-player arena trace-free checks passed. All 4,972 relevant Godot assertions and 11 Python tests passed. Rendered baseline stability and physical Wi-Fi remain open.
- External tooling advanced and pushed the feature branch and removed the clone's push safeguards during the investigation. The investigation made no commit or push. The controlled runs use a separate copy of the starting revision and exclude concurrent optional snapshot changes.
- Next action: validate an engine-compatible channel initialization correction without disabling congestion behavior, then test host-specific pacing and repeat the seven-peer comparisons before physical Wi-Fi acceptance. [Network diagnostic and reproduction evidence](reports/phase-06/PHASE_06A_NETWORK_DIAGNOSTIC.md)

## Phase 06 bandwidth experiments (2026-12-25)

- Added off-by-default ENet compression and compact snapshot switches. At 7 players on localhost, both together gave 1,979 B/s ENet per client against 4,291 baseline (about 3,556 B/s estimated IP). Not adopted; timing metrics were contaminated by a concurrent session. [Experiments](reports/phase-06/PHASE_06_BANDWIDTH_EXPERIMENTS.md)
- Next action: fix the server channel argument from Phase 06A, then repeat on a quiet machine with recovery and latency checks before enabling either.

## Phase 06B stability handoff (2026-12-25)

- Fixed the ENet server initialization (no channel argument, `channel_limit(5)`) and the hidden-host stall (VSync off while hosting, with a setting). No packet or gameplay changes.
- Evidence: delivery probe 56–64% to 100%; rendered host holds 60 ticks/s on an inactive workspace, covered and unfocused; post-fix 4/7/10 baselines; all suites pass. [Report](reports/phase-06/PHASE_06B_STABILITY_REPORT.md)
- Open: physical Wi-Fi, hidden guest windows, minimize, latency. External automation committed and pushed `778c849`.
- Next action: Phase 06C — guest window throttling and seven-player Wi-Fi, then repeat the bandwidth experiments against the post-fix baseline.

## Phase 06C network efficiency handoff (2026-12-25)

- Default wire is now range-coded ENet plus input suppression (protocol 5): 2,882 B/s ENet per client at 7 players against 4,249. Compact snapshots remain experimental. Unfocused guests disable VSync. [Report](reports/phase-06/PHASE_06C_NETWORK_EFFICIENCY_REPORT.md)
- Open: physical Wi-Fi, compact latency outliers, guest with a sleeping display, loss behaviour, old-build rejection message.
- Next action: Phase 06D, starting with a seven-player Wi-Fi comparison.

## Phase 06D latency investigation handoff (2026-12-25)

- The 06C latency metric discarded slow samples. Corrected, reference, default and compact all show P50 33 ms and P95 83 ms. Default unchanged (2,876 B/s); compact stays off. [Report](reports/phase-06/PHASE_06D_OPTIMIZATION_REPORT.md)
- Next action: exercise compact through loss/recovery and the environment driver, explain the 83 ms tail, then physical Wi-Fi.

## Phase 06E network acceptance & freeze handoff (2026-12-25)

- Completed `facility7` (9/9 trials: A `4,249.3`, B `2,840.2`, C `1,549.6` B/s mean ENet/client), compact scale/rendered matrix (3/3: `4p` `1,289.5`, `10p` Bunker `1,741.0`, rendered `7p` `1,548.6` B/s, frame P95 `17.092 ms`), UDP fault-proxy matrix (12/12: `0/1/3/5%`, `burst`, `reorder`), trace decomposition, and all offline regressions (14 Godot suites + 12/12 Python tests).
- One-update-late analysis confirmed `apply` is unchanged (~16.6 ms); **106/106** host-matched slow samples were observed after `host_send_tick` (`transit` jumps `16.5 → 65.0 ms`).
- **Decision:** Retain Phase 06D default (`lossless`, v5). Keep compact snapshots (v7) opt-in due to two blockers: (1) shared `complete_state` door-ack omission in `networking/session.gd` (affects both v5 and v7, causes 5 s `DOOR_ACK_TIMEOUT` disconnect), and (2) `env0 positions converge > 0.045 px` under `--compact-snapshots` in `tools/environment_rounds.gd`.
- No commit or push performed. Physical LAN Wi-Fi validation remains pending for Phase 07. See [PHASE_06E_NETWORK_ACCEPTANCE.md](reports/phase-06/PHASE_06E_NETWORK_ACCEPTANCE.md).

## Phase 06F network correctness & reliability closure (2026-12-25)

- Fixed `complete_state` checkpoint recovery in `networking/session.gd` to emit `door_ack` when `not hosting and map_revision > 0`, closing the 5 s `DOOR_ACK_TIMEOUT` disconnect bug on both `v5` and `v7`.
- Investigated and resolved the graphical single-process `env0 positions converge` failure: confirmed compact quantization error is `0.005–0.015 px` (`<= 0.045 px`); same-thread graphical loop `peer=1` hit synthetic 2 ms RTT -> ENet `throttle=0.0` in both `v5` and `v7`, and waiting on `s.tick >= stop_tick` had been fooled by `complete_delta`. Fixed `tools/environment_rounds.gd` to await a post-idle `snapshot_received` tick while keeping the exact `0.045 px` / `0.01 px` assertion.
- Passed `tests/door_recovery_regression.gd` (30 checks), all **17 Godot suites** (16 existing + door recovery), 12/12 Python tests, 4/4 UDP-fault forced door recovery runs (`5%` loss & `350 ms` burst on `v5` & `v7`), repeated 3-environment staged runs (`3×` graphical compact, `1×` graphical lossless, `2×` headless compact, all `failed=0`), `facility7` (`4,249.2 / 2,898.9 / 1,549.5 B/s`), `scale` (`1,289.7 / 1,739.6 / 1,549.4 B/s`), and `12/12` post-fix UDP fault trials.
- **Decision:** Retain `lossless` v5 as current default; mark **compact v7 eligible for Phase 07 physical LAN Wi-Fi validation**. Ready for Phase 07. See [PHASE_06F_CORRECTNESS_CLOSURE.md](reports/phase-06/PHASE_06F_CORRECTNESS_CLOSURE.md).

## Phase 07 LAN Wi-Fi preparation & stop condition (2026-12-25)

- Audited CLI flags, port (`31853`), capture tools (`/usr/bin/tshark` installed on host; `wlp0s20f3`), and export templates (not installed in `~/.local/share/godot/export_templates/`, no `export_presets.cfg`, no Windows/macOS builds).
- Added verified normal-mode CLI switches in `ui/main.gd` (`--reference` for v4, `--compact-snapshots` for v7, `--lan-telemetry` + `--lan-telemetry-dir` for per-round LAN JSON logging), summarized via `tools/phase07_lan_summary.py` (separates app payload, ENet transport, and `tshark` IP capture from Wi-Fi airtime). Added `tools/package_lan_bundle.sh` to create portable Linux project bundles (`/tmp/signal-lost-lan-bundle.tar.gz`) with `McpBridge` verified absent.
- Created [PHASE_07_LAN_TEST_GUIDE.md](LAN_TEST_GUIDE.md) covering topologies A–D, offline WAN-disconnected validation, `tshark` capture commands, blind v5 vs v7 human checklist, and Facility/Bunker/Woods release gates.
- **Stop condition reached:** Physical Wi-Fi devices and human testers are not available to the agent in this session. Retained **lossless v5** as current default and kept **compact v7** as laboratory-validated release candidate pending real-device Phase 07 execution (`PHASE_07_LAN_ACCEPTANCE.md` deferred until actual LAN trials run). This session issued no commit or push; external automation advanced the branch and upstream to `ca0d113` during the work. See the Phase 06E closeout note for the recorded revisions.

## Phase 08B desktop release & Tailscale preparation (2026-12-25)

- Audited Phase 08A status (incomplete: `README.md` and `docs/reports/` were absent; root `PHASE_*.md` reports preserved untouched).
- Added evaluator title menu (`Host Game`, `Join Game`, `Solo Practice`, `How to Play`, `Settings`, `Exit Game`), in-game **How to Play** manual (Main Menu, Lobby, Pause), Lobby **Copy** button, Tailscale IPv4 (`100.64.0.0/10`) classification, protocol badge, explicit timeout vs version mismatch separation, writable `user://lan-telemetry` default path in `ui/main.gd`, original `assets/ui/app_icon.png`, and `export_presets.cfg` (`Linux` & `Windows Desktop`, `0.8.2`, `build/` gitignored).
- Created `README.md`, `docs/REMOTE_MULTIPLAYER_TAILSCALE.md`, `docs/ANDROID_PREPARATION.md`, and `docs/reports/phase-08/PHASE_08B_RELEASE_REPORT.md`.
- **Blockers requiring user download/install approval:** Official Godot `4.7.2.stable` export templates (`~/.local/share/godot/export_templates/4.7.2.stable/`) and `tailscale` (`extra/tailscale 1.104.2-1`) are not installed locally, so standalone `.x86_64`/`.exe` export packages could not be emitted yet. Windows runtime, remote Tailscale, physical LAN Wi-Fi, and Android remain unvalidated. No commits or pushes made.

## Phase 08A documentation consolidation & Phase 08B.2 desktop release closure (2026-12-26)

- **Export templates & standalone archives:** Installed official `Godot_v4.7.2-stable_export_templates.tpz` (`4.7.2.stable`, including `linux_*.x86_64`, `windows_*.exe`, and Android templates) into `~/.local/share/godot/export_templates/4.7.2.stable/`. Built desktop releases via `tools/build_desktop_releases.sh`:
  - `build/dist/Signal-Lost-v0.8.2-Linux-x86_64.zip`: `29,824,758 B` compressed (`75,135,451 B` uncompressed across 5 files; SHA-256 `adc9bbb805cad8970490eb0b05cec8132e61e956fa196afe6ce6e5042662b3cc`).
  - `build/dist/Signal-Lost-v0.8.2-Windows-x86_64.zip`: `39,383,913 B` compressed (`110,776,981 B` uncompressed across 6 files including external `signal-lost.pck`; SHA-256 `dc4b1b8d85efffc4c9786d636b3394f21051969b3b59d5e2f0873ce8d927dcb4`).
  - Verified zero excluded dev/benchmark/MCP/reference files inside exported PCK (`Zero forbidden dev files stored in PCK`).
- **Standalone Linux runtime & telemetry verification:** Inspected rendered captures of exported `signal-lost.x86_64` across Main Menu, How to Play, Settings, Solo Practice Lobby, and Active Round (`docs/screenshots/phase-08b2-standalone/01..05`). Verified `--lan-telemetry` writes JSON (`11,214 B`) into `~/.local/share/godot/app_userdata/SIGNAL LOST/lan-telemetry/`. Ran 4-peer localhost lifecycle tests using exported `signal-lost.x86_64` (`v5-lossless` and `v7-compact`, `codes=[0, 0, 0, 0]`, `errors=[]`, `3/3` fragments, `exit_unlocked=true`, guest 1 ENet `2,548.6 B/s` vs `1,699.5 B/s`).
- **Documentation consolidation (Phase 08A):** Cleaned repository root to `AGENTS.md`, `README.md`, `project.godot`, `export_presets.cfg`. Organized historical reports into `docs/reports/phase-04..08/`, screenshots into `docs/screenshots/`, core guides (`TECHNICAL_REPORT.md`, `GAMEPLAY_GUIDE.md`, `ARCHITECTURE.md`, `NETWORKING.md`, `BENCHMARK_RESULTS.md`, `BENCHMARK_SPEC.md`, `LAN_TEST_GUIDE.md`, `REMOTE_MULTIPLAYER_TAILSCALE.md`, `ANDROID_PREPARATION.md`, `DEVELOPMENT.md`), and verified `0` broken markdown links.
- **Tailscale & Android readiness:** Verified `tailscale` installed and `tailscaled` active (`tailscale0` present); updated virtual-LAN label to neutral `Virtual LAN / CGNAT: %s:%d`; verified `0.0.0.0:31853` bind. Audited Android host prerequisites (templates ready; host JDK / Android SDK / `sdkmanager` / `adb` missing).
- **Retained invariants & pending gates:** **Lossless v5** remains production default; **Compact v7** remains Phase 07 lab-validated candidate; Bunker/Woods remain gated behind `--development`; `McpBridge` absent; no git commits or pushes made. **Pending validation:** Windows x86_64 runtime execution, remote Tailscale multi-device testing, physical 802.11 LAN Wi-Fi validation, and Phase 08C Android port. See [PHASE_08B2_CLOSURE_REPORT.md](reports/phase-08/PHASE_08B2_CLOSURE_REPORT.md).

## Phase 08C native Android port, touch controls & cross-platform preparation (2026-12-26)

- **Android toolchain installed (user-space, zero `sudo`):** OpenJDK `17.0.21.1+2` (`~/Android/jdk-17`), Android `cmdline-tools/latest`, `platform-tools` (`adb` `37.0.3`), `platforms;android-36`, `build-tools;36.1.0` (`apksigner` `0.9`, `aapt2`), and debug keystore (`~/.local/share/godot/keystores/debug.keystore`), configured in `~/.config/godot/editor_settings-4.7.tres`.
- **Shared input & multitouch implementation:** Added [ui/player_input.gd](../ui/player_input.gd) (`STICK_DEADZONE = 0.22`, 16-sector unit vector quantization preserving `10 Hz` unchanged-input suppression and diagonal speed limits), [ui/screens/touch_controls.gd](../ui/screens/touch_controls.gd) (finger-index tracking for virtual stick + simultaneous `SPRINT`, `ACT`, and `LAMP` + drag-out & cancel handling), safe-area/cutout/virtual-keyboard adaptation in [ui/screens/session_interface.gd](../ui/screens/session_interface.gd) & [ui/screens/round_hud.gd](../ui/screens/round_hud.gd), `expand` stretch + landscape orientation in `project.godot` (`import_etc2_astc=true`), OS focus/pause stop-intent flush (`networking/session.gd::flush_stop_intent()`), and unrooted telemetry Settings toggle + JSON clipboard copy. Desktop layouts, protocols (`v5` default, `v7` dev candidate), and map gates (`Bunker`/`Woods` gated) remain untouched on desktop.
- **Verified Android APK artifact:** Built via `tools/build_android_apk.sh` (`export_presets.cfg` `[preset.2]`): `build/android/signal-lost-v0.8.2-debug.apk` (`30,064,206 B`, SHA-256 `0926b2d2220625f1a2018298b6d45e7b9831f36eeabc75b64571768af1172341`, `org.signallost.game`, `arm64-v8a`, `minSdk 24`, `targetSdk 36`, `apksigner` v2+v3 verified, `ZERO_FORBIDDEN_IN_APK`).
- **Verification & baseline parity:** Passed **18/18 Godot regression suites** (including new `tests/android_mobile_regression.gd` `35/0`) + `12/12` Python tests, inspected 20:9 mobile captures (`docs/screenshots/phase-08c-mobile/`), and verified 7-player desktop `v5` parity (`2,892.3 B/s` mean ENet/client, `0.0 px` convergence error, `0.396 ms` host tick P95). Rebuilt desktop release ZIPs (`SHA256SUMS.txt` updated).
- **Pending physical validation:** No physical Android phones or emulator were attached (`adb devices` empty). Android device runtime, touch feel on phone glass, Windows runtime, remote Tailscale play, and physical multi-device 802.11 Wi-Fi validation remain pending (see [ANDROID_MULTIPLAYER_GUIDE.md](ANDROID_MULTIPLAYER_GUIDE.md) and [PHASE_08C_ANDROID_REPORT.md](reports/phase-08/PHASE_08C_ANDROID_REPORT.md)). No commits or pushes made.

## Phase 08C.2 desktop visual regression, release versioning & v0.9.0 closure (2026-12-26)

- **Desktop visual regression caught & fixed:** Matched `94b4f47` (pre-Android) vs `HEAD` desktop testing uncovered that setting `window/stretch/aspect="expand"` globally in `project.godot` caused tall/half-tiled desktop windows (`vp_rect = 880×985`) to zoom `ArenaView` in to `1.8×` instead of pre-Android `1.339×` (`880×675`). Reverted desktop `project.godot` stretch aspect to `"keep"` and applied `CONTENT_SCALE_ASPECT_EXPAND` at runtime only when `OS.has_feature("mobile")` (`ui/main.gd`).
- **Verified post-fix desktop visual parity (`docs/screenshots/phase-08c2-desktop/` vs `94b4f47`):**
  - Desktop menus (`ui_menu_880x675.png`, `ui_menu_1280x720.png`): `max_diff=0.0`, `mean=0.0`, exact pixel match; `touch_controls.visible=false`; `LabAudio.has_audio()=true`; HUD labels & `1.339286` zoom preserved.
  - All three environments (`Facility`, `Bunker`, `Woods` at `1280×720`, seed `2026`): textures, lighting, flashlight wall occlusion, actor sprites, camera zoom (`1.428571`), and particles verified (`mean_diff=0.009–0.044`, `PSNR 59.1–68.5 dB` from frame particle variance).
- **Release preservation & non-overwriting `v0.9.0` builds:**
  - Investigated `v0.8.2` archive overwrite: original `v0.8.2` ZIPs (`adc9bbb...`, `dc4b1b8d...`) were overwritten in-place during 08C; recovered the exact pre-08C Linux binary (`signal-lost.x86_64`, `75,122,440 B`, SHA-256 `aeba6e44...`) and support files from `/tmp/linux-standalone-eval/` into `build/archive/v0.8.2/linux/`.
  - Updated `tools/build_desktop_releases.sh` and `tools/build_android_apk.sh` with per-version staging dirs and non-overwrite refusal guards (`--force` required to overwrite).
  - Bumped product version to **`0.9.0`** (`versionCode 90` on Android, `org.signallost.game`, debug-signed; wire protocols `v5` default / `v7` candidate and `Facility`-only gates unchanged):
    - `build/dist/Signal-Lost-v0.9.0-Linux-x86_64.zip` (`29,847,355 B`, SHA-256 `7b264a3ffa14858e1fb8ae48090f7c5dfa09c1fea83b76bdc9b3e9267a9d449b`)
    - `build/dist/Signal-Lost-v0.9.0-Windows-x86_64.zip` (`39,406,532 B`, SHA-256 `087efbcbe67f34948529d44fe02b702a3382217652d8049c1ae44e417974ee15`)
    - `build/dist/Signal-Lost-v0.9.0-Android-arm64-debug.apk` (`30,064,206 B`, SHA-256 `6e5350c5b791d9ad4a0af8e29c244e699cf2653ec01fc3457f150ace5febb001`)
- **Guides & changelog:** Added [CHANGELOG.md](../CHANGELOG.md), updated `README.md`, `docs/REMOTE_MULTIPLAYER_TAILSCALE.md` (Linux + Windows friend guide), and `docs/ANDROID_MULTIPLAYER_GUIDE.md` (11-item physical Wi-Fi checklist). See [PHASE_08C2_CLOSURE_REPORT.md](reports/phase-08/PHASE_08C2_CLOSURE_REPORT.md). No commits or pushes issued.

## Phase 08D.1 repository and product showcase closure

- Confirmed the GitHub discrepancy directly. The default `master` has no root README. The development branch has the earlier README and documentation consolidation. The current showcase and hygiene edits are local and unstaged.
- Published the product presentation to the working tree, indexed historical evidence, and isolated local-only material. Checked the existing v0.9.0 checksums, Markdown targets, Godot startup, Python tests, and MCP status. Graphical recording remains deferred because neither display driver was available.
- Feature development is frozen. Next, run Phase 07B with the [remote multiplayer guide](REMOTE_MULTIPLAYER_TAILSCALE.md), then Phase 07C with the [offline LAN guide](LAN_TEST_GUIDE.md) and seven simultaneous players. Keep lossless v5 as the production default. [Closure report](reports/phase-08/PHASE_08D1_CLOSURE_REPORT.md).

## Phase 07A.2 single-machine audit · stopped at user request

- Completed all nine matched rendered-host trials at 6, 7 and 10 players. The seven-player v4/v5/v7 comparison was 4,249.5 / 2,811.5 / 1,551.8 B/s of combined ENet traffic per remote client on localhost.
- One seven-player v7 run reached 480.016 seconds with 1,458.6 ENet B/s per remote client, no unexpected disconnects, and an agreed Time Expired outcome. The six-player full-round pair and seven-player v5 endurance remain incomplete. The active retry and queued work were stopped.
- Retain v5 and use the v0.9.0 packages for Phase 07B human remote testing, followed by Phase 07C physical offline Wi-Fi. [Network endurance audit](reports/phase-07/PHASE_07A2_NETWORK_ENDURANCE_AUDIT.md).

## v0.9.0 desktop installers · prepared for approval

- Built an x86-64 AppImage and a per-user Windows Setup installer from the verified v0.9.0 ZIP payloads. AppImage uses the official icon and standard XDG launcher integration. NSIS 3.11 built the Windows installer with Start Menu integration, an optional desktop shortcut, and a per-user uninstall entry.
- Installed the Linux launcher on Omarchy and opened a mapped Signal Lost window from the desktop entry. Verified Linux install and uninstall in a temporary home with spaces in its path. Both installer checksums passed, and the extracted game binaries matched the original ZIP members byte-for-byte. Native Windows runtime remains pending.
- The three additional assets are in `build/dist/` and await approval. Existing public downloads and the Android APK were preserved. The next action is to publish the new assets only after the owner approves them. [Desktop installation guide](DESKTOP_INSTALLATION.md).

## Two- and three-player multiplayer · source validation

- Lowered the standard lobby minimum to two total players and kept the development and Solo Practice minimum at one. Recommend 4–7 players. The change uses the existing smallest map, objective and Hunter difficulty band and leaves the wire protocol, tick rates and transport defaults intact.
- Tested 100 deterministic seeds per roster size and environment across Facility, Bunker and Woods. All 600 layouts had reachable objectives and extraction, three fragments and a two-pad relay. Standard two- and three-player ENet lobbies completed staged rounds on all three maps with matching digests, movement and collision convergence, shortcut synchronization, capture and rescue in both host and guest roles, extraction and agreed Victory. The fixture staged positions and Hunter encounters. Natural human difficulty and physical desktop/Android multiplayer remain unvalidated. The Android shared-input regression passed and ADB found no attached device.
- Existing v0.9.0 ZIPs, APK and desktop installers passed checksum checks. They still use the four-player standard minimum. Evidence is retained locally under `benchmarks/results/small-session/`. Keep the pending installer publication separate from this source change.

## v0.9.1 Playtest Update · public all-map release prepared for approval (2026-12-27)

- **Public availability of all three maps (`gameplay/environment_registry.gd`, `ui/screens/environment_select.gd`, `ui/main.gd`):** Enabled `released = true` for **The Containment Facility**, **The Forgotten Bunker**, and **The Hollow Woods**, removed `preview` / `awaiting acceptance` gating labels from map selection cards, and allowed `--preview-bunker` / `--preview-woods` preselection in normal play without requiring `--development`. No sequential progression or unlock rules exist; any map is independently selectable by hosts in normal multiplayer (`2–10` players) and Solo Practice (`1` player).
- **Updated release packaging (`0.9.1`, Android `versionCode 91`, re-exported at `f3a3904`):** Built all five distribution artifacts under `build/dist/` while preserving existing `v0.9.0` assets intact:
  - `Signal-Lost-v0.9.1-Windows-x86_64-Setup.exe` (`28,995,855 B`) & `Signal-Lost-v0.9.1-Windows-x86_64.zip` (`39,387,889 B`)
  - `Signal-Lost-v0.9.1-Linux-x86_64.AppImage` (`28,027,384 B`) & `Signal-Lost-v0.9.1-Linux-x86_64.zip` (`29,828,723 B`)
  - `Signal-Lost-v0.9.1-Android-arm64-debug.apk` (`30,043,223 B`, `versionCode=91`, SHA-256 `4e8669555107594b62fda6afb7db025805b846f584e9332e79dd21e964ddb141`)
  - Updated checksum manifests (`SHA256SUMS-v0.9.1.txt`, `SHA256SUMS-v0.9.1-native-installers.txt`) and `tools/build_native_installers.sh` / `tools/packaging/windows.nsi`.
- **Verification:** Ran all 17 Godot regression suites, 12/12 Python unit tests, 4-peer ENet environment-switching rounds (`Facility → Bunker → Woods → Facility`, `--force-recovery`) on both Lossless `v5` and Compact `v7`, and standalone exported `build/linux/v0.9.1/stage/signal-lost.x86_64` 4-peer ENet rounds (`v5`) across all three environments (`0.0 px` convergence error, all 7 checks passed on each map). Kept **Lossless v5** as default and **Compact v7** experimental; `McpBridge` absent from `project.godot`; Markdown relative link check passed (`0` broken).
- **Pending & approval gate:** Physical multi-device 802.11 Wi-Fi validation, human multiplayer playtesting across all three maps, native Windows execution, and physical Android device runs remain pending. Packages await explicit user approval before committing, pushing, or publishing releases.

## v0.9.1 publication verification

- Corrected all map cards to show 2–10 players and recommend 4–7. Re-exported all platforms and archived the earlier v0.9.1 candidates. Removed development test workloads from the public export presets while retaining the source benchmark entry point.
- Enumerated and ran all 18 on-disk Godot regression suites and 12 Python tests. All passed. The earlier 17-suite summary does not enumerate its run, so the omitted suite cannot be identified from that record. The current run includes the small-roster generation and lobby checks, actor/landmark coverage, and Android shared-input coverage.
- Both final exported Linux instances joined a standard two-player expedition on loopback through the graphical UI without development flags. The host alone was blocked. Both peers reached the active round. The installed v0.9.1 AppImage launched graphically through the Omarchy application entry.
- The desktop PCKs and Android export contain identical session, map selection, and main entry bytecode. Both native installers contain the audited desktop payloads. APK signature, checksums, and distribution exclusions were verified. Evidence remains under the ignored `benchmarks/results/v0.9.1-release/` directory. Physical Wi-Fi, human multiplayer, native Windows runtime, and physical Android validation remain pending.

## Phase 10 — Production Readiness Audit (`v0.9.1` -> `v1.0.0`) (2026-12-30)

- **Baseline verified:** Audited `master` (`2613ed6b8c41a590a36266a25f1f28b15d9ffc01`), confirming clean working tree and `0` runtime source diffs against published tag `v0.9.1` (`f3a39044f080b589aa2a7ee4f9123e5c27ee42ff`).
- **Deliverables created:**
  - [PHASE_10_PRODUCTION_READINESS_AUDIT.md](reports/phase-10/PHASE_10_PRODUCTION_READINESS_AUDIT.md) — Source-verified audit across multiplayer connectivity, networking architecture, reliability, gameplay & presentation, cross-platform compatibility, and security/release engineering, with `20` prioritized findings (`F-01`–`F-20`, classified `P0`–`P3`).
  - [STABLE_RELEASE_SPEC.md](STABLE_RELEASE_SPEC.md) — Measurable `v1.0.0` acceptance gates (`Gate A` through `Gate E`).
  - [STABLE_RELEASE_ROADMAP.md](STABLE_RELEASE_ROADMAP.md) — Dependency-ordered implementation plan for Phases `11`–`15`.
- **Key P0 blockers before `v1.0.0`:** Native Windows runtime testing (`F-01`), physical Android runtime testing (`F-02`), physical 7-player 802.11 Wi-Fi validation (`F-03`), Phase 07A.2 7-player endurance host-drop root cause & crash diagnostics (`F-04`), missing root `LICENSE` file (`F-05`), and Android non-debug release signing (`F-06`).
- **Next authorized action:** Review and approve **Phase 11 (Seamless Multiplayer Connectivity)** milestones (`11.1` LAN UDP discovery, `11.2` `IP:port` & room codes, `11.3` socket/firewall diagnostics, `11.4` optional UPnP) before starting implementation. No code, packages, commits, or pushes were modified in Phase 10.

## Phase 11A — Automatic LAN Discovery (`UDP 31854`) (2026-12-30)

- **Corrected Phase 10 docs with user-confirmed physical evidence:** Updated `PHASE_10_PRODUCTION_READINESS_AUDIT.md` and `STABLE_RELEASE_SPEC.md` with physical two-device Android–Linux `v0.9.1` Wi-Fi play, Tailscale remote connectivity, and Linux UFW `UDP 31853` allow findings while retaining pending formal Android, Windows, and 7-player Wi-Fi gates.
- **Implemented independent LAN discovery (`networking/lan_discovery.gd`, `networking/session.gd`, `ui/main.gd`, `ui/screens/session_interface.gd`):**
  - Client-initiated `PacketPeerUDP` broadcast probe (`SLDR`, `12 B`) on ephemeral client ports -> host responder on `UDP 31854` (`SLDA`, `27–96 B` unicast reply, `350 ms` per-IP rate limit, endpoint derived strictly from `udp.get_packet_ip()`).
  - Isolated from benchmarks (`Session.discovery_enabled` defaults to `false`, enabled only in normal `ui/main.gd` runs) and Solo Practice / loopback hosts.
  - Extended Join UI with **Nearby Expeditions** list, `Refresh`, searching/empty states, compatible/incompatible/full/in-round badges, one-click `Join`, measured probe RTT, and preserved **Manual Connection** fallback.
- **Verified:** `tests/lan_discovery_regression.gd` (`48/48` passed; probe `elapsed_ms=0`, `host_tx_bytes=34`, `client_tx_bytes=36`), graphical localhost discovery & join (`docs/screenshots/phase-11a-join-discovery.png`, `admitted=true`), all `19` Godot regression suites + `12/12` Python unit tests, and `0` broken Markdown links.
- **Pending:** Physical Android–Linux and Windows–Linux LAN discovery tests remain pending (report: [PHASE_11A_LAN_DISCOVERY.md](reports/phase-11/PHASE_11A_LAN_DISCOVERY.md)). No release packages rebuilt, committed, or pushed.

## Phase 11B — Connection Codes, Endpoint Parsing & Discovery Hardening (2026-12-30)

- **Hardened `LanDiscovery` (`networking/lan_discovery.gd`):** Restricted directed `/24` fallback broadcasts to RFC1918 LANs (accepting optional subnet masks), blocked public routable IPs from receiving discovery replies (`is_local_discovery_peer`), added `GLOBAL_MAX_REPLIES_PER_SEC = 12` alongside `350 ms` per-IP cooldown, and replaced bulk map clearing with stale-first/oldest-evict cleanup. Clarified L2 broadcast vs full AP client isolation behavior.
- **Implemented `Endpoint` & `SL1-` connection codes (`networking/endpoint.gd`, `networking/session.gd`, `ui/screens/session_interface.gd`):** Reversible Base32 + CRC-16/CCITT offline codes (`SL1-XXXX-...` for IPv4, 36 chars for IPv6) plus unified parsing for IPv4, `IPv4:port`, IPv6, `[IPv6]:port`, Tailscale `100.64.0.0/10`, whitespace trimming, and conflict detection against manually edited port fields.
- **Updated Host Lobby & Join UI:** Added **Copy Address**, **Copy Code**, and **Copy Virtual Code** (when Tailscale/CGNAT present) in the host lobby; updated Join screen to accept `IP`, `IP:port`, or `SL1-` codes alongside **Nearby Expeditions**.
- **Verified:** `tests/endpoint_connection_regression.gd` (`40/40`, live ENet joins via both `IP:port` and `SL1-`), `tests/lan_discovery_regression.gd` (`51/51`), all `20` Godot regression suites + `12/12` Python tests, 7-player `v5` sanity benchmark (`complete-7`, `0` errors, `0.0 px` convergence error, `0.424 ms` host tick P95), graphical captures (`docs/screenshots/phase-11b-host-lobby.png`, `phase-11b-join-screen.png`), and `0` broken Markdown links.
- **Pending:** Physical Android clipboard/keyboard and native Windows UI checks remain pending (report: [PHASE_11B_CONNECTION_CODES.md](reports/phase-11/PHASE_11B_CONNECTION_CODES.md)). No release packages rebuilt, committed, or pushed.

## Phase 11C — Connection Diagnostics & Failure Handling (2026-12-30)

- **Implemented `ConnectionDiagnostics` (`networking/connection_diagnostics.gd`, `networking/session.gd`, `ui/screens/session_interface.gd`):** Added structured lifecycle stages (`Validating` → `Connected`/`Failed`/`Cancelled`), 14 error categories separating confirmed rejections from uncertain timeouts, host socket/discovery diagnostics (`host_diagnostics()`), contextual Linux/Windows/Android/Tailscale guidance, Retry/Cancel actions, expandable Troubleshooting Details, and privacy-redacted **Copy Diagnostics** (`export_diagnostics()`).
- **Verified:** `tests/connection_diagnostics_regression.gd` (`33/33`, including live ENet `::1` IPv6 loopback probe `bind_err=OK connected=true`), all `21` Godot regression suites + `12/12` Python tests, failure UI captures (`docs/screenshots/phase-11c-join-failure.png`, `phase-11c-host-bind-failure.png`), and `0` broken Markdown links.
- **Matched 3-Trial 7-Player `v5` Benchmark (`seed=2026`, `warmup=5 s`, `duration=30 s`, `--defer-extraction`):** Mean client ENet **`2,873.0 B/s`** (peak mean `2,911.1 B/s`, app payload `3,176.1 B/s`, host ENet `17,241.6 B/s`, tick P95 `0.404 ms`, `0.0 px` convergence error, `0` errors), confirming zero regression vs Phase 06F/07A.2 baselines.
- **Pending:** Native Windows UI/Defender, physical Android diagnostic UI, and 7-player physical Wi-Fi validation remain pending (report: [PHASE_11C_CONNECTION_DIAGNOSTICS.md](reports/phase-11/PHASE_11C_CONNECTION_DIAGNOSTICS.md)). No commits, pushes, or release rebuilds performed.

## Phase 11D — Remote Multiplayer Connectivity Research & Redaction Follow-Up (2026-12-30)

- **Godot `4.7.2` & ENet Feasibility Experiments (`scratch/probe_enet_api.gd`, `scratch/exp_enet_socket.gd`):** Verified `PacketPeerUDP` cannot share ENet's bound port (`Unavailable`), `ENetConnection` exposes `socket_send()` and `get_local_port()` (sending raw `PUNCH_PROBE` packets from the live ENet socket) but lacks `socket_recv()` for STUN replies, and `UPNP` is available natively.
- **Architectural Recommendation (`$0/mo` `v1.0.0` vs `v1.1`):** Retain offline LAN + opt-in time-bounded `UPNP` + IPv6 direct + optional lobby passcode + Tailscale fallback for `v1.0.0` (`$0` infra), and defer lightweight UDP rendezvous + `ENetConnection.socket_send()` hole punching (`~24.6 MB` / 7p `v5` round if relayed) to an optional `v1.1` update.
- **Phase 11C Redaction Follow-Up (`networking/connection_diagnostics.gd`):** Extended `redact_text()` to also strip IPv6 literals, `SL1-` connection codes, and `Bearer`/`tskey-`/`password=`/`token=` strings (`36/36` checks in `tests/connection_diagnostics_regression.gd`).
- **Deliverables:** [PHASE_11D_REMOTE_CONNECTIVITY_RESEARCH.md](reports/phase-11/PHASE_11D_REMOTE_CONNECTIVITY_RESEARCH.md), [REMOTE_CONNECTIVITY_DECISION_MATRIX.md](reports/phase-11/REMOTE_CONNECTIVITY_DECISION_MATRIX.md), [REMOTE_CONNECTIVITY_ARCHITECTURE.md](reports/phase-11/REMOTE_CONNECTIVITY_ARCHITECTURE.md), and updated `STABLE_RELEASE_ROADMAP.md`. No production remote connectivity implemented, committed, or pushed.

## Interview Submission Preservation & Branch Isolation (2026-12-30)

- **Verified frozen submission & public state:** Confirmed `v0.9.1` (`f3a39044f080b589aa2a7ee4f9123e5c27ee42ff`, 7 assets) and `v0.9.0` (`09c2a53b2b2faa17809b69329ab0b36d39652ccd`, 4 assets) releases/tags intact on GitHub; confirmed `master` matches `origin/master` (`48b2d081aadc094b6b12317622df45413729bb13`) with public `README.md` `v0.9.1` download links preserved.
- **Isolated local development branch:** Created local branch `development/stable-v1` from `master` without pushing, preserving all working-tree changes cleanly.
- **Documented permanent constraints:** Updated `AGENTS.md`, `STABLE_RELEASE_SPEC.md`, `STABLE_RELEASE_ROADMAP.md`, and `PROGRESS.md` with LAN-first/offline-capable invariants, Local Network default, no automatic port exposure, and explicit owner release-authorization gates. Awaiting review before continuing Phase 11E.1.

## Phase 11E — Offline LAN Connectivity Acceptance (`v0.9.2-dev`, 2026-12-30)

- **Release isolation verified (`development/stable-v1` @ `2194eb5`):** Confirmed `v0.9.1` (`f3a3904`) & `v0.9.0` (`09c2a53`) tags/assets and `README.md` untouched; audited `2613ed6..48b2d08` on `master` (contains Phase 11A–11D code/docs, zero changes to `README.md` or `v0.9.1` release assets). Integrated internet hosting / UPnP / rendezvous / relays deferred beyond `v1.0.0`; `v0.9.2` recorded strictly as an internal development milestone.
- **Offline-first & connectivity acceptance:** Confirmed zero `HTTPRequest`/`UPNP`/DNS/OS-exec calls in runtime code; verified multi-client discovery (`1512 ms` staggered by `350 ms` per-IP cooldown on shared `127.0.0.1`), live IPv6 `::1` `Session` admission, simulated mobile Join layout ([phase-11e-mobile-join.png](screenshots/phase-11e-mobile-join.png)), all `21` Godot regression suites + `12/12` Python tests, and `0` broken Markdown links.
- **Matched `v5` benchmarks (`seed=2026`, `--defer-extraction`):** 7-player 3-trial mean client ENet **`2,855.6 B/s`** (peak **`2,893.8 B/s`**, tick P95 **`0.385 ms`**, `0.0 px` error); 4-player **`2,453.6 B/s`**; 10-player **`4,127.3 B/s`** (`0` errors).
- **Phase 12 readiness:** Ready on localhost/Linux; physical Android–Linux, Windows–Linux, offline multi-device Wi-Fi, and 7-player Wi-Fi tests remain pending ([PHASE_11E_LAN_CONNECTIVITY_ACCEPTANCE.md](reports/phase-11/PHASE_11E_LAN_CONNECTIVITY_ACCEPTANCE.md)). No commits, pushes, or release rebuilds performed.
