# Phase 03 localhost arena baseline

**Localhost acceptance passed.** All 12 measured trials completed across 1, 4, 7 and 10 total players. The raw logs and harness checks account for 66 successful process exits. All nine multiplayer trials admitted the expected number of distinct peers, synchronized the roster, started and completed the workload, propagated the planned client departure to every remaining peer, and notified the remaining clients of host shutdown. Each of the three solo trials exited cleanly. Remote disconnect checks were inapplicable in those trials.

Recomputing agreement from the raw authoritative positions found **0 px difference at all 20 shared checkpoint ticks per trial**, ending at tick 2760. The comparisons cover the post-measurement convergence window. Raw samples record no errors or unexpected disconnects during the measurement windows. Runtime validation here covers headless localhost. Graphical multiplayer and physical Wi-Fi remain pending.

## Reproduce

The baseline is Git revision `f695f43dccd33304ac7d45f4106280970e417862`. All manifests recorded a clean working tree. Use a clean checkout of that revision for comparisons. It contains the measured protocol and harness. The engine build was `4.7.2.stable.arch_linux.ed1daf0bf`, on Omarchy with an i5-13450HX and 15.3 GiB visible RAM. All processes were headless.

Run from the baseline checkout in a terminal with loopback UDP access, with the Godot MCP runtime stopped and no `McpBridge` autoload.

```bash
git rev-parse HEAD
git status --porcelain
godot --version
python3 tools/arena_bench.py --godot godot --port 31853 --players 1 4 7 10 --repeat 3 \
  --warmup 5 --duration 40 --workload mixed --seed 2026 \
  --simulation-hz 60 --input-hz 30 --snapshot-hz 20
```

The separate [three-second sanity run](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-4-9e715491f38b4454be2f2a824b9c1df1/result.json) is excluded. Each raw run directory contains its manifest, config, per-process logs, and per-peer telemetry.

## Reading the results

Every cell is **mean / minimum / maximum** of the three trial values. Each trial contributes equally. Client traffic values average the remote clients within each trial, except the busiest-client row, which takes the maximum. Host traffic is the aggregate across connections. Rates use each process's monotonic measurement duration. Host snapshot Hz counts batches, and host input Hz counts accepted remote inputs summed across clients. Zero host traffic at one player is an observed count. Remote metrics there are unavailable.

RTT percentiles use nearest rank on the ENet RTT estimates pooled within each trial and role. Worst-client P95 selects the highest per-link P95 within each trial. Jitter uses the P95 absolute change between successive estimates from the same link, pooled by role. RTT variance is ENet's reported field. Reliable loss percentages come from its sampled reliable-packet loss ratio. Each role had 351, 702 and 1,053 valid RTT and loss readings across the three trials at 4, 7 and 10 players respectively. Tick percentiles use nearest rank across 2,400 measured host ticks per trial.

## Bandwidth and packets

