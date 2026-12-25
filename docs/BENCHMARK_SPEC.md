# SIGNAL LOST benchmark specification

## Hypotheses and targets

A batched full-snapshot baseline should be practical at ten peers. Prediction and interpolation are expected to improve responsiveness and motion quality. Quantization, traffic reduction, and tick-rate changes must earn their complexity in controlled comparisons.

| Target | Acceptance evidence |
| --- | --- |
| 4–10 players | Exercise 4, 7, and 10 total players including host. Complete one seven-player Wi-Fi round and record roster, human/scripted roles, and outcomes. |
| P95 LAN transport RTT below 20 ms | Measure remote peers on documented healthy Wi-Fi. Report per-client values and the worst peer. |
| Combined upload and download below 10 KB/s per remote client | Target under 10,000 B/s of mean bidirectional game traffic per client during a representative Wi-Fi round. Treat game-flow IP bytes as the default measured network scope and state the layer explicitly. |
| Stable 60 FPS on development hardware | Report rendered client and participating host frame distributions, including the share over 16.67 ms and visible stalls. Use P95 frame interval at or below 16.67 ms as an initial operational target, subject to documented display/pacing constraints. |
| No persistent divergence over an eight-minute run | Compare durable state at matching revisions. Report mismatch duration and require convergence after the last recovery window with matching terminal state. Target recovery within two seconds after a healthy link resumes. |

These are experimental acceptance targets. Record misses and unavailable measurements with their evidence and scope.

## Instrumentation

Use monotonic clocks, counters, and buffered output separated from the simulation tick. Prefer bounded logs. Timestamp events at their source and record host tick, peer role, round ID, and scenario phase.

| Metric | Definition and source |
| --- | --- |
| Transport RTT and jitter | Export ENet peer RTT samples if the engine exposes them. Report P50/P95/P99. Define jitter as the P95 absolute difference between successive RTT samples at fixed cadence. If ENet samples are unavailable, report an explicitly labeled application ping RTT proxy and leave transport RTT unavailable. |
| Input-to-authoritative-state latency | On the client clock, time from creating a sampled input to receiving the first authoritative acknowledgment that processed it. Track applied and superseded inputs separately. Include send, tick, and snapshot waits. |
| Application bandwidth and packet rate | Count encoded application payload bytes by direction and logical message. Also count messages per second. Capture directional game-flow packets for actual packet rates and IP-layer bytes, including transport headers, retransmissions, and protocol traffic. Document the capture point and separate any measured link-layer bytes from IP-layer traffic. |
| Loss estimate | Prefer transport counters when exposed. Separately report gaps in application sequence numbers after accounting for known sender skips. Treat gaps as missing updates, which can include late, superseded, or dropped updates. Record impairment settings independently. |
| Server tick and client frames | Report P50/P95/P99 CPU time per authoritative tick and rendered frame intervals. Report max values and deadline misses against configured budgets. Include host rendering contention. |
| Reconciliation | Count positional corrections per minute and report correction magnitude. Track hard snaps separately. Exclude explicit teleports and round resets from movement corrections. |
| State divergence and recovery | Compare digests for layout, task and gate state, player lifecycle, and terminal outcome at the same authoritative revision. Record mismatches, time to convergence, and recovery requests. Track pose prediction error separately. |
| Resources | Sample host and client CPU and resident memory when available. Record tool, units, and cadence. |

## Baseline and workloads

- Freeze the first Phase 03 build with authoritative movement, 60/30/20 Hz tick/input/snapshot settings, full batched snapshots, and server-driven movement presentation. Run a seeded movement and signal-event fixture. Record its limits before gameplay is integrated.
- In Phase 06 freeze a full-game build using the baseline replication mode. Run the same complete gameplay workload on that build and each enabled optimization, with flags where practical. Separate network-only and gameplay-inclusive comparisons.
- Use scripted inputs through the normal peer path. Include lobby and loading traces separately from steady-state rates. Run steady movement, a scripted eight-minute gameplay scenario covering sprint, task activity, pursuit, capture and rescue, maze changes and blackout, then record extraction or timeout. Add a targeted recovery case and a short burst of simultaneous interactions. Log actual event counts and deviations.
- Reuse the map seed, input script, build where practical, entity count, host rendering mode, capture method, device placement, and network profile. Start each run from a clean state. Use a fixed warmup before the timed window. Aim for three comparable trials per configuration, show per-run evidence, and state when time limits repetitions.

| Total players | Environment and purpose |
| --- | --- |
| 1 | Local host only for simulation and frame baseline. Peer RTT and throughput are inapplicable. |
| 4 | Localhost regression plus real Wi-Fi minimum-roster run. |
| 7 | Localhost load and recovery plus seven simultaneous players on Wi-Fi for a full round. |
| 10 | Localhost capacity plus real Wi-Fi capacity where devices allow. Record device count and any scripted peers. Use extra localhost or wired LAN evidence separately if Wi-Fi capacity remains unverified. |

