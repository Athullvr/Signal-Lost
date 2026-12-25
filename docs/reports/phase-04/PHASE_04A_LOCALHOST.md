# Phase 04A localhost runtime acceptance

**Closed as passed for functional localhost acceptance.** The six external runs completed on clean revision `c785d91fc622791d07088718ca82b11440ddbea1` using Godot `4.7.2.stable.arch_linux.ed1daf0bf`. The machine ran Omarchy Linux 7.2.15-4 with an i5-13450HX and 15.3 GiB visible RAM. All players used scripted inputs in separate processes. Each scenario used one trial with one second of warm-up, three measured seconds, seed 2026, and 60/30/20 Hz simulation/input/snapshot settings. The procedural first round used a 600 ms countdown and eight-second active window. The restart used seed 2027 and entered its active phase before the disconnect tests.

## Functional evidence

| Scenario | Admitted and exited cleanly | Map digest agreement | Shared position checkpoints | Latest common tick | Maximum error |
| --- | ---: | --- | ---: | ---: | ---: |
| Procedural 1, headless | 1/1 | Both rounds, host self-check | 20 host checkpoints | 300 | Inapplicable across peers |
| Procedural 4, headless | 4/4 | Both rounds | 20 | 300 | 0 px |
| Procedural 7, headless | 7/7 | Both rounds | 14 | 297 | 0 px |
| Procedural 10, headless | 10/10 | Both rounds | 20 | 300 | 0 px |
| Procedural 7, X11 host | 7/7 | Both rounds | 20 | 300 | 0 px |
| Arena 4, headless | 4/4 | Inapplicable to fixed arena | 20 | 300 | 0 px |

- **Admission and spawn checks passed.** Every peer logged the expected roster size before activation. All raw sample rosters contained the same distinct connection IDs and names, including host ID 1. The activation marker follows the harness checks for the expected actor count, distinct spawn positions and walkable spawn geometry. Procedural clients acknowledge only after applying the host's assignment against the locally generated candidates. The logs preserve those checks through the activation and workload markers. Exact starting coordinates and the transmitted assignment payload are unavailable.
- **Initialization and lifecycle passed.** Every procedural peer logged the same round-one digest at countdown entry, completed the countdown and began the workload, observed expiry, returned to the lobby, and logged a different round-two digest before recording its activation. Regenerating each seed and player-count pair reproduced all ten manifest digest entries, including matching digests across the two seven-player runs. Exact client countdown skew is unavailable.
- **Workload and convergence passed.** Every peer published raw telemetry after the harness checked movement for every actor, valid snapshot positions, and a processed local input acknowledgement. The audit recomputed all common ticks and additionally compared every available host/client checkpoint pair at matching ticks. All 534 pairs had 0 px positional error. An offline Godot replay also checked all 4,585 archived actor positions against their regenerated world or arena collision.
- **Shutdown passed.** The runner requires OS exit code 0 and an expected log marker for each process. All 33 process exits are accounted for by the successful manifest stages and matching exit markers. Across the five multiplayer runs, slot 1 left as planned, the host recorded the correct client ID, every surviving peer observed the reduced roster, and the remaining clients logged host shutdown. The solo manifest marks the two remote disconnect checks `blocked` because it had no remotes. Both checks are inapplicable there.
- **The four-player arena regression passed.** The current revision still runs the original fixed-arena workload, with 20 shared checkpoints and clean departures. The separate [frozen 40-second Phase 03 baseline](../phase-03/PHASE_03_BASELINE.md) remains the performance reference.

## Short-run telemetry

ENet rates use each process's monotonic measurement window. Host totals aggregate all remote connections. The client columns are arithmetic means across clients in the same trial, with each client rate calculated independently. Directional values are upload/download in the named role. Packet counts come from ENet's UDP packet counters.

| Scenario | Host ENet B/s up/down | Mean client ENet B/s up/down | Mean / peak client combined B/s | Host packets up/down | Mean client packets up/down |
| --- | ---: | ---: | ---: | ---: | ---: |
| Procedural 1 | 0 / 0 | Unavailable | Unavailable | 0 / 0 | Unavailable |
| Procedural 4 | 5,927 / 3,072 | 1,026 / 1,979 | 3,005 / 3,016 | 214 / 296 | 98.67 / 71.33 |
| Procedural 7 | 16,649 / 6,134 | 1,022 / 2,775 | 3,797 / 3,961 | 411 / 594 | 99.00 / 68.50 |
| Procedural 10 | 35,063 / 9,207 | 1,023 / 3,896 | 4,919 / 4,921 | 646 / 893 | 99.22 / 71.78 |
| Procedural 7, X11 host | 17,615 / 1,674 | 288 / 2,936 | 3,224 / 3,258 | 430 / 197 | 33.67 / 71.67 |
| Arena 4 | 5,687 / 2,712 | 904 / 1,896 | 2,800 / 2,800 | 214 / 297 | 99.00 / 71.33 |

RTT percentiles are nearest-rank over each role's pooled ENet estimates, with two observations per connection per role. The count shown applies to each side. Host tick timings include movement and snapshot queueing, with network polling outside that timer. Each run produced 180 host tick samples. Host snapshot rate counts transmitted batches. The solo run produced local checkpoints with zero transmitted batches.

