# SIGNAL LOST — Consolidated Benchmark Results

All experimental metrics below were recorded on **localhost loopback** (plus `tools/udp_fault_proxy.py` userspace UDP datagram faults for impairment trials). Physical multi-device LAN Wi-Fi benchmarks remain pending Phase 07 execution.

## 1. Seven-Player Facility v2 Baseline vs Optimized (`benchmarks/results/phase-06f/facility7.json`)

Measured across 5 s warmup + 30 s active complete-v2 rounds (`PARTIAL_ESCAPE`, `map_revision = 2`, `0` recovery requests, `60.00 ticks/s` host rate):

| Configuration | Mean Combined ENet (B/s) | Uplink / Downlink (B/s) | Est. IPv4 (B/s) | Latency P50 / P95 / P99 (ms) | Pos Err (px) | Reduction vs v4 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Reference v4 (`--reference`) | **4,249.2** | 1,029.9 / 3,219.4 | 5,856–5,858 | 66.5–66.6 / 83.4 / 116.7–116.8 | 0.0000 | Baseline |
| Lossless v5 (Default) | **2,898.9** | 337.0 / 2,562.0 | 4,037–4,043 | 66.4 / 83.3–83.4 / 116.6–116.7 | 0.0000 | −31.8% |
| Compact v7 (`--compact-snapshots`) | **1,549.5** | 330.7 / 1,218.9 | 2,684–2,685 | 66.4 / 67.2–83.1 / 116.3–116.7 | 0.0147–0.0151 | **−63.5%** |

*(Phase 06E 3-trial pre-fix comparison: v4 `4,249.3`, v5 `2,840.2`, v7 `1,549.6` B/s.)*

## 2. Scalability & Full-Presentation Rendered Host (`benchmarks/results/phase-06f/phase06f-scale.json`)

| Case | Combined ENet (B/s) | Est. IPv4 (B/s) | Host Ticks/s | Frame P95 (ms) | Pos Err (px) | Latency P50 / P95 / P99 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `compact-facility4` (4p) | 1,289.7 | 2,419.7 | 60.00 | — | 0.0155 | 66.4 / 67.2 / 116.9 |
| `compact-bunker10` (10p) | 1,739.6 | 2,885.1 | 60.00 | — | 0.0166 | 66.3 / 67.0 / 67.1 |
| `compact-rendered7` (7p rendered) | 1,549.4 | 2,686.1 | 60.00 | **17.197** | 0.0147 | 66.5 / 83.3 / 116.7 |

## 3. Loopback UDP Fault Matrix & Forced Door Recovery (`phase-06f`)

- **Movement & Gameplay Fault Matrix (`phase06f-faults.json`, 12/12 passed):** Seeded `0%`, `1%`, `3%`, `5%` bi-directional loss, `350 ms` midpoint burst, and `120 ms` downlink delay (every 21st datagram). `compact v7` delivered `0.921–0.979` snapshot delivery, `0.0139–0.0208 px` position error, `0` recovery stalls, and `1,840.8–1,913.2 B/s` vs `lossless v5` `3,111.1–3,221.3 B/s`.
- **Forced Door Checkpoint Recovery Under Faults (`phase06f-door-fault-recovery.json`, 4/4 passed):** `v5-loss5`, `v7-loss5`, `v5-burst`, `v7-burst` all recovered `revision=1` via checkpoint and cleared `_awaiting_door_ack` cleanly (`elapsed_ms=1899–1900`, `failed=0`).
