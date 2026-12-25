# Phase 06E · Network acceptance and architecture freeze

## Scope and provenance

Signal Lost is an offline, host-authoritative LAN game. The optimization constraint is the lowest measured practical network load consistent with stable, responsive gameplay. Seven players are the primary comparison, with 4- and 10-player checks. The 2 KB/s figure is experimental and has meaning only with a stated measurement layer.

The work began with a clean `phase-05e-environments` checkout at `f5079aa75cb61ad2239222fdb3bd1e4c6eef4fc9`, Godot `4.7.2.stable.arch_linux.ed1daf0bf`. Local `master` was `4b7d0de`. Clone push guards were absent. Existing Phase 05E and Phase 06 evidence remain in place. The measured topology is localhost. See [raw Phase 06E index](../../../benchmarks/results/phase-06e/manifest.json).

## Frozen architecture

| Part | Configuration |
|---|---|
| Topology and authority | One participating authoritative listen server over ENet/UDP. Direct IP, one connection per guest, no peer relay or internet service. The host owns collision, simulation and durable game state. |
| Scheduling | Live 60 Hz fixed simulation, 30 Hz input opportunity and 20 Hz snapshots. ENet service follows Godot's main-loop poll. The 60 FPS cap remains. With background stability enabled, the rendered host and an unfocused guest disable VSync; the menu and focused guests restore the normal mode. |
| Channels | Channel 1 unreliable ordered input, channel 2 unreliable ordered replaceable poses, channel 3 reliable admission, phase, durable gameplay, topology and recovery. Server uses the corrected channel initialization and an explicit five-channel ENet limit. |
| Input | 20-byte round-stamped intent with sequence, axes and flags. Changed intent is sent at the next 30 Hz opportunity and repeated twice. Otherwise refresh at 10 Hz. Host uses the latest eligible intent and neutralizes after 250 ms of simulation ticks. |
| Replication | Full authoritative poses include acknowledgment watermarks and hunter position. Client renders remote interpolation and locally presents the latest authoritative self pose. Capture, rescue and revision changes can reset interpolation. |
| Initialization | Guests reconstruct the map from generator version, seed and authorized environment/settings, verify canonical digest and objective descriptor, acknowledge the result, and wait for the host to start. Facility is the production map. Bunker and Woods remain development previews. |
| Recovery | Full pose snapshots independently recover ordinary holes. Durable state uses round/sequence checks, a gap timer of 250 ms, a rate-limited reliable recovery request and validated checkpoint. Door commits use revision and digest acknowledgments, a checkpoint resend after 2 s, and a 5 s failure deadline. |
| Compatibility | Complete reference mode v4 is available with `--reference`. The Phase 06D default uses range coding plus suppression on v5. Optional compact modes are v6 without compression and v7 with compression. Matching settings are required on both peers. A compressed versus uncompressed mismatch can time out before an explicit version rejection reaches the guest. Historical arena/procedural/hunter modes retain v1/v2/v3. |

At seven players, a full v5 pose is 144 application bytes. Compact is 56 bytes, full replacement state with a 14-byte header and 6-byte actor records in shared roster order. u16 coordinates use 1/32-pixel resolution with wall-contact rounding. Compact reconstructs ordinary pose payloads and uses the same validation. The round, roster, acknowledgment and durable-watermark short fields are bounded by their session assumptions. There is no delta baseline, prediction or rollback.

## Corrected latency accounting

`change_ack_ms` is submission to first applied snapshot cumulatively acknowledging that input, measured entirely on the guest's monotonic clock. The fixture's change flag includes movement, sprint, interact and lamp intent. It is not a pure direction-change or displayed-frame metric. The opt-in sequence trace separately labels actual direction changes. Transport RTT is ENet's reliable-ACK statistic and is reported independently.

The Phase 06D runtime telemetry fixed exact-ack censoring, but its report used a second filter in `tools/analyze_input_trace.py`. That analyzer omitted guest observations if there was no exact host trace row. The host trace stores only one applied sequence per actor for a send interval, so that join can exclude earlier legitimately covered changes. Re-reading the preserved Phase 06D summaries gives a **66.4–66.6 ms median, 83.2–83.4 ms P95 and about 116.7 ms P99** across all cumulative samples, rather than the approximately 33 ms median of the matched subset. For example, the first Phase 06D default trial has 460 observations but only 235 exact host trace matches. The analyzer now reports overall percentiles before separating the matched subset for timing decomposition. A regression ensures a slow unmatched observation is kept.

