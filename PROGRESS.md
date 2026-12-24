# SIGNAL LOST progress

**Current phase:** Phase 04B core implementation, offline verification and functional localhost hunter acceptance passed. Independent manual graphical multiplayer and physical Wi-Fi validation remain outstanding.

## Earlier phases

- Phase 02 localhost smoke artifacts passed at 2, 4, 7 and 10 total processes on Godot `4.7.2.stable.arch_linux.ed1daf0bf`.
- Phase 03 has a direct-IP lobby, authoritative movement and collision, reliable roster and lifecycle, full snapshots with input acknowledgments, and remote interpolation. The offline suite recorded nine passing Python tests and 28 passing Godot assertions.
- Independently audited 12 external production trial manifests and the raw per-peer logs and samples. Three trials each passed at 1, 4, 7 and 10 total localhost processes. Verified 66 successful process exits and 20 matching authoritative checkpoints per trial with 0 px position difference. The nine multiplayer trials passed planned client departure and host shutdown checks.
- The [baseline report](benchmarks/PHASE_03_BASELINE.md) records the aggregated results, reproduction commands and raw evidence index. All measured runs used clean revision `f695f43dccd33304ac7d45f4106280970e417862`. The separate three-second sanity run is excluded. Keep the baseline implementation and report for controlled optimization comparisons.

## Phase 04A starting tree

- HEAD and origin/master pointed to `f695f43dccd33304ac7d45f4106280970e417862`.
- Existing user changes were modifications to `BENCHMARK_SPEC.md` and `PROGRESS.md`, and the untracked `benchmarks/PHASE_03_BASELINE.md`. The baseline report and prior evidence were retained.

## Phase 04A implementation

- Added `gameplay/maze.gd` and `gameplay/round_state.gd` for generator v2, graph validation, grid collision, lifecycle and outcomes. The generator uses a deterministic corridor backbone, extra cross-links, room cuts and graph-based placement.
- Updated `networking/session.gd` and `networking/protocol.gd` for the protocol v2 map barrier, round-scoped input and snapshots, phase deadlines and lobby reset. The Phase 03 workload retains its protocol v1 arena and frozen revision.
- Added `ui/laboratory_view.gd` and updated `ui/arena_view.gd`, `ui/main.gd` and `project.godot` for the local theme catalog, camera, input actions and HUD.
- Added `tests/procedural_regression.gd` and extended `tests/arena_workload.gd` and `tools/arena_bench.py` with an opt-in procedural scenario. Updated `ARCHITECTURE.md`, `GAME_DESIGN.md`, `IMPLEMENTATION_PLAN.md`, `BENCHMARK_SPEC.md`, `tests/README.md` and this handoff.

## Phase 04A evidence

Godot `4.7.2.stable.arch_linux.ed1daf0bf` passed the main-scene headless boot, headless smoke, 28 existing arena assertions and 1,855 procedural assertions. All nine Python regressions passed. The procedural suite exercised 300 seed/config pairs, repeated generation and canonical digests, checked cell collision and required routes, drove the round protocol through serialized messages in one process, and exercised camera and HUD state in the normal scene. The seven-player acknowledgement test covers the host's barrier logic. It supplies no ENet transport measurement. [Final procedural log](benchmarks/results/phase-04a-offline/procedural-final.log) · [Offline artifacts](benchmarks/results/phase-04a-offline/)

| Players | Floor tiles | Grid cycles | Longest spawn-to-candidate route | Mean / max generation |
| --- | ---: | ---: | ---: | ---: |
| 4 | 200–250 | 39–139 | 66 tiles | 3.87 / 6.01 ms |
| 7 | 296–353 | 58–174 | 84 tiles | 7.60 / 12.01 ms |
| 10 | 402–478 | 63–214 | 94 tiles | 12.55 / 15.36 ms |

Generation times cover the first generate-and-validate call per seed. Grid cycles count independent cycles in the four-neighbor tile graph, including room interiors. All tested layouts passed on the first attempt. The longest-route entry is the maximum shortest-path length from a spawn to any required candidate tested in that band. These are geometry and generation measurements. Objective completion and human pacing still require a playtest.

The earlier sandbox attempts for procedural seven-player and arena four-player runs were blocked at socket creation. The successful external runs below supply the runtime evidence. Godot MCP statically verified the main scene and Session child.

- [Blocked procedural run](benchmarks/results/2026-12-24/2d1c621d6fd6341bac0eab04245d4e88d885fd78/procedural-7-5f188b9f588c4c3aa549e7a35806e5cf/result.json)
- [Blocked arena rerun](benchmarks/results/2026-12-24/2d1c621d6fd6341bac0eab04245d4e88d885fd78/arena-4-855e4238ee1645feae1c546f046d5197/result.json)

## Localhost runtime acceptance closed

The audit passed all applicable functional checks in six external runs on clean revision `c785d91fc622791d07088718ca82b11440ddbea1`. These include the headless procedural 1/4/7/10 matrix, the seven-player X11 host run with six headless clients, and the original four-player arena regression. All 33 processes exited successfully. All procedural peers agreed on both round digests and completed initialization, spawning, countdown, workload, expiry and restart. The raw matched-tick comparisons found 0 px divergence, and each multiplayer run passed planned client departure and host shutdown. [Audit and raw manifests](benchmarks/PHASE_04A_LOCALHOST.md)