On supported infrastructure, test the seven-peer case with a bounded delay/jitter/loss profile and a temporary stall, then verify convergence. Record the exact profile, direction, duration, and tool. Leave the case explicitly unverified if impairment cannot be controlled. Localhost measures application and process contention and does not represent Wi-Fi contention, radio retries, or wireless RTT. Multiple client processes on one Wi-Fi device also share that device's radio.

## Raw results and reporting

Use `benchmarks/results/<utc-date>/<build-id>/<scenario>-<peers>-<run-id>/`. Store a manifest with build or Git ID, engine and OS, host/client hardware and roles, network topology, capture interface, Wi-Fi conditions, scenario and seed, frequencies and tuning, profiling overhead, timestamps, and durations. Keep per-peer time series, event logs, and capture-derived summaries alongside analysis. Keep raw captures locally where collection is permitted and document how to reproduce summaries. Preserve failures and deviations. Report sample sizes, percentile method, environment, deltas against matched baseline runs, and unresolved gaps.

Phase 02 introduces [the result schema](../benchmarks/result.schema.json) and the raw-log retention and percentile rules in [the harness guide](../tests/README.md). The functional smoke run leaves gameplay metrics null. Synthetic known-value fixtures provide no measured performance evidence.

## Phase 03 arena workload

The Phase 03 fixture exercises the production scene through normal admission, a reliable start, sustained full snapshots, and reliable roster changes on disconnect. It uses a fixed seed, an initial idle interval and sprint toward walls, then timed direction and sprint changes with periodic pauses. The separate idle variant keeps every actor stationary. Workload timers and warm-up are expressed in authoritative ticks. Each peer also records the actual monotonic measurement window. The host freezes movement after measurement and continues sending snapshots while peers record raw snapshots. The runner compares actor identities and positions at shared authoritative ticks with a 0.001 px tolerance, then checks client removal and host shutdown outside the measurement window.

Default measurements use a 5 s warm-up, 40 s measurement, three trials, 60/30/20 Hz, and headless localhost processes. The runner emits a per-trial comparison and retains the exact configuration, Git revision and dirty status, raw per-peer JSON, process logs and aggregated results. An optional rendered host draws the arena and reports frame intervals. Headless frames are null. Each client reports its own traffic and RTT separately. The host entry reports traffic aggregated over its clients. Tick timing includes movement and snapshot creation/queueing, excluding Godot's external network polling. Application bytes count protocol payloads only. ENet counters are transport bytes and UDP packets, and wire bytes remain null without a capture. Loss is an ENet reliable-packet statistic. Prediction and correction metrics remain null.

Optimize later against this workload using the same configuration and timing. Quantization could shrink actor entries at the cost of precision. Deltas could reduce repeat state but need loss-safe baselines. Lower snapshot rates could cut packet traffic at the cost of state age. Interest filters may reduce fanout while adding bookkeeping and visibility rules. These are hypotheses. The arena fixture provides no evidence about a complete gameplay round or physical Wi-Fi.