An expired input or a command from an inactive player can remain unobservable. A cumulative ACK can also cover an overwritten input. A sample therefore demonstrates observation of the authoritative stream through that sequence, not necessarily execution of each command or presentation of its visual effect. End-of-window pending inputs are right-censored by the existing capture boundary. No inter-process clock subtraction is used.

## Experimental method

- A is corrected uncompressed full snapshots with regular 30 Hz input. B is the Phase 06D default with range coding and unchanged-intent suppression. C adds compact snapshots to B.
- The main comparison uses complete v2, Facility, seed 2026, 5 s warmup, 30 s measurement windows and alternating case order. The runner checks common authoritative ticks and per-peer exit status. Rendering, scale, impairment and staged gameplay are listed separately.
- Application bytes count the game payload. ENet counters count transport datagram payload including its framing and Godot RPC overhead. The IPv4 estimate adds 28 B per datagram for UDP and IPv4 headers. Wi-Fi headers, radio retries, and captured IP packets remain unavailable. CPU is sampled process CPU relative to one core and memory is sampled RSS.
- The socket relay binds one local UDP proxy port per guest. It forwards actual UDP datagrams between the existing ENet endpoints and applies seeded independent loss in both directions only after the configured warmup. It can also blackhole both directions for 350 ms at the midpoint or delay every 21st downlink datagram by 120 ms. Faults can affect snapshots, input, ACKs and reliable messages. This is deliberate userspace UDP-datagram impairment on loopback. The relay neither decodes gameplay nor labels a given datagram as a snapshot. No shared kernel qdisc was changed.
- The environment driver restores a deliberately invalidated local ledger or shortcut precondition through the real request, checkpoint and digest validation path. Fault insertion lives in the test driver. The round checks capture/rescue, staged position discontinuities, relay, extraction and cleanup. No alternate gameplay rules ship with this driver.

## Executive summary and production decision

**Decision: RETAIN the Phase 06D production default (`lossless`, protocol v5: ENet range-coder compression + unchanged-intent suppression, 2,814–2,879 B/s ENet per client at 7 players).** Keep compact snapshots (`--compact-snapshots`, protocol v7, 1,549–1,551 B/s ENet per client) **opt-in / experimental** and do not enable them by default yet.

Rationale against the acceptance gates:
- **Passed:** 9/9 matched 7-player `facility7` trials (3× A/B/C), 3/3 scale/rendered compact trials (`compact-facility4`, `compact-bunker10`, `compact-rendered7`), 12/12 UDP fault-proxy trials (`0/1/3/5%`, `burst`, `reorder` for both `lossless` and `combined`), and all 14 Godot regression suites + 12/12 Python unit tests.
- **Passed (parity):** Corrected cumulative response latency is **identical** across A, B, and C (P50 `66.3–66.6 ms`, P95 `66.9–83.4 ms`, P99 `83.2–116.9 ms`).
- **Blocker 1 (shared recovery bug, NOT compact-specific):** In `networking/session.gd`, `complete_state` (checkpoint recovery) restores `map_revision` and `map_digest_current` without sending `door_ack` back to the host. When a guest recovers a door revision via checkpoint, the host's `_awaiting_door_ack` times out after 5 s and disconnects the healthy guest. Confirmed in **both** `wire 5` (default) and `wire 7` (compact).
- **Blocker 2 (staged 3-environment compact convergence):** `tools/environment_rounds.gd -- --development --compact-snapshots --no-screenshots --skip-interface` failed `env0 positions converge` (`> 0.045 px` tolerance) on two consecutive runs, halting before Bunker and Woods.

## Final controlled benchmark results (localhost)

### 7-player Facility v2 comparison (`facility7.json`, 3 trials each)