| Metric | 1 player | 4 players | 7 players | 10 players |
| --- | ---: | ---: | ---: | ---: |
| host ENet B/s upload | 0.0 / 0.0 / 0.0 | 5682.9 / 5682.8 / 5683.0 | 17123.9 / 17120.4 / 17127.4 | 34332.5 / 34331.9 / 34333.5 |
| host ENet B/s download | 0.0 / 0.0 / 0.0 | 2708.5 / 2708.5 / 2708.5 | 5417.0 / 5416.9 / 5417.1 | 8125.6 / 8125.2 / 8126.2 |
| host ENet B/s combined | 0.0 / 0.0 / 0.0 | 8391.4 / 8391.3 / 8391.4 | 22540.9 / 22537.3 / 22544.5 | 42458.1 / 42457.6 / 42458.6 |
| client ENet B/s upload | Unavailable | 902.8 / 902.8 / 902.8 | 902.9 / 902.8 / 902.9 | 902.9 / 902.8 / 903.1 |
| client ENet B/s download | Unavailable | 1894.3 / 1894.3 / 1894.3 | 2854.0 / 2853.4 / 2854.5 | 3814.7 / 3814.7 / 3814.9 |
| client ENet B/s combined | Unavailable | 2797.1 / 2797.1 / 2797.1 | 3756.8 / 3756.3 / 3757.4 | 4717.6 / 4717.5 / 4717.9 |
| host UDP packets/s upload | 0.0 / 0.0 / 0.0 | 70.9 / 70.9 / 71.0 | 142.5 / 142.4 / 142.5 | 214.1 / 214.0 / 214.3 |
| host UDP packets/s download | 0.0 / 0.0 / 0.0 | 98.8 / 98.7 / 98.8 | 197.6 / 197.5 / 197.6 | 296.3 / 296.2 / 296.4 |
| host UDP packets/s combined | 0.0 / 0.0 / 0.0 | 169.7 / 169.7 / 169.7 | 340.0 / 339.9 / 340.1 | 510.4 / 510.3 / 510.4 |
| client UDP packets/s upload | Unavailable | 32.9 / 32.9 / 32.9 | 32.9 / 32.9 / 32.9 | 32.9 / 32.9 / 32.9 |
| client UDP packets/s download | Unavailable | 23.6 / 23.6 / 23.7 | 23.7 / 23.7 / 23.7 | 23.8 / 23.8 / 23.8 |
| client UDP packets/s combined | Unavailable | 56.6 / 56.6 / 56.6 | 56.7 / 56.7 / 56.7 | 56.7 / 56.7 / 56.7 |
| host UDP packets upload | 0.0 / 0.0 / 0.0 | 2837.0 / 2836.0 / 2838.0 | 5698.3 / 5697.0 / 5699.0 | 8564.0 / 8561.0 / 8570.0 |
| host UDP packets download | 0.0 / 0.0 / 0.0 | 3950.0 / 3949.0 / 3951.0 | 7901.7 / 7899.0 / 7903.0 | 11850.0 / 11847.0 / 11854.0 |
| client UDP packets upload | Unavailable | 1316.7 / 1316.3 / 1317.0 | 1316.9 / 1316.3 / 1317.2 | 1317.0 / 1316.6 / 1317.3 |
| client UDP packets download | Unavailable | 945.7 / 945.3 / 946.0 | 949.7 / 949.3 / 949.8 | 951.6 / 951.2 / 952.2 |
| host app B/s combined | 0.0 / 0.0 / 0.0 | 6240.2 / 6240.2 / 6240.3 | 18240.8 / 18240.7 / 18240.8 | 36001.4 / 36001.1 / 36001.8 |
| client app B/s combined | Unavailable | 2080.1 / 2080.1 / 2080.1 | 3039.6 / 3039.1 / 3040.1 | 4000.2 / 4000.2 / 4000.2 |
| busiest client ENet B/s | Unavailable | 2797.6 / 2797.5 / 2797.6 | 3757.7 / 3757.6 / 3757.7 | 4718.0 / 4717.7 / 4718.2 |

## Latency and reliable-packet loss

| Metric | 1 player | 4 players | 7 players | 10 players |
| --- | ---: | ---: | ---: | ---: |
| client RTT ms P50 | Unavailable | 21.667 / 19.000 / 23.000 | 23.000 / 23.000 / 23.000 | 23.000 / 23.000 / 23.000 |
| client RTT ms P95 | Unavailable | 23.667 / 23.000 / 25.000 | 24.667 / 24.000 / 25.000 | 24.000 / 24.000 / 24.000 |
| client RTT ms P99 | Unavailable | 24.333 / 24.000 / 25.000 | 29.667 / 29.000 / 30.000 | 29.333 / 28.000 / 30.000 |
| host RTT ms P50 | Unavailable | 22.000 / 20.000 / 23.000 | 23.000 / 23.000 / 23.000 | 23.000 / 23.000 / 23.000 |
| host RTT ms P95 | Unavailable | 23.333 / 23.000 / 24.000 | 23.333 / 23.000 / 24.000 | 23.000 / 23.000 / 23.000 |
| host RTT ms P99 | Unavailable | 24.000 / 23.000 / 25.000 | 25.667 / 25.000 / 26.000 | 24.667 / 24.000 / 25.000 |
| worst client link RTT ms P95 | Unavailable | 24.333 / 24.000 / 25.000 | 29.667 / 29.000 / 30.000 | 31.333 / 30.000 / 32.000 |
| client jitter ms P95 | Unavailable | 0.333 / 0.000 / 1.000 | 1.000 / 1.000 / 1.000 | 1.000 / 1.000 / 1.000 |
| host jitter ms P95 | Unavailable | 0.667 / 0.000 / 2.000 | 0.333 / 0.000 / 1.000 | 0.000 / 0.000 / 0.000 |
| client ENet RTT variance field mean | Unavailable | 5.863 / 4.496 / 7.154 | 7.444 / 6.833 / 7.752 | 7.237 / 6.986 / 7.527 |
| host ENet RTT variance field mean | Unavailable | 5.880 / 4.778 / 7.034 | 7.044 / 6.581 / 7.282 | 7.063 / 6.852 / 7.228 |
| client reliable loss % mean | Unavailable | 0.000 / 0.000 / 0.000 | 0.005 / 0.005 / 0.005 | 0.002 / 0.000 / 0.003 |
| host reliable loss % mean | Unavailable | 0.005 / 0.000 / 0.014 | 0.024 / 0.020 / 0.030 | 0.020 / 0.018 / 0.024 |
| client reliable loss % max | Unavailable | 0.000 / 0.000 / 0.000 | 0.038 / 0.038 / 0.038 | 0.025 / 0.000 / 0.038 |
| host reliable loss % max | Unavailable | 0.018 / 0.000 / 0.055 | 0.192 / 0.162 / 0.233 | 0.218 / 0.215 / 0.223 |