See [test commands](../tests/README.md#phase-03-arena) for regression, runtime, and benchmark reproduction.

### Verified Phase 03 baseline

The [localhost baseline report](reports/phase-03/PHASE_03_BASELINE.md) freezes revision `f695f43dccd33304ac7d45f4106280970e417862` with clean-tree manifests. All three 40-second trials at each of 1, 4, 7 and 10 players passed the applicable checks. The separate three-second sanity run is excluded. Every trial matched at 20 shared authoritative checkpoint ticks, with 0 px position difference. The 4-, 7- and 10-player mean per-client ENet rates were 2,797.1, 3,756.8 and 4,717.6 B/s. Preserve the clean baseline checkout, raw run directories and exact workload configuration for future matched comparisons. Graphical multiplayer, physical Wi-Fi, wire traffic, gameplay input latency and full-round performance remain unverified.

## Phase 04A procedural workload

Use `tools/arena_bench.py --world procedural` to opt into the generated laboratory. The default runner still selects the Phase 03 arena. The procedural workload uses the same scripted directions, metric definitions and matched-tick comparisons. It checks the seed-specific digest on every peer for both rounds, and verifies accelerated countdown and expiry, clean lobby reset, second-round activation, active-round client removal and host shutdown. The first round uses a 600 ms countdown and an active window of warm-up plus measurement plus four seconds. The second uses the same countdown and the standard active duration. Measurement starts after world verification and excludes initialization, restart and planned departures.

Report procedural results independently of the frozen arena baseline. The accelerated run verifies lifecycle and convergence on localhost. A separate full-duration, rendered Wi-Fi run remains necessary to evaluate the target topology and duration. See the [Phase 04A test commands](../tests/README.md#phase-04a-procedural-world).


### Verified Phase 04A localhost runtime

Functional localhost acceptance is closed on clean revision `c785d91fc622791d07088718ca82b11440ddbea1`. The four headless procedural runs, separate seven-player X11 host run and four-player arena regression passed all applicable functional checks. Single three-second trials provide runtime smoke evidence and short-window telemetry. The report records the rendered frame target miss and the observed snapshot and input rate shortfalls. Independent manual graphical multiplayer, physical Wi-Fi and sustained performance validation remain outstanding. [Phase 04A audit](reports/phase-04/PHASE_04A_LOCALHOST.md)

## Phase 04B hunter workload

The opt-in `--world hunter` runs the v3 session with actual sight acquisition, pursuit, capture and held rescue input. It stages the host and rescuer on validated floor cells on the generated map for a reproducible encounter, shortens the test-only hold to 900 ms, and verifies interrupted and completed holds. It compares the hunter pose and durable player ledger at matched authoritative snapshot ticks in addition to normal actor convergence, clock expiry, restart and disconnects. The initial world digest still covers the original map and spawn candidates. Stable play pacing and normal spawn-to-encounter timing require independent playtests.

Use the per-peer hunter samples for simulation, sight, decisions, path work, field rebuilds, replans, transitions and snapshot application bytes. Count the 12-byte trailer once per recipient per snapshot. Report ENet traffic independently and leave wire-level traffic unavailable without a capture. The existing v1 arena and v2 procedural invocations remain independent controls. [Phase 04B commands](../tests/README.md#phase-04b-hunter)

## Phase 04C complete workload

Use `tools/arena_bench.py --world complete` to run the opt-in protocol v4 complete-game workload (`complete-bench`). It preserves all three legacy workloads (`arena`, `procedural`, `hunter`). It records shortened test-only schedules in `config.json`, stages actors near station pads without injecting completion/rescue/escape state, drives real held `E`/`F` input and movement, and exports per-kind `complete` event counts/bytes, recovery requests, door attempts/rejections, validation µs, ack delays, and map revision agreement alongside existing hunter and ENet metrics. [Phase 04C commands](../tests/README.md#phase-04c-complete-cooperative-loop)

### Verified Phase 04C localhost acceptance

Six external runs on `a158e2c6c9e4e79e927bc3a379b348905a307730` (dirty worktree with Phase 04C.1/04C.2 fixes) passed all 7 checks with 45/45 clean exits, `20` matching checkpoints, `0.0 px` max error, `PARTIAL_ESCAPE`, `map_revision: 2`, and `recovery_requests: 0`. Peak client ENet rates: `3,307.5 B/s` (4p headless), `4,291.2 B/s` (7p headless), `4,290.6 B/s` (7p X11 host), and `5,286.1 B/s` (10p headless). X11 host frame P95 was `17.080 ms` (max `20.657 ms`). Physical Wi-Fi, independent manual multiplayer, and combined capture+rescue in `complete-bench` remain open. [Phase 04C acceptance audit](reports/phase-04/PHASE_04C_ACCEPTANCE.md)

## Rendered-host presentation modes (added Phase 05)

- `--render-host` draws the laboratory and effects with no HUD or audio.
- `--render-host --full-presentation` also runs the production HUD and spatial audio on the host. Report it separately; record the `PRESENTATION` line from `peer-0.stdout`.
- Keep the rendered window visible for the whole run. A hidden window can throttle to about 1 FPS under vsync, which invalidates the trial.

## Multi-environment evaluation (run in Phase 05E.5)

Retain the existing Facility workloads and CLI defaults. Add an explicit environment input for opt-in complete-mode evaluations and record stable ID, generator version, exact map config, seed, per-round base/descriptor digests, final revision/digest and presentation quality in the manifest. Confirm the same committed environment and digests on all peers. Keep a 4/7/10 matrix per released profile, with rendered and full-presentation comparisons at matched profile, seed, viewport and settings. Report initialization serialization bytes separately from active application, ENet and wire traffic. The 05E.1 runner is unchanged; its four-player Facility smoke is functional evidence only. [Initialization measurements](reports/phase-05/PHASE_05E_ARCHITECTURE.md)

Phase 05E.5: `python3 tools/acceptance_matrix.py` runs 4/7/10 headless plus 7-player full presentation for each environment through `arena_bench.py --environment {0,1,2}` and writes a manifest with CPU and RSS samples. Keep windows visible and do not interact with them. The two v1 Bunker 10-player trials ended early and remain failed 30-second trials. [Phase 05E acceptance](reports/phase-05/PHASE_05E_ACCEPTANCE.md)

## Phase 06A diagnostic and complete v2 workload

Use `--world complete --defer-extraction` for the separately labeled `complete-mixed-deferred-extraction-v2` fixture. It drives objectives, unlock, movement to the gate, the hunter and hazards as before. Each peer begins exit holds after it publishes its measurement and convergence samples. Participants can wait in exit range and a defeat or wall-clock deadline can still end a trial early. Keep recording event mix, movement, elapsed wall time and outcome. Compare only runs with the same workload version. The default complete v1 and the arena, procedural and hunter fixtures are preserved.

Measure both nominal simulation duration and actual wall time. A run can pass synchronization and lifecycle yet fail rate comparability when the host cannot advance its simulation on schedule. Record frame gaps, physics steps per wall second, process iterations as a poll proxy and compositor visibility and VSync state. Record input RPC attempts, arrivals, accepted sequences, first simulation applications and first exact observed acknowledgments separately. Use same-process monotonic clocks for each elapsed leg. Keep pre-RPC gaps and rejected or superseded messages distinct from measured UDP loss. Label any estimate based on ENet datagram counts as an estimate.

Use exact commands and the raw manifest in the diagnostic for reproduction. Start optimization comparisons from a fixed engine, stock packet format and trace-free v2 baseline. Repeat any condition affected by display stalls or competing system activity. Physical Wi-Fi and game-flow IP capture remain separate acceptance gates. [Phase 06A diagnostic](reports/phase-06/PHASE_06A_NETWORK_DIAGNOSTIC.md)

## Post-fix baseline (Phase 06B)

Compare optimizations only with complete v2 results taken after the ENet initialization fix, listed in [the Phase 06B report](reports/phase-06/PHASE_06B_STABILITY_REPORT.md). Report input delivery (accepted over submitted) with every bandwidth figure and reject a saving that comes from dropped or delayed traffic. Rendered hosts run with VSync off by default; `SIGNAL_HOST_VSYNC=on` reproduces the old behaviour for controls.

## Wire configurations (Phase 06C)

`arena_bench.py` now measures the production wire by default. Pass `--reference` for the protocol 4 behaviour used up to Phase 06B, and `--compact-snapshots` for the experimental format. Report input delivery, datagram rate and guest change-ack latency (`change_ack_ms`, guest clock only) with every bandwidth figure. [Results](reports/phase-06/PHASE_06C_NETWORK_EFFICIENCY_REPORT.md)

## Input response metric (Phase 06D)

`change_ack_ms` treats an acknowledgment as covering every earlier input. Earlier exact-match figures understate the tail and must not be compared with it. `tools/analyze_input_trace.py` splits each sample into host residence and transit without comparing process clocks.

## Phase 06E acceptance matrix

`benchmarks/results/phase-06e/` records 9/9 `facility7` v2 trials (A `4,249.3`, B `2,840.2`, C `1,549.6` B/s mean ENet/client), 3/3 compact scale/rendered trials (`4p` `1,289.5`, `10p` Bunker `1,741.0`, rendered `7p` `1,548.6` B/s, frame P95 `17.092 ms`), and 12/12 userspace loopback UDP fault-proxy trials (`0/1/3/5%`, `burst`, `reorder`). All values are **localhost loopback**, not physical Wi-Fi. See [PHASE_06E_NETWORK_ACCEPTANCE.md](reports/phase-06/PHASE_06E_NETWORK_ACCEPTANCE.md).

## Phase 06F correctness revalidation

`benchmarks/results/phase-06f/` records post-fix revalidation: `facility7` (`4,249.2 / 2,898.9 / 1,549.5` B/s mean ENet/client, `0.0147–0.0151 px` error on v7), `scale` (`1,289.7` at 4p, `1,739.6` at 10p Bunker, `1,549.4` B/s at rendered 7p with `17.197 ms` frame P95), `12/12` post-fix UDP fault trials (`0/1/3/5%`, `burst`, `reorder`), and `4/4` UDP-fault forced door checkpoint recovery trials (`5%` loss & `350 ms` burst on `v5` & `v7`). See [PHASE_06F_CORRECTNESS_CLOSURE.md](reports/phase-06/PHASE_06F_CORRECTNESS_CLOSURE.md).

## Phase 07 physical LAN Wi-Fi procedure & tooling

Normal interactive play now accepts `--reference` (v4), `--compact-snapshots` (v7), `--development`, `--preview-bunker`, `--preview-woods`, and opt-in `--lan-telemetry` in `ui/main.gd`. `tools/phase07_lan_summary.py` aggregates ENet/telemetry JSONs separately from `tshark` UDP `31853` IP-level captures (and never reports IP captures as Wi-Fi link airtime). Physical multi-device trials remain pending in [PHASE_07_LAN_TEST_GUIDE.md](LAN_TEST_GUIDE.md).
