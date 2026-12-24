# SIGNAL LOST progress

**Current phase:** Phase 04A implementation and socket-independent acceptance passed. Independent-process localhost, graphical multiplayer and physical Wi-Fi acceptance remain pending.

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

The short procedural seven-player and legacy four-player localhost launches each failed before host bind when the sandbox denied socket creation. No clients started and no transport metrics were produced. The prior Phase 03 localhost results remain the existing baseline. Godot MCP statically verified the main scene and Session child. Runtime visual inspections and screenshots remain unavailable through the existing approval path.

- [Blocked procedural run](benchmarks/results/2026-12-24/2d1c621d6fd6341bac0eab04245d4e88d885fd78/procedural-7-5f188b9f588c4c3aa549e7a35806e5cf/result.json)
- [Blocked arena rerun](benchmarks/results/2026-12-24/2d1c621d6fd6341bac0eab04245d4e88d885fd78/arena-4-855e4238ee1645feae1c546f046d5197/result.json)

## Next action

Run the procedural 1/4/7/10 localhost matrix from a terminal with UDP access. Then run the rendered seven-player check and a full-duration seven-player Wi-Fi round with independent controls, collision, timeout, clean reset and host shutdown. Archive each manifest, raw log and the rendered observations separately. Phase 04B remains gated on Phase 04A runtime validation and user authorization. [Exact commands](tests/README.md#phase-04a-procedural-world)