| Variant | Trial | ENet Total (B/s) | Uplink (B/s) | Downlink (B/s) | Est. IP (B/s) | Latency P50 / P95 / P99 (ms) | RTT P95 (ms) | Pos Err (px) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| A (`reference`, v4) | 1 | 4,249.2 | 1,029.8 | 3,219.4 | 5,856.2 | 66.4 / 83.4 / 116.8 | 27.0 | 0.0000 |
| A (`reference`, v4) | 2 | 4,249.1 | 1,029.7 | 3,219.4 | 5,857.5 | 66.4 / 83.2 / 116.7 | 27.0 | 0.0000 |
| A (`reference`, v4) | 3 | 4,249.5 | 1,029.9 | 3,219.6 | 5,857.2 | 66.4 / 66.9 / 83.2 | 25.0 | 0.0000 |
| B (`lossless`, v5 default) | 1 | 2,879.2 | 337.7 | 2,541.5 | 4,019.5 | 66.4 / 67.3 / 116.9 | 29.0 | 0.0000 |
| B (`lossless`, v5 default) | 2 | 2,827.1 | 336.7 | 2,490.5 | 3,966.6 | 66.4 / 67.1 / 116.7 | 25.0 | 0.0000 |
| B (`lossless`, v5 default) | 3 | 2,814.3 | 336.7 | 2,477.6 | 3,954.1 | 66.6 / 67.1 / 116.7 | 25.0 | 0.0000 |
| C (`combined`, v7 compact) | 1 | 1,548.6 | 331.2 | 1,217.5 | 2,685.2 | 66.4 / 83.2 / 116.7 | 26.0 | 0.0147 |
| C (`combined`, v7 compact) | 2 | 1,549.2 | 331.3 | 1,217.9 | 2,685.7 | 66.4 / 83.3 / 116.8 | 25.0 | 0.0147 |
| C (`combined`, v7 compact) | 3 | 1,551.0 | 333.2 | 1,217.8 | 2,688.0 | 66.3 / 67.1 / 116.4 | 28.0 | 0.0146 |

Mean ENet per client: **A = 4,249.3 B/s**, **B = 2,840.2 B/s** (-33.2%), **C = 1,549.6 B/s** (-63.5% vs A, -45.4% vs B). All 9 runs reached `PARTIAL_ESCAPE`, `map_revision: 2`, `0` recovery requests, and `7/7` checks.

### Scale & rendered-host checks with compact snapshots (`phase06e-scale.json`)

| Case | ENet Total (B/s) | Uplink | Downlink | Est. IP (B/s) | Pkt/s | Host Ticks/s | Frame P95 (ms) | Pos Err (px) | Latency P50 / P95 / P99 (ms) | Host CPU / RSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `compact-facility4` | 1,289.5 | 330.5 | 959.0 | 2,418.9 | 40.3 | 60.00 | — | 0.0155 | 66.3 / 66.9 / 116.7 | 2.5% / 141.4 MiB |
| `compact-bunker10` | 1,741.0 | 336.2 | 1,404.9 | 2,885.6 | 40.9 | 60.00 | — | 0.0168 | 66.4 / 67.0 / 83.4 | 2.4% / 140.5 MiB |
| `compact-rendered7` | 1,548.6 | 331.1 | 1,217.5 | 2,685.3 | 40.6 | 59.97 | 17.092 | 0.0147 | 66.5 / 83.3 / 116.7 | 2.7% / 140.7 MiB |

### UDP fault-proxy comparison (`phase06e-faults.json`, 7 players, Facility)

Userspace loopback UDP datagram proxy (`tools/udp_fault_proxy.py`); all 12/12 runs passed with `0` errors and `0` recovery requests.

