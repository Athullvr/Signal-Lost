# Phase 06 bandwidth experiments (2026-12-25)

Localhost, 7 players, complete mode, Facility, seed 2026, 5 s warmup, 30 s window, 3 trials per variant, headless. Godot `4.7.2.stable.arch_linux.ed1daf0bf`. Runner: `python3 tools/bandwidth_experiments.py rates|compact`. Raw summaries: `benchmarks/results/phase06-bandwidth-{rates,compact}.json` (gitignored).

**All switches are off by default. Normal play is unchanged.**

## Results (mean per remote client, B/s)

| Variant | ENet down | ENet up | ENet total | Change | IP estimate | Host ENet total |
|---|---:|---:|---:|---:|---:|---:|
| baseline | 3,259 | 1,032 | 4,291 | — | 5,909 | 25,744 |
| compression | 2,619 | 725 | 3,344 | −22% | 4,962 | 20,063 |
| input 20 Hz | 3,259 | 702 | 3,961 | −8% | 5,305 | 23,766 |
| snapshot 15 Hz | 2,474 | 1,032 | 3,506 | −18% | 4,983 | 21,033 |
| compression + input 20 Hz | 2,560 | 490 | 3,049 | −29% | 4,389 | 18,292 |
| compact snapshot | 1,493 | 1,007 | 2,500 | −42% | 4,096 | 14,994 |
| compact + compression | 1,285 | 695 | **1,979** | −54% | 3,556 | 11,869 |
| compact + compression + input 20 Hz | 1,271 | 478 | 1,749 | −59% | 3,075 | 10,489 |

- **ENet total** is measured transport traffic. **IP estimate** adds 28 bytes of UDP/IPv4 header per measured datagram (about 57/s per client). It is calculated, not captured. Wi-Fi link overhead is in neither.
- The 2 KB/s experimental target is met at the ENet layer by compact + compression (trials 1,957 / 1,999 / 1,981), with little margin. It is **not** met at the IP layer.
- All trials of the final runs passed their checks. Exact variants had 0 px divergence; compact variants at most 0.022 px.

## Changes

- `--enet-compression`: ENet range coder on every peer. Lossless.
- `--compact-snapshots`: 14 + 6N bytes instead of 32 + 16N (56 vs 144 at 7 players). Peer IDs are implied by sorted roster, positions are u16 at 1/32 px, acknowledgments and watermark are 16-bit. The client rebuilds the regular packet, so existing validation and recovery still apply. `tests/compact_snapshot_regression.gd`: 20 checks, including wall contact in all three environments.
- The harness compares compact runs with a 0.045 px tolerance (quantization bound) instead of 0.001 px. The first compact run failed on the hunter check at the old tolerance: differences were at most 0.015 px with no state differences. That summary is kept as `phase06-bandwidth-compact-failed-hunter-tolerance.json`.

## Limits on these results

- **A second session ran its own benchmarks on this machine during part of these trials.** Do not use this run's tick times or RTT (compact and compression + input 20 variants showed tick P95 near 1.2 ms against about 0.35 ms elsewhere). Byte counts were consistent across trials, but rerun on a quiet machine before quoting them.
- [Phase 06A](PHASE_06A_NETWORK_DIAGNOSTIC.md), from that session, reports that the server setup accidentally advertises a 5 B/s incoming budget and suppresses unreliable inputs, mainly at startup. Not independently verified here. All variants above include it; repeat them after it is fixed.
- Not measured: input-to-visible latency, movement quality, compression CPU cost, compact snapshots under recovery, 4 and 10 players, Bunker, Woods, rendered host, Wi-Fi.
- The lower send rates are bandwidth results only. The local player is not predicted or interpolated, so fewer snapshots would be felt directly. Do not adopt a rate change without a latency and movement test.

## Recommended order

1. Stop concurrent work in this folder and turn off auto commit and push.
2. Fix and verify the ENet server channel argument.
3. Freeze a new baseline and repeat compact + compression at 4, 7 and 10 players.
4. Test recovery and measure latency and CPU; then decide whether to enable both by default.
5. Validate over physical Wi-Fi with a packet capture.
