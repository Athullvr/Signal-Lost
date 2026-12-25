# Phase 06C · Network efficiency and responsiveness (2026-12-25)

> **Correction (Phase 06D):** the change-ack figures below came from a metric that dropped slow samples. Corrected P95 is about 83 ms for the reference, default and compact configurations alike. [Details](PHASE_06D_OPTIMIZATION_REPORT.md)

**Result: the default wire behaviour now uses 2,882 B/s ENet per client at seven players, down from 4,249 (−32%), with no measured change in response to direction changes.** A further switch reaches about 1,564 B/s (−63%) but is off pending a latency question. All figures are localhost. Physical Wi-Fi and wire bytes are not measured.

Time-box: planned 20–35 minutes, actual about 60.

## 1. Corrected baseline (7 players, reference wire, 3 trials)

Client ENet down 3,219 / up 1,030 (4,249), app down 2,918 / up 602, datagrams 24.3 / 33.2 per second, host ENet up 19,316 / down 6,178, input delivery 100%, 60.0 ticks/s. This reproduces Phase 06B.

Workload `complete-mixed-deferred-extraction-v2`, Facility, seed 2026, 5 s warmup, 30 s window, headless, 60/30/20 Hz.

## 2. Guest scheduling

Seven players, guest 1 rendered with full presentation; only its window changed (`tools/guest_window_matrix.py`).

| Guest window | | Input Hz | Ack P95 ms | Frame P99 ms | Result |
|---|---|---|---|---|---|
| Inactive workspace | before | 9.2 | 1,001 | 1,001 | host and other guests unaffected |
| | after | 30.0 | 50 | 17 | |
| Covered by fullscreen | before | — | — | — | run failed (workload deadline) |
| | after | 30.0 | 83 | 17 | |
| Unfocused | before | 26.8 | 50 | 17 (max 1,001) | 14 of 20 ticks matched |
| | after | 30.0 | 84 | 17 | 20 of 20 |

**Fix (`ui/main.gd`):** a guest turns VSync off while its window lacks focus and restores it on focus. A focused guest keeps the normal setting; the host behaves as in 06B. The 60 FPS cap stays. The setting "Stable background play (VSync off)" controls both. CPU and power were not measured for this change; tearing is possible where nothing composites.

**Limit:** a window that keeps focus while unpresented (for example, the display sleeping) would still keep VSync. Not tested on a real guest. The windowed gameplay driver failed repeatedly while this machine's display was off and passed once it was on and the driver stopped its second instance pacing the shared window; the two were not separated. Minimize is untested.

## 3. Packet inventory (7 players)

| Message | App bytes | Rate | Recipients | Channel / mode | Per client B/s |
|---|---|---|---|---|---|
| Input | 20 | 30 Hz | host | 1, unreliable ordered | 600 up |
| Snapshot | 32 + 16N = 144 | 20 Hz | 6 guests | 2, unreliable ordered | 2,880 down (98.7% of download) |
| Reliable events | 40–116 | on change | 6 guests | 3, reliable | about 38 down |
| World, phase, roster | 36–692 | per round | 6 guests | 3, reliable | outside steady state |

Per client at reference: application 3,520 B/s; ENet and RPC framing +728 (about 12.5 B per datagram); UDP/IPv4 headers about +1,608 (28 B × 57.4 datagrams/s, **estimated**). Godot flushes on each send, so messages are not aggregated. Framing and headers are therefore a large share, and only sending fewer datagrams reduces the header part.

## 4. Independent and combined experiments

Three interleaved trials each (`tools/phase06c_experiments.py`). B/s, mean per client.

| Variant | ENet down / up | ENet total | Change | IP estimate | Host ENet up + down | Change-ack P95 ms per trial |
|---|---|---|---|---|---|---|
| Reference | 3,219 / 1,030 | 4,249 | — | 5,858 | 25,494 | 34, 34, 34 |
| Compact snapshot | 1,459 / 1,030 | 2,489 | −41% | 4,096 | 14,934 | **67**, 34, 34 |
| Range coder | 2,433 / 723 | 3,156 | −26% | 4,763 | 18,934 | 34, 34, 34 |
| Input suppression | 3,219 / 463 | 3,683 | −13% | 4,824 | 22,101 | 34, 34, 34 |
| **Range coder + suppression (default)** | **2,542 / 339** | **2,882** | **−32%** | **4,025** | **17,293** | 34, 34, 34 |
| All three | 1,232 / 332 | 1,564 | −63% | 2,702 | 9,389 | 34, **67**, 34 |

All runs: 100% input delivery, 99.2–99.5% of host snapshots applied, 60.0 ticks/s, map revision 2, no recovery requests. Position error 0 px (compact variants at most 0.02 px). Host tick P95 0.33–0.42 ms; host CPU 2.2–2.5% and guest 1.2–1.3% of one core; host RSS about 143 MiB.

