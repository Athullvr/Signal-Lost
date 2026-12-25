# Phase 04B hunter implementation and validation

The localhost functional matrix passed at four, seven and ten total headless players and on a separate seven-player rendered-host retry. Godot `4.7.2.stable.arch_linux.ed1daf0bf` exercised separate processes with one-second warm-up and three-second measurement. Each successful trial used a working-tree build based on `8e37f112eae6575b5e495387f269853f86fca246`; the manifests record dirty worktree status for the harness changes. These are functional sanity runs with preliminary timing observations.

## Implementation and design details

- Added `gameplay/hunter_navigation.gd` for cached four-neighbor BFS, center waypoints, supercover sight and explicit invalidation. `gameplay/hunter_round.gd` owns the six modes, sensory records, captive ledger, rescue holds and clocks. `gameplay/maze.gd` shares a speed-parameterized collision step.
- Updated `networking/session.gd`, `networking/protocol.gd` and `networking/telemetry.gd` for v3 setup, lifecycle and recovery, timing and transport accounting. The snapshot adds exactly 12 application bytes per recipient; the interaction bit reuses the sprint flags word. Input sequencing survives teleports while previous held inputs are cleared.
- Updated `ui/main.gd`, `ui/arena_view.gd` and `project.godot` with a directional placeholder, capture markers and timers, nearby hold-E prompt and round status. The host applies the final LOS and distance check.
- Added `tests/hunter_regression.gd` and extended `tests/arena_workload.gd` and `tools/arena_bench.py` with only the opt-in hunter scenario. Documentation changes are in `ARCHITECTURE.md`, `BENCHMARK_SPEC.md`, `PROGRESS.md`, `tests/README.md` and this report.

The v3 switch is opt-in on the session object and enabled by the normal menu or hunter workload. The historical version constant remains v2 for the procedural fixture. A reliable change includes affected rows, authoritative teleport coordinates and the current compact hold set instead of a hold delta. Full recovery also includes authoritative player coordinates so it can repair a missed teleport. The visual projection uses receipt-relative deadlines. It can differ slightly between clients.

Patrol samples reachable floor instead of relying on room classification. It avoids recently used destinations and excludes start cells during grace. Search candidates come from a local three-step graph neighborhood of the last sensed cell. Holding placement prefers reachable hiding candidates and falls back to other reachable floor with an approach. The shared hunter distance field verifies connectivity to every current active player. Occupied captive sites and nearby sanctuary are recomputed when the captive set changes. The navigation rebuild counter covers the regular hunter-origin field; sanctuary rebuild and placement cost is included in total simulation time. Captive rescue expiry, all-captured defeat, disconnects and deadline ties have deterministic coverage. The short network scenario exercises round timeout rather than waiting for the full 45-second captive deadline.

## Test evidence

- **Offline:** 46 hunter assertions, 1,855 procedural assertions, 28 arena assertions and nine Python tests passed. The hunter suite also stepped 1,200 ticks at each of 4, 7 and 10 players on seed 2026, with walkable hunter poses and 37, 39 and 42 cached hunter-origin field builds respectively. Observed offline hunter P95/P99 by count was 12/313, 13/459 and 20/618 µs. The test drove controlled ticks and inputs without measuring ENet or rendering.
- **Localhost:** Each headless hunter run observed host capture at durable sequence 1, interrupted remote rescue at 3 and successful remote rescue at 5. Each matched at 20 shared ticks through tick 300, with 0 px player position error. The hunter pose and durable watermark/ledger matched within the harness tolerance of 0.001 px for poses. All three also passed round expiry, second-round start, client departure and host shutdown.

| Players | Host tick P95/P99 ms | Hunter P95/P99 µs | Path P99 µs | Sight / decision max µs | Field rebuilds / replans | Added host snapshot bytes | Peak client ENet B/s |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 4 | 0.310 / 0.467 | 63 / 343 | 315 | 1 / 7 | 5 / 0 | 2,160 | 3,298 |
| 7 | 0.411 / 0.751 | 71 / 473 | 447 | 1 / 6 | 6 / 0 | 4,320 | 4,259 |
| 10 | 0.415 / 0.945 | 82 / 706 | 665 | 1 / 7 | 6 / 0 | 6,480 | 5,213 |