The rendered host observed a 16.894 ms frame interval P95 against the provisional 16.67 ms target. The headless seven-player run recorded one client's 40/60 accepted snapshots, and the rendered host accepted 133 inputs against 539 client application sends. The trials still passed the functional gate. Sustained performance and the causes of the observed rate shortfalls remain unassessed.

## Phase 04B hunter handoff

- Implemented host-only patrol, investigation, pursuit, search, capture and recovery. The hunter uses a cached BFS field, grid sight and host-generated sprint noise. The host validates held E rescue, a 45-second captive window, three-second holds and two seconds of immunity after rescue.
- The normal menu uses protocol v3 with a 12-byte snapshot trailer and reliable capture/rescue state. The arena and procedural workloads keep their v1 and v2 contracts. The opt-in hunter workload exercises real sight, pursuit, host capture and remote rescue with an interrupted hold.
- Godot `4.7.2.stable.arch_linux.ed1daf0bf` passed 46 hunter assertions, 1,855 procedural assertions and 28 arena assertions. Nine Python regressions passed. Short headless localhost trials passed at 4, 7 and 10 total players with 20 matching hunter and player checkpoints per trial, zero reported player position error, and planned disconnects. Both legacy four-player runs passed. The rendered seven-player retry passed its functional checks, with one all-peer checkpoint, a 16.990 ms frame P95, and one client receiving only two measured snapshots. The earlier rendered run disconnected before expiry. The measured windows used three seconds and primarily covered hold/recovery, so sustained pursuit and update delivery remain uncharacterized. [Phase 04B evidence](benchmarks/PHASE_04B_RUNTIME.md)

## Rendered-host diagnostic

Matched seven-player hunter trials passed with five seconds of warm-up and a nominal 30-second window. The rendered trial had three roughly one-second frame intervals and a 32.6-second wall-clock measurement. The historical severe snapshot deficit occurred before game validation and reduced the shared trace to one tick. Temporary instrumentation reproduced input suppression on two low-throttle ENet sender links with zero game-level input rejections. The first rendered host exit and the exact historical downlink suppression cause remain unresolved. The benchmark now treats unplanned host loss as a failed client exit and reports all exit codes observed during a failed polling pass. [Diagnostic and raw evidence](benchmarks/RENDERED_HOST_DIAGNOSTIC.md)

## Next action

Run independent manual graphical gameplay, including a lost-target chase, concurrent captives and rescue during a disconnect. Complete and archive a human seven-player physical Wi-Fi session before claiming Wi-Fi acceptance. [Validation procedure](tests/README.md#phase-04b-hunter)

## Phase 04C complete cooperative loop

- Implemented `gameplay/signal_round.gd` with shared objectives (3/4/5 stations by roster band), cooperative relay (18 s solo / 6 s co-op, fallback preserved), single-action `E` resolution (rescue → unlocked exit → station pad), machinery noise hook, constrained single-shortcut door mutation (occupancy, captive/pad/exit, rescue/interaction LOS, full floor connectivity, BFS invalidation, revision+digest), flashlight battery (120 s charge, 0.5 s cooldown, forced-off rearm), scheduled blackouts (10 s each, roster-band starts), exit unlocking, 1 s extraction holds, and team outcomes (`VICTORY`, `PARTIAL_ESCAPE`, `DEFEAT`, `TIME_EXPIRED`).
- Integrated protocol v4 (`complete_mode`, implies `hunter_mode`) in `networking/protocol.gd`, `networking/session.gd`, and `networking/telemetry.gd` with **0 additional steady-state bytes** per input or snapshot, descriptor digest agreement, widened shared `hunter_watermark`, reliable binary `complete_delta` events, atomic `complete_state` checkpoints (10-player initial checkpoint = 2,280 B < 4,096 B), `door_ack` tracking (2 s resend / 5 s timeout), and `complete_recover` (including terminal recovery).
- Updated `ui/laboratory_view.gd`, `ui/arena_view.gd`, `ui/main.gd`, and `project.godot` (added `flashlight` on `F`) with readable placeholder station/relay/door/exit markers, directional flashlight cone, blackout faint radius (≥1.5 cells), contextual prompts, HUD gauges, and results summary.
- Extended `tests/arena_workload.gd` and `tools/arena_bench.py` with opt-in `--world complete`, preserving all legacy `arena`, `procedural`, and `hunter` workloads and the benchmark exit-status correction.
- **Offline verification passed** on Godot `4.7.2.stable.arch_linux.ed1daf0bf`: `complete_regression.gd` (1,554 passed, 0 failed), `hunter_regression.gd` (46 passed, 0 failed), `arena_regression.gd` (28 passed, 0 failed), `procedural_regression.gd` (1,855 passed, 0 failed), plus Python unit tests and headless main-scene boot.
- **Pending external validation:** Localhost multiplayer acceptance for `--world complete` (4/7/10 headless and 7-player rendered host) and physical Wi-Fi seven-player playtest remain pending external UDP execution. Do not start Phase 05 until authorized. [Phase 04C commands](tests/README.md#phase-04c-complete-cooperative-loop)