| Case | ENet Total (B/s) | Est. IP (B/s) | Snap Delivery | Input Delivery | Pos Err (px) | Latency P50 / P95 / P99 (ms) | RTT P95 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `lossless-0` | 3,179.7 | 4,547.6 | 0.971 | 1.017 | 0.0000 | 66.5 / 83.3 / 116.7 | 29.0 |
| `combined-0` | 1,880.7 | 3,230.9 | 0.971 | 1.017 | 0.0147 | 66.5 / 83.1 / 116.7 | 34.0 |
| `lossless-1` (1% loss) | 3,198.3 | 4,565.0 | 0.961 | 1.003 | 0.0000 | 66.5 / 83.5 / 116.8 | 36.0 |
| `combined-1` (1% loss) | 1,887.2 | 3,239.8 | 0.955 | 1.001 | 0.0169 | 66.5 / 83.4 / 116.8 | 33.0 |
| `lossless-3` (3% loss) | 3,191.5 | 4,566.9 | 0.947 | 0.975 | 0.0000 | 66.7 / 83.6 / 116.9 | 39.0 |
| `combined-3` (3% loss) | 1,897.3 | 3,265.4 | 0.938 | 0.976 | 0.0139 | 66.6 / 83.7 / 116.9 | 41.0 |
| `lossless-5` (5% loss) | 3,139.4 | 4,512.8 | 0.919 | 0.955 | 0.0000 | 66.6 / 116.7 / 133.7 | 33.0 |
| `combined-5` (5% loss) | 1,865.7 | 3,214.5 | 0.915 | 0.964 | 0.0158 | 66.7 / 116.6 / 116.8 | 25.0 |
| `lossless-burst` (350 ms) | 3,128.4 | 4,469.3 | 0.933 | 0.999 | 0.0000 | 66.5 / 83.4 / 166.5 | 45.0 |
| `combined-burst` (350 ms) | 1,843.2 | 3,164.0 | 0.933 | 0.999 | 0.0139 | 66.4 / 83.3 / 116.7 | 38.0 |
| `lossless-reorder` (120 ms) | 3,216.8 | 4,595.7 | 0.915 | 1.014 | 0.0000 | 66.6 / 116.6 / 116.8 | 39.0 |
| `combined-reorder` (120 ms) | 1,900.9 | 3,265.3 | 0.934 | 1.017 | 0.0163 | 66.7 / 83.4 / 116.8 | 41.0 |

### One-update-late response investigation (`tools/analyze_input_trace.py`)

Pooled host-matched subset across `facility7.json`:

| Variant | Fast (≤ 60 ms) | Slow (> 60 ms) | Observed after `host_send_tick` |
| --- | --- | --- | --- |
| `reference` (n=1,333) | n=636, total 33.4, apply 16.6, send 0.1, transit 16.5 ms | n=39, total 83.3, apply 16.6, send 2.0, transit 65.1 ms | Fast: 0/636 · Slow: **39/39** |
| `lossless` (n=1,326) | n=633, total 33.4, apply 16.5, send 0.2, transit 16.6 ms | n=32, total 83.4, apply 16.7, send 2.0, transit 64.8 ms | Fast: 0/633 · Slow: **32/32** |
| `combined` (n=1,360) | n=650, total 33.4, apply 16.5, send 0.2, transit 16.6 ms | n=35, total 83.4, apply 16.6, send 2.0, transit 65.0 ms | Fast: 0/650 · Slow: **35/35** |

**Confirmed finding:** Authoritative `apply` time is unchanged (~16.6 ms). **100% of host-matched slow samples (106/106)** were observed **after** `host_send_tick`, with `transit` jumping from ~16.5 ms to ~65.0 ms (+~50 ms, one snapshot interval) and `send` shifting from 0.1–0.2 ms to 2.0 ms. Compact snapshots do not cause or worsen the tail.

### Staged recovery & regression summary

- **Forced ledger recovery (compact):** Passed (`RECOVERY env0 ledger elapsed_ms=1682 revision=1 tick=288`).
- **Forced door recovery:** Failed identically on **both** `wire 5` (default) and `wire 7` (compact) (`FAIL env0 checkpoint also clears pending door acknowledgment`, followed by `DOOR_ACK_TIMEOUT` guest disconnect after 5 s). Root cause confirmed in `networking/session.gd` (`complete_state` omits `door_ack`).
- **Three-environment staged driver (`--compact-snapshots`):** Failed `env0 positions converge` (`> 0.045 px`) twice in a row before reaching Bunker/Woods.
- **Offline regressions at `0a30e49`:** All Godot suites (`actors_landmarks` 14, `arena` 28, `audio` 53, `bunker` 687, `compact` 23, `complete` 1,555, `enet_init` 10, `lighting` 15, `multi_environment` 1,454, `procedural` 1,855, `selection` 34, `wire_efficiency` 23, `woods` 844) and `python3 -m unittest discover -s tests -v` (**12/12**) passed.

## Physical LAN Wi-Fi checklist for Phase 07

