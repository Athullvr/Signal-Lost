# Phase 07A.2 · Single-machine network efficiency and endurance

## Scope and decision

This audit measures the cost of supporting six or seven players while preserving responsive input, authoritative simulation, reliable gameplay events, and convergence. All peers ran on one Linux machine over IPv4 loopback. Localhost is useful for isolating protocol and serialization differences. Real Wi-Fi contention, link retransmissions, airtime, and human play feel require separate device tests. The user stopped the audit after the matched matrix and one full-duration run. The active retry and queued work were stopped. Lossless v5 remains the production default. Compact v7 remains experimental.

## Test setup

- Source baseline `bbdc44a2bd1cf2c224658f450a8a401ae9102515`, with benchmark-only audit changes. Godot `4.7.2.stable.arch_linux.ed1daf0bf`. The exported Linux binary reports `4.7.2.stable.official.ed1daf0bf`.
- One graphical Facility host with the full HUD, lighting and audio, and one headless process per guest. Seed `2026`, 60 Hz simulation, 30 Hz input opportunity, 20 Hz snapshots. The same test host and viewport were used across wire modes. Cases run sequentially to avoid competing renderers or socket workloads.
- The 30-second matched trials use the Phase 06F complete-v2 workload with five seconds of warmup. The scripts stage players at objective pads, drive the real simulation, and defer extraction until after the measurement and convergence check. The additional movement, rescue, and whole-session relay probes were prepared and canceled before execution.
- The full-round fixture begins counting at the transition to Active, caps the authoritative clock at the production eight minutes, and defers extraction until expiry. Guests still experience normal capture and removal from active gameplay. The completed seven-player v7 run used the unprotected fixture. The protected-host retry uses benchmark-only immunity to prevent premature defeat. It did not complete before the stop. Treat the late idle or eliminated cohort as an endurance scenario. Use the matched short trials to compare active gameplay across player counts.
- The Linux ZIP and embedded executable were inspected and the standalone launched graphically. The existing source harness's `--path` was rejected by the export. A retry without it did not emit the readiness marker the harness requires within its timeout. The benchmark results below use the pinned source-project runner. The existing packages were preserved.

## Measurement boundaries

Application bytes cover serialized input, snapshots and control messages before ENet framing and compression. ENet bytes and datagram counts come from the engine transport counters. Host sent plus host received counts each direction once. Client averages are a separate view of the same flows. Neither is added to the other.

Estimated IPv4/UDP overhead is 28 bytes per datagram (20-byte IPv4 header and 8-byte UDP header), assuming no IPv4 options or fragmentation. Add it to ENet bytes for estimated IP traffic. This estimate excludes link-layer overhead. `tshark` was installed, but could not launch `dumpcap` with the available permissions, even after the graphical and UDP launch probe succeeded outside the command sandbox. No system privileges were changed.

Transport RTT comes from ENet's sampled smoothed RTT. Changed-input latency is measured on each guest from submission to observation of a cumulative authoritative acknowledgment. It does not measure input-to-display latency. The ENet reliable-loss ratio is an indicator reported by ENet when available. It is not a count of application events retransmitted. Checkpoint recovery requests are counted separately.

CPU is process CPU time divided by sampled wall time, expressed as a percentage of one logical core. RSS is process resident memory. Headless guests share the host machine and are not a proxy for phone CPU or memory. Resource measurements span observed process lifetime, including brief setup and teardown. Record GPU utilization only when an attributable engine counter is available.

## Matched 30-second comparison

Each row is one valid trial. Guest rates are means per remote client. Player counts include the host.

