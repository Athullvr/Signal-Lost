# SIGNAL LOST — Phase 06F: Network Correctness & Reliability Closure

**Date:** 2026-12-25
**Godot Build:** `4.7.2.stable.arch_linux.ed1daf0bf`
**Base Git Revision:** `0a30e490d763afad30ade69840e55dd837c7a9e3` (`phase-05e-environments`, uncommitted Phase 06E + 06F work preserved, no commits or pushes made)
**Scope:** Corrective engineering phase resolving the two Phase 06E blockers. Zero new gameplay features, zero speculative optimizations, and no promotion of compact v7 ahead of physical LAN validation.

---

## 1. Root Cause Analysis

### Defect 1 — Door Checkpoint Recovery Missing Acknowledgment (`v5` and `v7`)
- **Failure symptom:** Running `tools/environment_rounds.gd -- --development --force-door-recovery` failed **identically** on both `wire 5` (`lossless`) and `wire 7` (`compact`):
  ```
  PASS env0 door requested checkpoint restores revision and digest
  RECOVERY env0 door elapsed_ms=1883 revision=1 tick=114
  FAIL env0 checkpoint also clears pending door acknowledgment
  DOOR_ACK_TIMEOUT roster=4 guest_status=Host disconnected.
  ```
- **Root cause:** In [networking/session.gd](file:///home/athulvr/Documents/Signal%20Lost/networking/session.gd), when a host commits a shortcut mutation, it populates `_awaiting_door_ack[peer_id]`. On normal `complete_delta` (`DeltaKind.DOOR`), the guest replies with `["door_ack", Protocol.door_ack_packet(...)]`. However, when a guest recovered the mutated door state via **`complete_state`** (checkpoint recovery), `signal_round.apply_checkpoint()` updated `maze.tiles`, `map_revision`, and `map_digest`, and the client updated `map_revision` / `map_digest_current`, **without sending `door_ack` back to the host**. Host's 2 s resend (`_complete_checkpoint`) hit the same gap, and at 5 s (`DOOR_ACK_TIMEOUT_MS`) the host disconnected the healthy recovered guest.
- **Fix:** Inside `Session._receive_complete_control` under `"complete_state"`, after `apply_checkpoint()` succeeds and `map_revision` / `map_digest_current` are updated:
  ```gdscript
  if not hosting and map_revision > 0:
      _send_control(1, ["door_ack", Protocol.door_ack_packet(round_state.id, map_revision, map_digest_current)])
  ```
  - Preserves exact wire protocol v5 and v7 compatibility (no packet layout changes).
  - Ignores duplicate checkpoints cleanly on host (`_accept_door_ack` checks `_awaiting_door_ack.has(sender)`).
  - Rejects stale rev/digest acknowledgments (`ack.map_revision != int(track.rev) or ack.digest != str(track.digest)`).
  - Preserves 2 s resend and 5 s timeout disconnection for genuinely unresponsive clients.

### Defect 2 — Staged Convergence Failure (`env0 positions converge`, graphical single-process only)
- **Failure symptom:** `tools/environment_rounds.gd -- --development --compact-snapshots --no-screenshots --skip-interface` failed `env0 positions converge` (`<= 0.045 px`), while headless mode passed all 4 rounds (`ENVIRONMENT ROUNDS failed=0`).
- **Diagnostic evidence:** Instrumenting `env0 positions converge` revealed that:
  1. Compact quantization itself was NOT at fault: encoded-decoded error `d_enc` was **`0.00520–0.01445 px`** across all actors, and `peer=2`/`peer=3` converged cleanly at `dist = 0.01445 px` (`peer_tick = 186` vs `host_tick = 188`).
  2. Reproducing the same graphical run **without** `--compact-snapshots` (`wire 5` lossless) failed the **exact same actors with the exact same distances** (`dist = 171.86414 px` and `51.85425 px`), with `peer=1` stuck at `snap_seq=32`, `rx=6/62`, `peer_tick=120`.
  3. Inspecting `ENetPacketPeer` stats at convergence exposed the exact mechanism:
     - `peer=1` (`mains[1]`): `last_rtt=2.0 ms`, `rtt=16.0 ms`, `rtt_var=3.0 ms`, **`throttle=0.0`** (`rx=6/62` snapshots, advancing only via 1,600 ms minimum probes until `delta_2` reliable ACKs recovered `throttle=32` at `now=8651 ms`).
     - `peer=2`: `last_rtt=17.0 ms`, `rtt_var=7.0 ms`, **`throttle=32.0`** (`rx=62/62`).
     - `peer=3`: `last_rtt=16.0 ms`, `rtt_var=7.0 ms`, **`throttle=28.0`** (`rx=54/62`).
     Because `tools/environment_rounds.gd` runs host (`peer=0`) and graphical guest (`peer=1`) in one thread in node order, `peer=1` initially saw a 2 ms single-frame loopback RTT (`rtt_var = 3 ms`), so normal early Compatibility rendering/shader frames (`16+ ms`) tripped ENet's `PEER_PACKET_THROTTLE` deceleration on `peer=1`.
  4. Furthermore, waiting on `s.tick >= stop_tick` could be satisfied by a **reliable `complete_delta`** (which advances `s.tick = maxi(tick, event_tick)` without delivering actor coordinates) rather than a post-idle **snapshot**.
- **Fix:** Preserved the strict `0.045 px` (compact) and `0.01 px` (lossless) assertions untouched. Fixed `tools/environment_rounds.gd` to record `stop_tick := host.tick` after `_idle()` settles and wait for every guest's `snapshot_received` tick `>= stop_tick` before asserting spatial convergence.

---

## 2. Regression & Verification Coverage

- **New unit suite [tests/door_recovery_regression.gd](file:///home/athulvr/Documents/Signal%20Lost/tests/door_recovery_regression.gd):** **`30 passed, 0 failed`** — covers normal delta `door_ack`, missing delta -> checkpoint recovery (`rev 2`), stale `rev 1` ack rejection, duplicate checkpoint safety, successive checkpoint door updates (`rev 3 -> rev 4`), unresponsive client pending/timeout preservation & mismatched digest rejection, across both **v5 lossless** and **v7 compact**.
- **All existing Godot suites (15/15):** `actors_landmarks` (14), `arena` (28), `audio` (53), `bunker` (687), `compact_snapshot` (23), `complete` (1,555), `door_recovery` (30), `enet_init` (10), `environment` (14), `hunter` (46), `interface` (22), `lighting` (15), `multi_environment` (1,454), `procedural` (1,855), `selection` (34), `wire_efficiency` (23), `woods` (844) — **0 failures**.
- **Python unit suite:** `python3 -m unittest discover -s tests -v` — **12/12 OK**.
- **Live door checkpoint recovery (`--force-door-recovery`):**
  - Clean loopback: `wire 5` PASS (`elapsed_ms=1884`, `failed=0`), `wire 7` PASS (`elapsed_ms=1883`, `failed=0`).
  - Under `UdpFaultProxy` ([tools/phase06f_door_faults.py](file:///home/athulvr/Documents/Signal%20Lost/tools/phase06f_door_faults.py)):
    - `v5-loss5` (5% UDP loss): **PASS** (`elapsed_ms=1900`, `failed=0`)
    - `v7-loss5` (5% UDP loss): **PASS** (`elapsed_ms=1900`, `failed=0`)
    - `v5-burst` (350 ms interruption): **PASS** (`elapsed_ms=1900`, `failed=0`)
    - `v7-burst` (350 ms interruption): **PASS** (`elapsed_ms=1899`, `failed=0`)
- **Repeated 3-environment staged runs (`Facility → Bunker → Woods → Facility`, `--force-recovery`):**
  - `3×` graphical compact (`wire 7`): **3/3 PASS** (`ENVIRONMENT ROUNDS failed=0`, 12/12 environment rounds passed, `0` orphans).
  - `1×` graphical lossless (`wire 5`): **PASS** (`ENVIRONMENT ROUNDS failed=0`).
  - `2×` headless compact (`wire 7`): **2/2 PASS** (`ENVIRONMENT ROUNDS failed=0`).

---

## 3. Post-Fix Network Performance Revalidation (`benchmarks/results/phase-06f/`)

All numbers below are **localhost loopback** (physical Wi-Fi not yet tested).

### 7-Player Facility v2 Comparison (`facility7.json`, 2 interleaved trials per configuration)

| Config | Phase 06E Mean ENet (B/s) | Phase 06F Trials ENet (B/s) | Phase 06F Mean ENet (B/s) | Est. IP (B/s) | Latency P50 / P95 / P99 (ms) | Pos Err (px) | Recovery Req |
| --- | ---: | --- | ---: | ---: | --- | ---: | ---: |
| Reference v4 | 4,249.3 | 4,249.3 · 4,249.1 | **4,249.2** | 5,856.2–5,857.5 | 66.5–66.6 / 83.4 / 116.7–116.8 | 0.0000 | 0 |
| Lossless v5 (default) | 2,840.2 | 2,896.6 · 2,901.2 | **2,898.9** | 4,036.6–4,042.6 | 66.4 / 83.3–83.4 / 116.6–116.7 | 0.0000 | 0 |
| Compact v7 | 1,549.6 | 1,549.0 · 1,550.0 | **1,549.5** | 2,684.0–2,685.0 | 66.4 / 67.2–83.1 / 116.3–116.7 | 0.0147–0.0151 | 0 |

Host maintained **60.00 ticks/s** in all 6 trials (`rtt_p95 = 24–29 ms`, `disconnections = 0`, `errors = 0`). Trace decomposition confirms identical latency distribution (`apply ~16.5 ms`; host-matched slow samples observed 100% after `host_send_tick`).

### Scalability & Rendered-Host Compact Trials (`phase06f-scale.json`)

| Case | ENet Total (B/s) | Est. IP (B/s) | Host Ticks/s | Frame P95 (ms) | Pos Err (px) | Latency P50 / P95 / P99 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| `compact-facility4` | **1,289.7** | 2,419.7 | 60.00 | — | 0.0155 | 66.4 / 67.2 / 116.9 |
| `compact-bunker10` | **1,739.6** | 2,885.1 | 60.00 | — | 0.0166 | 66.3 / 67.0 / 67.1 |
| `compact-rendered7` | **1,549.4** | 2,686.1 | 60.00 | **17.197** | 0.0147 | 66.5 / 83.3 / 116.7 |

### Post-Fix UDP Fault Matrix (`phase06f-faults.json`, 7 players, Facility)

Userspace loopback UDP datagram proxy (`tools/udp_fault_proxy.py`); **12/12 passed** (`0` errors, `0` unexpected disconnections, `0` recovery stalls).

| Case | ENet Total (B/s) | Est. IP (B/s) | Snap Deliv | Input Deliv | Pos Err (px) | Latency P50 / P95 / P99 (ms) | RTT P95 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `lossless-0` | 3,202.7 | 4,570.6 | 0.971 | 1.017 | 0.0000 | 66.5 / 83.3 / 116.7 | 41.0 |
| `combined-0` | 1,912.0 | 3,274.6 | 0.979 | 1.016 | 0.0160 | 66.6 / 83.4 / 116.6 | 37.0 |
| `lossless-1` | 3,162.5 | 4,526.5 | 0.973 | 1.004 | 0.0000 | 66.5 / 67.1 / 116.6 | 45.0 |
| `combined-1` | 1,868.7 | 3,215.0 | 0.964 | 1.004 | 0.0139 | 66.4 / 67.1 / 116.6 | 40.0 |
| `lossless-3` | 3,163.4 | 4,534.7 | 0.942 | 0.981 | 0.0000 | 66.5 / 83.6 / 116.8 | 39.0 |
| `combined-3` | 1,889.3 | 3,238.3 | 0.942 | 0.979 | 0.0184 | 66.6 / 83.6 / 117.0 | 41.0 |
| `lossless-5` | 3,111.1 | 4,469.8 | 0.909 | 0.962 | 0.0000 | 66.5 / 116.4 / 133.2 | 41.0 |
| `combined-5` | 1,840.8 | 3,181.5 | 0.921 | 0.957 | 0.0139 | 66.6 / 116.5 / 117.0 | 37.0 |
| `lossless-burst` | 3,121.4 | 4,458.3 | 0.941 | 0.999 | 0.0000 | 66.7 / 83.3 / 117.0 | 41.0 |
| `combined-burst` | 1,876.3 | 3,212.5 | 0.944 | 0.998 | 0.0150 | 66.6 / 83.4 / 116.8 | 43.0 |
| `lossless-reorder` | 3,221.3 | 4,601.4 | 0.935 | 1.017 | 0.0000 | 66.6 / 83.5 / 116.8 | 52.0 |
| `combined-reorder` | 1,913.2 | 3,288.5 | 0.935 | 1.016 | 0.0208 | 66.5 / 83.6 / 116.9 | 51.0 |

---

## 4. Acceptance Decision & Phase 07 Readiness

- **Laboratory Closure Status:** **ALL Phase 06F laboratory gates PASSED.**
- **Protocol Decision:**
  - **Retain `lossless` (protocol v5)** as the current production default until real-device Wi-Fi tests conclude.
  - **Compact snapshots (protocol v7, `1,549.5 B/s` ENet at 7p)** is hereby marked **ELIGIBLE for physical LAN Wi-Fi validation in Phase 07**.
- **Remaining Limitations (honestly retained):**
  - All measurements are **localhost loopback** + userspace datagram proxy; real Wi-Fi RF contention, AP scheduling, multi-device jitter, and captured wire IP headers remain untested until Phase 07.
  - Single-process graphical harnesses (`tools/environment_rounds.gd`) experience synthetic `last_rtt = 2 ms` on `peer=1` that can momentarily trigger ENet throttle deceleration during startup frames; separate OS processes (`arena_bench.py`) do not exhibit this.
  - **Phase 07 can safely begin.** Follow the physical LAN Wi-Fi checklist in [PHASE_06E_NETWORK_ACCEPTANCE.md](file:///home/athulvr/Documents/Signal%20Lost/PHASE_06E_NETWORK_ACCEPTANCE.md) to compare `lossless` v5 and `compact` v7 on real hardware before making the final default switch.

## Closeout clarification

The regression count above says “15/15” but enumerates **16 existing suites plus the new 30-check door recovery suite**. The accurate total is **17 Godot suites**. A current-tree rerun after the fix passed all 17 and all 12 Python tests; the raw logs are under `benchmarks/results/phase-06e/current-closeout/`.

The report was authored from base `0a30e49`. External repository automation later advanced both the local branch and its upstream through `a20a178` to `ca0d113`. This session did not invoke a commit or push and did not rewrite history. The Phase 06E closeout manifest records the latest observed state. The v5 default and v7 Phase 07 eligibility decision above remain unchanged.