| Scenario | Host RTT P50/P95/P99 (ms) | Client RTT P50/P95/P99 (ms) | RTT samples per role | Host / client snapshot Hz | Host tick P50/P95/P99/max (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Procedural 1 | Unavailable | Unavailable | 0 | 0 / unavailable | 0.040 / 0.139 / 0.160 / 0.173 |
| Procedural 4 | 23 / 24 / 24 | 25 / 27 / 27 | 6 | 20.00 / 20.00–20.11 | 0.085 / 0.176 / 0.226 / 0.364 |
| Procedural 7 | 29 / 38 / 38 | 34 / 53 / 53 | 12 | 20.00 / 13.33–20.00 | 0.114 / 0.216 / 0.261 / 0.268 |
| Procedural 10 | 26 / 29 / 29 | 29 / 42 / 42 | 18 | 20.00 / 20.00 | 0.066 / 0.274 / 0.301 / 0.309 |
| Procedural 7, X11 host | 25 / 32 / 32 | 27 / 47 / 47 | 12 | 20.00 / 20.00 | 0.137 / 0.208 / 0.278 / 0.478 |
| Arena 4 | 23 / 31 / 31 | 26 / 36 / 36 | 6 | 20.00 / 20.00 | 0.088 / 0.122 / 0.193 / 0.221 |

Application payload is available separately in the raw samples. For example, the seven-player headless host counted 15,840 B/s up and 3,593 B/s down in application payload, versus the ENet rates above. IP-layer wire bytes, general UDP loss, gameplay input-to-authoritative latency, reconciliation and headless frame intervals are unavailable. The raw RTT samples are under each peer's ENet telemetry even though the top-level RTT field is null.

One client in the headless seven-player run (slot 4, peer `282890246`) accepted 40 snapshots while the host sent 60 batches and each other client recorded 60 snapshots. It also recorded 51 incoming ENet packets, compared with 72 on each other client. Its trace still completed and matched the host at every jointly sampled tick. The logs establish an application update shortfall, with the cause and general packet loss unavailable.

## Seven-player rendered-host run

The X11 host logged Godot's OpenGL 4.6 Compatibility path on Mesa 26.2.5 using Intel UHD Graphics. Its stderr recorded GLX DRI3 and `nvidia-drm` initialization warnings. It completed on the reported Intel renderer, and all six headless clients completed the same workflow. All seven peers shared 20 checkpoints with 0 px error.

The host recorded 180 process-frame intervals. P50 was **16.664 ms**, P95 **16.894 ms**, P99 **17.011 ms**, and maximum **17.217 ms**. **87 of 180 (48.3%)** exceeded 16.67 ms. The observed P95 exceeded the specification's provisional 16.67 ms frame target. Client graphical timing was unavailable.

The host accepted 133 remote input messages (44.33/s aggregate), while clients logged 539 application sends. Per-client ENet upload counts ranged from 18 to 37 packets in the window. The headless seven-player host accepted 539 inputs in its separate trial. All rendered-host workload checks still passed, including movement for every actor, processed input acknowledgement and received snapshot rate. The counters do not establish the cause of the input shortfall or a rendering-related rate effect.

## Outstanding validation

There were no failed functional localhost criteria in the external runs. The rendered frame target miss and both seven-player update-rate shortfalls remain recorded. These single three-second observations cannot establish robust performance, sustained delivery, or the Wi-Fi RTT and throughput targets. Independent manual graphical multiplayer remains outstanding, including simultaneous human controls, visible remote movement and collision. Physical Wi-Fi validation still requires a full eight-minute seven-player round. Phase 04B was outside this audit.

## Raw evidence index

Each manifest sits alongside the exact config, per-peer JSON samples, stdout, stderr and engine logs.

| Scenario | Manifest |
| --- | --- |
| Procedural 1 | [69206585](../../../benchmarks/results/2026-12-24/c785d91fc622791d07088718ca82b11440ddbea1/procedural-1-69206585efb4495a914a009b0150d062/result.json) |
| Procedural 4 | [5d3d2d4d](../../../benchmarks/results/2026-12-24/c785d91fc622791d07088718ca82b11440ddbea1/procedural-4-5d3d2d4d69664ccea99b7369d73fd238/result.json) |
| Procedural 7 | [3a2de999](../../../benchmarks/results/2026-12-24/c785d91fc622791d07088718ca82b11440ddbea1/procedural-7-3a2de99912084a8f8b572cad7f8e5cb0/result.json) |
| Procedural 10 | [324c1fac](../../../benchmarks/results/2026-12-24/c785d91fc622791d07088718ca82b11440ddbea1/procedural-10-324c1fac1ee949e78def40a05adb7558/result.json) |
| Procedural 7, X11 host | [9ef71eed](../../../benchmarks/results/2026-12-24/c785d91fc622791d07088718ca82b11440ddbea1/procedural-7-9ef71eed210f4b55bd9e89b93b0aa34f/result.json) |
| Arena 4 | [36022884](../../../benchmarks/results/2026-12-24/c785d91fc622791d07088718ca82b11440ddbea1/arena-4-3602288475cc4a18a69e60e2dfd73d37/result.json) |