| Players | Wire | Guest app up / down B/s | Guest ENet up / down B/s | Guest ENet total B/s | Guest datagrams up / down per s | Guest est. IPv4 B/s | Host ENet TX / RX B/s |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 6 | v4 | 602.4 / 2,616.4 | 1,030.0 / 2,917.9 | 3,947.9 | 33.2 / 24.2 | 5,555.4 | 14,588.7 / 5,149.8 |
| 6 | v5 | 233.7 / 2,616.4 | 296.4 / 2,176.8 | 2,473.2 | 15.4 / 24.3 | 3,585.6 | 10,883.9 / 1,482.1 |
| 6 | v7 | 229.9 / 1,056.3 | 289.6 / 1,149.4 | 1,439.0 | 15.2 / 24.3 | 2,545.8 | 5,746.9 / 1,449.0 |
| 7 | v4 | 602.4 / 2,918.2 | 1,029.9 / 3,219.6 | 4,249.5 | 33.2 / 24.3 | 5,858.0 | 19,317.7 / 6,179.6 |
| 7 | v5 | 258.3 / 2,918.2 | 337.7 / 2,473.8 | 2,811.5 | 16.5 / 24.3 | 3,953.0 | 14,842.0 / 2,029.5 |
| 7 | v7 | 255.9 / 1,158.2 | 333.5 / 1,218.3 | 1,551.8 | 16.4 / 24.3 | 2,690.8 | 7,309.4 / 2,004.5 |
| 10 | v4 | 602.3 / 3,885.5 | 1,031.1 / 4,189.1 | 5,220.1 | 33.2 / 24.5 | 6,834.1 | 37,700.7 / 9,279.3 |
| 10 | v5 | 303.4 / 3,885.5 | 399.3 / 3,229.8 | 3,629.1 | 18.7 / 24.5 | 4,838.1 | 29,067.0 / 3,595.3 |
| 10 | v7 | 298.8 / 1,525.4 | 390.0 / 1,499.6 | 1,889.5 | 18.4 / 24.5 | 3,090.3 | 13,495.3 / 3,514.0 |

At six players, v5 reduced combined ENet by **37.4%** versus v4. v7 reduced it by **63.6%** versus v4 and **41.8%** versus v5. At seven players, the reductions were **33.8%**, **63.5%**, and **44.8%**, respectively. The 10-player Facility check reached **1,889.5 ENet B/s** per guest in v7. Its estimated IPv4 layer was **3,090.3 B/s** per guest.

Phase 06F seven-player ENet means were **4,249.2 / 2,898.9 / 1,549.5 B/s** for v4/v5/v7. This audit's rendered v4 and v7 reproduced those levels closely. v5 was about 3.0% lower in this single rendered trial. Its packet rate and workload timing differ, so this result supports the historical baseline within the tested variation.

The six-player trials agreed on *Time Expired*. The seven- and ten-player trials agreed on *Partial Escape*. All nine passed roster, digest, state convergence, lobby reset, restart, and the planned disconnect checks. There were zero unexpected disconnects and zero recovery requests in the valid sampling windows. The host accepted essentially as many guest input RPCs as guests submitted. Small ratios above 100% reflect separate peer window boundaries. The reliable-loss indication over all sampled sockets peaked at approximately 0.15% in these short runs. Exact retransmission counts were unavailable.

## Failed trials and follow-up

| Attempt | Result and treatment |
| --- | --- |
| Exported six-player pilot | The release template rejected the source runner's path override. With the override omitted, the harness timed out on the host readiness marker. Neither attempt supplied performance data. |
| Initial endurance configuration | The short workload adds 28 seconds of grace to the requested measurement. A 480-second request produced a 508-second phase, above the 480-second round limit. All four attempts timed out before active spawning. The audit uses a benchmark-only expiry path to remove that invalid grace period. |
| Unprotected six-player endurance, v5 and v7 | Both reached *Defeat* at about 77.9 seconds. Those windows are excluded from the full-round comparison. |
| Unprotected seven-player endurance, v5 | All guests reported host departure roughly 204 seconds in. The host log ended with presentation teardown, without an authoritative outcome or a recorded initiating reason. Teardown ordering does not prove whether a window event, process exit, or a transport failure initiated it. The unprotected seven-player v7 trial completed independently. |

The unexpected seven-player interruption resembles the unresolved symptom logged in Phase 06A. A targeted follow-up would record host window-close requests, explicit quit calls, session state and disconnect reasons on a shared local timeline, and preserve the process exit disposition before stopping the other peers. Reproduce on the unchanged build and verify normal host shutdown separately before proposing a production fix. [Phase 06A incident notes](../phase-06/PHASE_06A_NETWORK_DIAGNOSTIC.md).

## Endurance result at stop