## Workload and host timing

| Metric | 1 player | 4 players | 7 players | 10 players |
| --- | ---: | ---: | ---: | ---: |
| host measured seconds | 39.9982 / 39.9980 / 39.9984 | 39.9985 / 39.9983 / 39.9989 | 39.9983 / 39.9982 / 39.9985 | 39.9986 / 39.9985 / 39.9988 |
| host snapshot Hz | 0.0000 / 0.0000 / 0.0000 | 20.0007 / 20.0005 / 20.0008 | 20.0009 / 20.0008 / 20.0009 | 20.0007 / 20.0006 / 20.0008 |
| client snapshot Hz | Unavailable | 20.0008 / 20.0008 / 20.0008 | 19.9966 / 19.9924 / 20.0007 | 20.0008 / 20.0008 / 20.0008 |
| host input Hz | 0.0000 / 0.0000 / 0.0000 | 90.0033 / 90.0025 / 90.0038 | 180.0077 / 180.0069 / 180.0081 | 270.0180 / 270.0083 / 270.0354 |
| client input Hz | Unavailable | 30.0012 / 30.0012 / 30.0012 | 30.0018 / 30.0011 / 30.0032 | 30.0012 / 30.0011 / 30.0012 |
| host tick ms P50 | 0.0367 / 0.0330 / 0.0420 | 0.0627 / 0.0440 / 0.0860 | 0.0807 / 0.0460 / 0.0990 | 0.0830 / 0.0580 / 0.1030 |
| host tick ms P95 | 0.1097 / 0.1020 / 0.1160 | 0.1647 / 0.1350 / 0.2230 | 0.2063 / 0.1430 / 0.2530 | 0.2133 / 0.1720 / 0.2450 |
| host tick ms P99 | 0.1323 / 0.1190 / 0.1390 | 0.2077 / 0.1690 / 0.2470 | 0.2493 / 0.2180 / 0.2800 | 0.2640 / 0.2560 / 0.2750 |
| host tick ms mean | 0.0507 / 0.0444 / 0.0570 | 0.0732 / 0.0637 / 0.0915 | 0.0931 / 0.0649 / 0.1130 | 0.0894 / 0.0864 / 0.0912 |
| host tick ms max | 0.2560 / 0.1780 / 0.3040 | 0.3237 / 0.2840 / 0.3650 | 0.3577 / 0.3230 / 0.3810 | 0.4160 / 0.4080 / 0.4300 |

## Raw run index

| Players | Trial 1 | Trial 2 | Trial 3 |
| ---: | --- | --- | --- |
| 1 | [4f808cba](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-1-4f808cba36504faa99ba256f588898fc/result.json) | [93367096](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-1-93367096473c4a57af1494ab2fd2e760/result.json) | [56bab7e4](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-1-56bab7e4ed7b40aaa451efb7d9f96c64/result.json) |
| 4 | [79db0121](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-4-79db0121309c4b1b8d64245ae02821ac/result.json) | [c5090b2e](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-4-c5090b2e6a5d4a40ab9451a6340caab7/result.json) | [4b7f8f81](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-4-4b7f8f81534f445b845395dcd60e4f0a/result.json) |
| 7 | [d0831426](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-7-d08314268c294750bfc8bc2f74c48756/result.json) | [bf8a2d06](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-7-bf8a2d06f27a4343a189d4725fb5e425/result.json) | [27ff1cbb](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-7-27ff1cbb78154995b6ec07a02ec293b1/result.json) |
| 10 | [1b2e6503](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-10-1b2e6503c5414206adb42886eb16c8ec/result.json) | [39834a3c](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-10-39834a3cc7fa4ec7a2e3573364cfd72b/result.json) | [2cc21f2d](../../../benchmarks/results/2026-12-24/f695f43dccd33304ac7d45f4106280970e417862/arena-10-2cc21f2defc649749e87a4cc7db0c5f4/result.json) |

## Interpretation and limits

At ten players, the mean per-client bidirectional ENet rate was 4,717.6 B/s, and the aggregate host rate was 42,458.1 B/s. The ten-player host tick P95 averaged 0.2133 ms. Client P95 ENet RTT across the multiplayer trials ranged from 23 to 25 ms for the pooled role samples. These runs leave the Wi-Fi RTT and bandwidth targets unassessed.

Host tick duration includes movement and snapshot queueing, with engine network polling outside the interval. Wire/IP byte counts, general UDP loss, gameplay input-to-authoritative latency, rendered frame times and reconciliation measurements are unavailable. The sampled reliable loss values only describe ENet's reliable-packet statistic. This short arena baseline leaves complete-round behavior and performance unverified.
