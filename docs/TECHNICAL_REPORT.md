# SIGNAL LOST — Consolidated Technical Report

**Engine Build:** Godot `4.7.2.stable.arch_linux.ed1daf0bf` (GDScript, GL Compatibility renderer)
**Scope:** Cooperative 2D top-down survival-horror LAN game for 4–10 players (primarily tuned for 6–7 players; zero internet, external servers, or cloud databases).

---

## 1. Original Challenge & Fixed Constraints

The engineering mandate prioritizes two primary requirements:
1. Achieve the **lowest practically possible network consumption without negatively affecting gameplay**.
2. Support **offline local LAN Wi-Fi multiplayer** with zero internet connectivity or external servers.

Responsiveness, authoritative correctness, state convergence, and reliable event delivery are fixed constraints; any bandwidth optimization introducing visible lag, stale collisions, or lost game state is rejected regardless of byte savings.

---

## 2. Game Overview & Environments

Players cooperate to repair signal terminals (`6 s`) and cooperative relay stations (`18 s` solo on one pad, `6 s` with two crew holding both pads simultaneously), collecting **3 / 4 / 5** signal fragments (for 4–5 / 6–7 / 8–10 players) within an 8-minute round before extracting (`1 s` hold at the unlocked bulkhead). A six-state **Hunter** creature patrols, investigates sprint (`strength 6`) and machinery (`strength 10`) noise, and pursues on line of sight. Captured teammates enter a `45 s` rescue window (`3 s` held `E` rescue). Two `10 s` scheduled blackouts dim facility lighting, and one safety-validated dynamic shortcut opens (`75 s`) and closes (`210 s`) while preserving reachability to active crew, captives, remaining objectives, and the exit.

- **Selectable environments:** *The Containment Facility*, *The Forgotten Bunker*, and *The Hollow Woods* are all independently selectable in normal multiplayer lobbies (`2–10` players) and Solo Practice (`released = true` for all three in `v0.9.1`). Physical human Wi-Fi playtesting remains pending across all environments.

---

## 3. Authoritative Listen-Server Architecture & ENet Design

- **Topology:** One participating player hosts an authoritative ENet listen server on UDP port `31853` (`bind 0.0.0.0`) using Godot's `ENetMultiplayerPeer` with `server_relay = false` and an explicit `5`-channel limit (`channel_limit(5)`).
- **Channel assignment:**
  - **Channel 1 (`unreliable_ordered`):** Client 20-byte round-stamped intent packets (`sequence`, `direction`, `sprint`, `interact`, `lamp`).
  - **Channel 2 (`unreliable_ordered`):** Replaceable host authoritative snapshots (player poses, acks, hunter position, durable watermark).
  - **Channel 3 (`reliable`):** Connection admission, roster updates, deterministic map seeds/digests, round lifecycle phases, durable binary gameplay deltas (`DeltaKind`), checkpoint recovery (`complete_state`), and `door_ack` barriers.
- **Deterministic Procedural Generation:** All peers generate identical maze geometry locally from shared seed, map configuration, and generator version, exchanging only compact descriptors and SHA-256 canonical digests instead of transmitting map tiles over the wire.
- **Local Presentation Isolation:** Lighting shaders, flashlight visibility occlusion, sprite stride animation, environmental effects, and 26 synthesized spatial audio clips execute strictly locally on the client GPU/CPU (`AudioServer` + `HunterNavigation.visible()` muffling) and are completely bypassed in headless benchmark runs. Local audio volume/mute never alters host hunter noise perception.

---

## 4. Bandwidth Optimization Methodology & Key Defects Fixed

Using controlled `v2` complete-mode 7-player benchmarks on Facility (seed `2026`, `5 s` warmup + `30 s` measurement, alternating trial order), we isolated and resolved four root issues before final acceptance:

1. **ENet Server Initialization Defect (Phase 06A–06B):** Calling `create_server(port, peers, 3)` forwarded `3` to ENet's `incoming_bandwidth` parameter (`5 B/s` floor), causing ENet packet throttling and ~56–64% unreliable delivery drops. Omitting the optional bandwidth arg and calling `host.channel_limit(5)` lifted unreliable delivery from **56–64% to 100%** cleanly.
2. **Host & Guest Background VSync Stall (Phase 06A–06B/C):** Compositor VSync throttled unfocused/hidden Hyprland/XWayland hosts and guests down to ~1 FPS, starving `_physics_process` and ENet polling. Disabling VSync automatically while hosting (or when a connected guest lacks focus) restored a steady **60.00 ticks/s** host simulation rate.
3. **Input Transmission Optimization & Range Coding (Protocol v5 Default):** Suppressing unchanged inputs down to `10 Hz` keepalives while immediately transmitting changed intent with 2 repeats (inside the host's `250 ms` intent-expiry budget), paired with ENet's built-in range coder (`COMPRESS_RANGE_CODER`), cut 7-player combined ENet traffic from **`4,249.2 B/s` (Reference v4)** to **`2,898.9 B/s` (Lossless v5, −31.8%)**.
4. **Compact Fixed-Point Snapshots (Protocol v7 Release Candidate):** Replaces full 144-byte v5 snapshots (at 7 players) with a 56-byte fixed-order header (`14 B`) + actor records (`6 B/actor`, `u16` `1/32 px` coordinates with wall-contact valid-neighbor rounding, 16-bit sequence/watermark wrap), feeding identically into the standard decoder and validation rules. Drops 7-player ENet traffic to **`1,549.5 B/s`** (**−63.5%** vs v4 reference; **−46.5%** vs v5).

---

## 5. Corrected Latency Measurement & "One-Update-Late" Investigation

Phase 06D discovered that Phase 06C's analyzer silently dropped guest input observations lacking an exact host trace sequence match, producing an artificially low ~33 ms median. Recomputing across all cumulative acknowledgments (`change_ack_ms`, measured strictly on each guest's monotonic clock without inter-process subtraction) gives:
- **Overall cumulative latency across A, B, and C:** **P50 `66.3–66.6 ms`**, **P95 `66.9–83.4 ms`**, **P99 `83.2–116.9 ms`**.
- **One-update-late trace decomposition:** Splitting host residence (`receive -> apply -> send`) from transit (`tools/analyze_input_trace.py`) confirmed **identical authoritative `apply` time (~16.5 ms)** across v4, v5, and v7, and **100% of host-matched slow samples (`83.2–83.3 ms`) occurred after `host_send_tick`** (`transit` shifts from `~16.6 ms` to `~65.0 ms`, one snapshot interval). Rejected speculative prediction/rollback fixes because gameplay responsiveness is identical across all three protocols.

---

## 6. Reliability Closure (Phase 06F): Door Recovery & Convergence

- **Door Checkpoint Ack Defect (`networking/session.gd`):** Clients sent `door_ack` on `complete_delta (DOOR)` but omitted it when restoring `map_revision > 0` via `complete_state` checkpoint recovery, causing the host's 5 s `_awaiting_door_ack` timer to disconnect healthy recovered guests on both `v5` and `v7`. Adding `door_ack` emission inside `complete_state` resolved the defect while preserving stale-rev/digest rejection, duplicate safety, and real 5 s timeout disconnects (`30/30` checks in [tests/door_recovery_regression.gd](../tests/door_recovery_regression.gd); `4/4` UDP-fault door recovery runs under 5% loss & 350 ms burst).
- **Single-Process Graphical Convergence Trace:** Instrumented `tools/environment_rounds.gd` confirmed compact quantization error was only **`0.005–0.015 px` (`<= 0.045 px`)**. Failure in graphical single-process mode (`171.87 px`) reproduced identically on `v5` and `v7` due to synthetic 2 ms single-thread loopback RTT tripping ENet's throttle on `peer=1` while `complete_delta` advanced `tick` ahead of snapshots. Awaiting a post-idle `snapshot_received` tick resolved this cleanly across **6/6** repeated 4-round staged runs (`Facility → Bunker → Woods → Facility`, `--force-recovery`).

---

## 7. Corrected Phase 06F Benchmark Summary (Localhost)

Measurement layers are strictly separated (`ENet transport` != `Estimated IPv4 (+28 B/pkt)` != unmeasured `802.11 Wi-Fi airtime`).