| Players | Wire | Active seconds | Guest ENet up / down B/s | Guest datagrams up / down per s | Host ENet TX / RX B/s | Host ENet bytes | Host app bytes | Host datagrams | Est. host IPv4 bytes |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 7 | v7 | 480.016 | 262.1 / 1,196.5 | 13.8 / 23.8 | 7,181.5 / 1,571.7 | 4,201,651 | 3,849,268 | 108,430 | 7,237,691 |

Seven-player v7 completed **480.016 seconds** and all peers agreed on *Time Expired*. Mean combined ENet traffic was **1,458.6 B/s per remote client**. The host counted **4,201,651 ENet bytes** and **108,430 datagrams**, implying **3,036,040 B** in estimated IPv4/UDP headers. These totals cover the active round. Join-to-disconnect totals and actual captured IP traffic remain unavailable. The six-player full-round pair and seven-player v5 full-duration run remain incomplete.

## Latency, correctness and resource use

| Trial | ENet RTT P50/P95/P99 ms | Changed-intent ack P50/P95/P99 ms | Host ticks/s | Tick P95 / P99 ms | Frame P95 / P99 ms | Snapshot delivery | Max position error px |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 6p v4 · 30 s | 23 / 23 / 25 | 66.5 / 83.4 / 116.7 | 60.00 | 0.421 / 1.382 | 17.27 / 17.86 | 99.50% | 0.0000 |
| 6p v5 · 30 s | 19 / 23 / 23 | 66.6 / 83.3 / 116.7 | 60.00 | 0.495 / 1.527 | 17.20 / 18.13 | 98.83% | 0.0000 |
| 6p v7 · 30 s | 23 / 23 / 25 | 66.6 / 67.1 / 116.7 | 60.00 | 0.508 / 1.491 | 17.25 / 18.04 | 99.17% | 0.0000 |
| 7p v4 · 30 s | 23 / 23 / 23 | 66.5 / 83.4 / 116.7 | 60.00 | 0.419 / 0.801 | 17.15 / 17.58 | 99.33% | 0.0000 |
| 7p v5 · 30 s | 23 / 23 / 23 | 66.5 / 66.8 / 83.4 | 60.00 | 0.526 / 0.949 | 17.28 / 17.86 | 99.83% | 0.0000 |
| 7p v7 · 30 s | 19 / 23 / 23 | 66.6 / 66.8 / 83.4 | 60.00 | 0.563 / 1.165 | 17.21 / 17.71 | 99.83% | 0.0186 |
| 10p v4 · 30 s | 23 / 23 / 26 | 33.5 / 66.8 / 83.4 | 60.00 | 0.596 / 1.380 | 17.28 / 17.98 | 99.67% | 0.0000 |
| 10p v5 · 30 s | 23 / 23 / 23 | 33.4 / 66.8 / 133.4 | 60.00 | 0.632 / 1.274 | 17.33 / 17.93 | 99.17% | 0.0000 |
| 10p v7 · 30 s | 23 / 24 / 25 | 33.5 / 67.0 / 116.7 | 60.00 | 0.631 / 1.273 | 17.31 / 17.71 | 99.50% | 0.0157 |
| 7p v7 · 480 s | 22 / 23 / 24 | 66.6 / 66.9 / 83.4 | 60.00 | 0.610 / 1.077 | 17.23 / 17.73 | 99.96% | 0.0186 |

The completed endurance run reported zero unexpected disconnects or recovery requests and passed shortcut acknowledgment, convergence, lobby reset, and restart. Phase 06F retains the forced-checkpoint recovery evidence. This audit did not force recovery.

| Trial | Host / mean guest CPU % of a core | Host peak / mean guest peak RSS MiB | Host / mean guest RSS change after 15 s MiB | Host DRM render engine % |
| --- | ---: | ---: | ---: | ---: |
| 6p v4 · 30 s | 11.7 / 1.0 | 222.7 / 143.3 | 0.2 / 0.1 | 14.7 |
| 6p v5 · 30 s | 12.4 / 1.0 | 215.1 / 143.5 | 0.6 / 0.1 | 11.3 |
| 6p v7 · 30 s | 11.9 / 1.1 | 214.8 / 143.5 | 0.5 / 0.1 | 13.3 |
| 7p v4 · 30 s | 11.3 / 1.1 | 214.4 / 143.4 | 0.9 / 0.1 | 15.0 |
| 7p v5 · 30 s | 12.2 / 1.1 | 215.0 / 143.7 | 0.6 / 0.1 | 11.6 |
| 7p v7 · 30 s | 12.7 / 1.0 | 215.4 / 143.6 | 0.7 / 0.1 | 11.4 |
| 10p v4 · 30 s | 13.1 / 1.2 | 214.5 / 143.5 | 1.3 / 0.1 | 10.2 |
| 10p v5 · 30 s | 12.6 / 1.1 | 214.9 / 143.6 | 1.0 / 0.1 | 10.7 |
| 10p v7 · 30 s | 12.4 / 1.1 | 216.2 / 144.0 | 2.3 / 0.2 | 11.4 |
| 7p v7 · 480 s | 11.7 / 1.1 | 224.3 / 143.2 | 10.2 / 0.0 | Unavailable |