1. Use the same exported Godot build and production wire on all devices, with seven simultaneous players including the rendered host. Use multiple physical devices on the intended Wi-Fi. Record OS, hardware, band, AP, positions, power mode, renderer, port, Git/build identity and topology. Verify direct joining through the host's LAN address on the configured UDP port, including with internet access unavailable.
2. Record a full eight-minute Facility round. Move, sprint, perform terminal and relay work, capture and rescue, verify the shortcut digest on all peers, extract, agree on outcomes, return to lobby and restart. Repeat at 4 and 10 where devices allow. Keep preview maps gated unless explicitly running a development build for coverage.
3. Capture the filtered game flow at host/client interfaces where authorized, for example `tcpdump -i <interface> -s 0 -w signal-lost-lan.pcap 'udp and port 31853'`. Record capture scope, IP version and whether both directions are visible. Measure game-flow IP bytes separately from ENet and any radio-level capture.
4. Record application and datagram rates, per-guest ENet RTT P50/P95/P99, cumulative response percentiles, input acceptance, snapshot delivery, recovery and revision agreement. Use independent monotonic intervals. Pair background-host/guest checks and rendered frame timing with human movement feel. Test actual visibility and input-to-visible latency separately.
5. On a dedicated test link, repeat 1/3/5% loss, jitter, a short burst and reordering. Exercise reliable door/checkpoint repair during impairment and verify host and guest departure behavior. Retain failures and raw evidence. A replay that loses durable state, disconnects healthy recovering peers or adds unacceptable lag blocks a production optimization even when ENet bytes drop.

## Reproduction

Run the commands sequentially. Use an available loopback UDP port, a quiet machine and no MCP gameplay session or autoload.

```sh
export EXPERIMENT_DIR=benchmarks/results/phase-06e
python tools/phase06c_experiments.py facility7 7 0 3 reference lossless combined
python tools/analyze_input_trace.py "$EXPERIMENT_DIR/facility7.json"
python tools/phase06e_matrix.py faults
python tools/phase06e_matrix.py scale
godot --path . --script tools/environment_rounds.gd -- --development --compact-snapshots --force-recovery --no-screenshots --skip-interface
godot --headless --path . --script tools/environment_rounds.gd -- --development --compact-snapshots --force-door-recovery --no-screenshots
godot --headless --path . --script tools/environment_rounds.gd -- --development --force-door-recovery --no-screenshots
for suite in tests/*_regression.gd; do godot --headless --path . --script "$suite"; done
python -m unittest discover -s tests -v
```

The raw evidence directory includes the trace overlay and analysis scripts. Apply the overlay only to a disposable archive of `f5079aa`, import the project, and run the normal v2 workload on ports 32815 (B) and 32816 (C). Tracing records input creation and submission, host RPC and application, snapshot creation/submission, reliable state application, and guest snapshot receipt/outcome. It does not change network polling or timestamps across hosts.

## Closeout and later correction

The Phase 06E decision above is the result **before** the corrective change: v7 did not pass the recovery and staged-gameplay gates at that point, so v5 remained the production default. The raw forced-door runs in `benchmarks/results/phase-06e/compact-door.log` and `default-door.log` both reproduce the missing acknowledgment and five-second disconnect. The graphical staged attempt in `compact-rounds.log` records the initial convergence failure. The UDP matrix and scale runs are retained separately and do not erase those failures.

A later, separate Phase 06F change added a door acknowledgment after successful checkpoint application and changed only the staged test driver's convergence wait to require a post-idle snapshot. Its unit, impaired recovery, staged environment, and follow-up benchmark evidence is documented in [PHASE_06F_CORRECTNESS_CLOSURE.md](PHASE_06F_CORRECTNESS_CLOSURE.md) and `benchmarks/results/phase-06f/`. That follow-up marks v7 **eligible for Phase 07 physical Wi-Fi evaluation**, while keeping v5 as the production default. It is not evidence of physical Wi-Fi performance.

The current-tree regression rerun after the later change passed all 17 `tests/*_regression.gd` suites, including `door_recovery_regression.gd`, and all 12 Python tests. Logs are preserved under `benchmarks/results/phase-06e/current-closeout/`. The first attempt without UDP permission failed in `enet_init_regression.gd` with socket `ERR_UNCONFIGURED`; the complete rerun used the approved local socket environment and passed. This distinction is retained so the sandbox failure is not mistaken for a game regression.

At the end of the original Phase 06E experiments the checkout had advanced from the recorded start `f5079aa` to `a20a178`. External automation subsequently advanced both the local branch and `origin/phase-05e-environments` to `ca0d113`, including Phase 07 guide/tooling. This session did not invoke commit or push and did not rewrite history. The separate `benchmarks/results/phase-06e/current-closeout/manifest.json` records the final observed revision and working-tree state. The Phase 07 work and this session's report edit were preserved.