Sources of the savings: the range coder shrinks repetitive snapshot and input bytes; suppression halves upstream datagrams (33 to 17/s); the compact format cuts the snapshot from 144 to 56 bytes.

**Across the default at other sizes and maps (one trial each):** 4 players 2,094 B/s (06B 3,278, −36%); 10 players 3,603 (06B 5,220, −31%); Bunker 7 2,873; Woods 7 2,919. All passed with 100% delivery; change-ack P95 34 ms (Bunker 50).

## 5. Responsiveness

Measured on the guest's clock: input submitted to the first applied snapshot acknowledging that sequence. It excludes rendering and display. "Change-ack" counts only inputs that changed intent: P50 33 ms in every variant. Acknowledgment of all inputs is not comparable across suppression variants, because unchanged inputs are sampled differently (P50 50 vs 67 ms).

P95 values fall on whole frames (34, 50, 67 ms) and depend on process timing phase. Over the 7-player Facility trials, P95 reached 67 ms in 3 of 8 using compact snapshots and 0 of 14 without (a 7-player Bunker compact run also did). The cause is not known; this is why compact snapshots stay off. Paired trials: reference 34, 50; all three 34, 67.

Client-side prediction is the obvious way to hide the 33 ms plus display delay. Deferred to 06D.

## 6. Compact format precision (experimental, off)

Position u16 at 1/32 px: range 0–2,047.97 px; the largest accepted map is 1,872 × 1,488 px. Rounding error at most 0.022 px, or 0.044 px when the wall-contact fallback picks a neighbour; measured 0.019. Acknowledgment 16-bit (wraps after 36 minutes at 30 Hz), event watermark 16-bit resolved against the known value (±32,767), round 16-bit. Each packet is full state, so loss needs no baseline. Authoritative precision is unchanged.

## 7. Production changes

- `enet_compression` and `input_suppression` on by default, complete mode only. A change is sent at once and repeated twice; unchanged intent goes at 10 Hz, inside the host's 0.25 s expiry with one lost packet to spare.
- Protocol: complete mode version 4 → 5. Reference wire (`--reference` in `arena_bench.py`) reports 4; compact adds 2.
- A version 4 build cannot join a version 5 host. The host refuses it, but the old build shows "Join timed out" rather than a mismatch message, because it cannot read the compressed reply.
- Snapshot, input and event layouts are unchanged; simulation and send rates are unchanged.

## 8. Rejected or deferred

| Candidate | Reason |
|---|---|
| Compact snapshot by default | Unexplained P95 latency outliers |
| Delta snapshots | Needs per-guest baselines and acknowledgments over unreliable delivery; full compact state is already 56 bytes, so headers dominate |
| Batching | A guest sends one message type and receives one periodic message per interval; little to combine, and waiting would add delay |
| Lower snapshot or input rate | No local prediction, so it would be felt directly; not retested |
| Bit-packed flags, string or roster changes | Not in the steady-state stream |

The 2 KB/s target is **not met by the default**. It is met only with the unadopted compact format, and only at the ENet layer.

## 9. Regression

wire_efficiency (new) 17, enet_init 10, environment 73, audio 53, interface 22, actors_landmarks 14, lighting 15, complete 1,555, hunter 46, arena 28, procedural 1,855, multi_environment 1,454, bunker 687, woods 844, selection 34, compact_snapshot 20, Python 11: no failures. `environment_rounds.gd` passed windowed and headless with the new defaults after the driver change (headless logs two script errors from the driver forcing presentation without a window). Headless boot clean; `McpBridge` absent. Bunker and Woods stay locked.

The guest window trials ran on the reference wire, before the defaults changed. No rendered-host benchmark was repeated with the new defaults.

## 10. Still required

Two or more physical devices on Wi-Fi with a packet capture; seven simultaneous players; loss and jitter behaviour of suppression; manual play for movement feel; Windows and macOS.

## 11. Phase 06D plan

1. Seven-player Wi-Fi round, reference versus default, with capture.
2. Explain the compact P95 outliers (log per-snapshot reject and defer reasons; many paired trials); enable if cleared.
3. Impairment test: 1–5% loss with `tc netem` if permitted.
4. Local-player prediction with reconciliation.
5. Only then reconsider send rates.

## Reproduction

```sh
python3 tools/phase06c_experiments.py ab7 7 0 3 reference compact compression suppression lossless combined
python3 tools/guest_window_matrix.py after inactive-workspace occluded unfocused
godot --headless --path . --script tests/wire_efficiency_regression.gd
```

Raw results (gitignored): `benchmarks/results/phase-06c/`. `ab7.json` was recorded before `lossless` existed as a variant and before the defaults changed: its "reference" is the then-default wire and its "combined" passes all three flags. `lossless7.json` passed the two flags explicitly. Base revision `3b6c828` plus uncommitted changes.

## Repository state

No commit or push by this session. External automation pushed `3b6c828` at 16:50, just before the phase began. Push guards are absent; `master` untouched.
