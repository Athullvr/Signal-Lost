# Phase 06E · Network acceptance and architecture freeze

## Scope and provenance

Signal Lost is an offline, host-authoritative LAN game. The optimization constraint is the lowest measured practical network load consistent with stable, responsive gameplay. Seven players are the primary comparison, with 4- and 10-player checks. The 2 KB/s figure is experimental and has meaning only with a stated measurement layer.

The work began with a clean `phase-05e-environments` checkout at `f5079aa75cb61ad2239222fdb3bd1e4c6eef4fc9`, Godot `4.7.2.stable.arch_linux.ed1daf0bf`. Local `master` was `4b7d0de`. Clone push guards were absent. Existing Phase 05E and Phase 06 evidence remain in place. The measured topology is localhost. See [raw Phase 06E index](benchmarks/results/phase-06e/manifest.json).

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