The completed endurance host added about 10.2 MiB of RSS after the first 15 seconds, including renderer and telemetry allocations. GPU values for the short trials are process-attributed Intel DRM render-engine time. The full-duration run lacked a comparable GPU sample.

## Traffic behavior and remaining opportunities

Guests sent about 30 input RPCs/s under v4, 11.6–15.1 under v5, and 11.4–14.8 under v7 in the matched matrix. The v7 endurance window averaged 10.23 RPCs/s per guest, consistent with unchanged-input suppression during quiet periods. Snapshots accounted for 94.7–98.8% of host application upload in the matched trials. At seven players, both v5 and v7 sent about 24.3 downlink datagrams/s per guest. Compact v7 reduced payload size while leaving much of the header burden intact. A future controlled experiment could evaluate lower packet frequency during static periods while measuring state age and input acknowledgment tails.

The matched raw interval logs cover observed idle, movement, simultaneous intent, pursuit, shortcut, captures, and post-measurement extraction intervals. These bins overlap. Dedicated sprint, objective-onset, and completed-rescue comparisons remain unavailable. No production behavior or protocol defaults changed.

## Reproduction

From the project root with the pinned Godot build, a visible desktop session and unprivileged local UDP access:

```sh
test -z "$(rg McpBridge project.godot)"
python tools/phase07a2_audit.py matched --engine /usr/bin/godot --source-project --port 33100
python tools/phase07a2_audit.py endurance --engine /usr/bin/godot --source-project --players 6 --port 33120
python tools/phase07a2_audit.py endurance --engine /usr/bin/godot --source-project --players 7 --natural-endurance --port 33130
python tools/phase07a2_audit.py behavior --engine /usr/bin/godot --source-project --port 33140
python tools/phase07a2_audit.py rescue --engine /usr/bin/godot --source-project --port 33150
python tools/phase07a2_audit.py proxy --engine /usr/bin/godot --source-project --port 33160
```

The runner prints each manifest path and records raw peer telemetry, logs, configuration, and procfs samples under ignored `benchmarks/results/`. Pass the chosen manifest paths to `python tools/phase07a2_summary.py` to regenerate aggregate metrics. Keep failed attempts in their original directories.

With an account already authorized to capture on loopback, run this in a separate terminal before launching the matched matrix. Use the matching port range for a different group. Stop it after the matrix completes.

```sh
mkdir -p benchmarks/results/phase-07a2
tshark -n -i lo -f 'udp portrange 33100-33108' \
  -w benchmarks/results/phase-07a2/matched-loopback.pcapng
```

Extract packet-level lengths and directions:

```sh
tshark -n -r benchmarks/results/phase-07a2/matched-loopback.pcapng \
  -Y 'ip && udp' -T fields -e frame.time_epoch -e udp.srcport -e udp.dstport \
  -e ip.len -e ip.hdr_len -e udp.length
```

For each trial, group datagrams by its host port with destination as uplink and source as downlink. Count the captured record once. `ip.len` is the IP datagram measurement. `ip.hdr_len + 8` is the IPv4/UDP header contribution. Avoid counting the same traffic on multiple interfaces. This captures localhost traffic only.

[Phase 06F evidence](../phase-06/PHASE_06F_CORRECTNESS_CLOSURE.md) · [Phase 07B remote guide](../../REMOTE_MULTIPLAYER_TAILSCALE.md) · [Phase 07C Wi-Fi guide](../../LAN_TEST_GUIDE.md).