| Scenario | Mean / Observed ENet Total (B/s) | Est. IPv4 (B/s) | Latency P50 / P95 / P99 (ms) | Pos Err (px) | Host Ticks/s | Frame P95 (ms) |
| --- | ---: | ---: | --- | ---: | ---: | ---: |
| **Reference v4 (7p Facility)** | **4,249.2** | 5,856–5,858 | 66.5–66.6 / 83.4 / 116.7–116.8 | 0.0000 | 60.00 | — |
| **Lossless v5 Default (7p Facility)** | **2,898.9** | 4,037–4,043 | 66.4 / 83.3–83.4 / 116.6–116.7 | 0.0000 | 60.00 | — |
| **Compact v7 Candidate (7p Facility)** | **1,549.5** | 2,684–2,685 | 66.4 / 67.2–83.1 / 116.3–116.7 | 0.0147–0.0151 | 60.00 | — |
| `compact-facility4` (4p) | **1,289.7** | 2,419.7 | 66.4 / 67.2 / 116.9 | 0.0155 | 60.00 | — |
| `compact-bunker10` (10p) | **1,739.6** | 2,885.1 | 66.3 / 67.0 / 67.1 | 0.0166 | 60.00 | — |
| `compact-rendered7` (7p full presentation) | **1,549.4** | 2,686.1 | 66.5 / 83.3 / 116.7 | 0.0147 | 60.00 | **17.197** |

- **UDP Impairment Matrix (`phase06f-faults.json`, 12/12 passed):** Under `0%`, `1%`, `3%`, `5%` seeded loss, `350 ms` burst interruption, and `120 ms` periodic downlink delay, `compact v7` achieved `1,840.8–1,913.2 B/s` vs `lossless v5` `3,111.1–3,221.3 B/s`, zero errors, zero recovery stalls, and `0.0139–0.0208 px` position error.

---

## 8. Rejected Approaches & Current Limitations

- **Rejected:** Disabling ENet congestion control, client-side prediction/rollback (unneeded added complexity and desync surface given `66 ms` P50 / `83 ms` P95 parity), and delta-compressed snapshots (would introduce baseline fragility under packet loss without outperforming replaceable compact keyframes).
- **Decision:** Retain **Lossless v5** as current default; keep **Compact v7** as **eligible release candidate** (`--compact-snapshots`) until physical LAN Wi-Fi trials pass on real devices.
- **Cross-Platform Android Port (Phase 08C):** Added shared `PlayerInput` abstraction (`ui/player_input.gd`), multitouch landscape overlay (`ui/screens/touch_controls.gd`), safe-area/cutout & virtual-keyboard responsive adaptation (`ui/screens/session_interface.gd`, `ui/screens/round_hud.gd`), OS pause/focus stop-intent flushing (`networking/session.gd`), and Android `arm64-v8a` Compatibility preset (`org.signallost.game`, UDP port `31853`, zero extra network packets for touch). Verified desktop 7-player `v5` network parity post-change (`2,892.3 B/s` mean ENet/client, `0.0 px` convergence error, `0.396 ms` host tick P95).
- **Limitations:** All controlled quantitative runs to date executed on localhost loopback (plus userspace UDP fault proxy); real 802.11 Wi-Fi airtime, physical multi-device playtest feel, remote Tailscale sessions, Windows binary execution, and physical/emulator Android runtime remain unvalidated until field testing.
- **Reproducibility:** Full commands, manifests, and raw JSON artifacts live in `benchmarks/results/phase-06e/`, `benchmarks/results/phase-06f/`, [BENCHMARK_RESULTS.md](BENCHMARK_RESULTS.md), [LAN_TEST_GUIDE.md](LAN_TEST_GUIDE.md), and [ANDROID_MULTIPLAYER_GUIDE.md](ANDROID_MULTIPLAYER_GUIDE.md).

## 9. Measurement boundaries

The measured reductions apply to the matched workloads and tested configurations. The study did not establish a global optimum. Input responsiveness, authoritative correctness, convergence, reliable events, and physical LAN reliability remain acceptance constraints.

- **Application payload** counts serialized game messages before ENet framing and compression.
- **ENet traffic** uses transport byte and packet counters. Report guest uplink, guest downlink, host aggregate, and packet frequency separately.
- **Estimated IPv4 traffic** adds 28 bytes of IPv4 and UDP headers per datagram under the stated assumptions.
- **Captured network traffic** uses a named interface and capture layer, such as summed packet IP lengths. There is no physical Wi-Fi capture in the Phase 06F figures.
- **Physical Wi-Fi airtime** also depends on link rates, retries, contention, and 802.11 overhead. It remains unmeasured.
- **Latency** distinguishes ENet transport RTT from game-level input-to-authoritative-acknowledgment time. Neither is a direct measure of display input-to-photon latency.

[Benchmark methodology](BENCHMARK_SPEC.md) · [Physical LAN test procedure](LAN_TEST_GUIDE.md).