Host tick samples contain 180 observations per run. Added bytes are measured application trailer counts, equivalent to about 240 B/s per recipient during these windows. ENet traffic includes the rest of the application and transport overhead. Window timing starts after the first capture and mostly covers the hold and recovery. Zero replans within these windows leaves pursuit replanning frequency for a longer run. Wire traffic, sustained performance, gameplay latency and physical Wi-Fi remain unavailable.

## Legacy and rendered checks

Both four-player loopback smoke runs passed, covering the original arena and procedural workloads. The first rendered seven-player hunter run passed admission, capture, interrupted hold, rescue, instrumentation and 20 shared convergence ticks. The host connection closed before the runner observed round expiry, so that attempt failed the lifecycle check. Its host frame P95 was 16.974 ms and tick P95/P99 was 0.321/0.716 ms. The engine reported GLX DRI3 and NVIDIA driver initialization messages; the logs do not establish the cause of the early host disconnect.

The standalone rendered retry passed expiry, restart and clean disconnects with seven clean exits. It had one checkpoint shared by all peers at tick 288. Five clients each matched 20 host checkpoints, and the sixth matched one. All observed matches agreed. The sixth client accepted only two movement snapshots during the measurement window, versus 59 on each other client. The host accepted 292 remote inputs against 546 application sends recorded by the clients. The cause and sustained delivery remain unassessed. Host frame P95 was 16.990 ms, above the provisional 16.67 ms target. Host tick P95/P99 was 0.336/0.709 ms, hunter P95/P99 was 66/492 µs, and peak client ENet traffic was 4,336 B/s. The retry used a dirty-tree build based on `eb7f985561db5aa44fad7e2c3758a472f1e607bd`.

## Raw evidence

- [4-player hunter](../../../benchmarks/results/2026-12-24/8e37f112eae6575b5e495387f269853f86fca246/hunter-4-e63857b9c1eb42e397878362f53b1a29/result.json)
- [7-player hunter](../../../benchmarks/results/2026-12-24/8e37f112eae6575b5e495387f269853f86fca246/hunter-7-6369685914e74c8d942239ac5c1959dc/result.json)
- [10-player hunter](../../../benchmarks/results/2026-12-24/8e37f112eae6575b5e495387f269853f86fca246/hunter-10-a92f4bf7715c4dc6bbd34d3c87a28a37/result.json)
- [Sandbox bind failure](../../../benchmarks/results/2026-12-24/8e37f112eae6575b5e495387f269853f86fca246/hunter-4-7ec286aaf380420a8621d39dec6c3928/result.json)
- [Initial loopback failure](../../../benchmarks/results/2026-12-24/8e37f112eae6575b5e495387f269853f86fca246/hunter-4-37234942bb73475fb092d3d3deba3f96/result.json). The script missed its rescue before round expiry. The corrected fixture stages the rescuer near an approach and tolerates snapshot-granularity movement near waypoints.

- [4-player arena replay](../../../benchmarks/results/2026-12-24/8e37f112eae6575b5e495387f269853f86fca246/arena-4-54b7b6e1588e4745980a7f643cc22102/result.json)
- [4-player procedural replay](../../../benchmarks/results/2026-12-24/8e37f112eae6575b5e495387f269853f86fca246/procedural-4-450f4f74fb764455a329a7f560369dac/result.json)
- [First rendered seven-player attempt](../../../benchmarks/results/2026-12-24/8e37f112eae6575b5e495387f269853f86fca246/hunter-7-c709ec613dde4626beb14a309cb1c357/result.json)

- [Successful rendered seven-player retry](../../../benchmarks/results/2026-12-24/eb7f985561db5aa44fad7e2c3758a472f1e607bd/hunter-7-2d71d03e285843ea9436f32669f5f3b1/result.json)

[Reproduction commands and manual controls](../../../tests/README.md#phase-04b-hunter)
