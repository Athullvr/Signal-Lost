# SIGNAL LOST — Networking Reference

**Transport:** Godot `4.7.2.stable` `ENetMultiplayerPeer` over UDP (`port 31853`, `server_relay = false`, `channel_limit(5)`).

## Wire Protocol Versions (`networking/protocol.gd`)

| Version | Mode | ENet Compression | Input Policy | Snapshot Payload (7p) | Status |
| --- | --- | --- | --- | --- | --- |
| `v1`–`v3` | Historical benches | Off | 30 Hz | Full `16 + 16N + 12` B | Frozen bench regression |
| `v4` (`--reference`) | Complete reference | Off | 30 Hz (`16 B` + `4 B` round) | Full `144 B` | Comparison baseline |
| **`v5` (Default)** | **Production** | `COMPRESS_RANGE_CODER` | Change + 2 repeats, `10 Hz` keepalive | Full `144 B` | **Production default** |
| **`v7` (`--compact-snapshots`)** | **Release candidate** | `COMPRESS_RANGE_CODER` | Same as v5 | **Compact `56 B`** (`14 B` + `6 B × 7`) | **Phase 07 Wi-Fi candidate** |

Peers reject mismatched versions during the explicit `"hello"` handshake (`"Protocol mismatch..."`). Note that a compressed/uncompressed mismatch prevents ENet handshake completion and triggers the client join timeout cleanly.

## Channel Allocation
- **Channel 1 (`unreliable_ordered`):** Client intent packets (`sequence u32`, `dir_x/y f32`, `flags u32`). Host tracks `_intent_sequences[id]` and expires stale inputs after `250 ms` of simulation ticks.
- **Channel 2 (`unreliable_ordered`):** Replaceable authoritative snapshots emitted at `20 Hz` from the `60 Hz` fixed simulation loop. Compact v7 encodes coordinates as `u16` (`1/32 px`, max `~2,047 px`) with valid-tile neighbor rounding (`<= 0.0442 px` theoretical bound) and expands back into the identical v5 validation pipeline.
- **Channel 3 (`reliable`):** Roster/lifecycle changes, world digest verification (`SHA-256`), compact binary `DeltaKind` events (`STATION_RATE`, `STATION_COMPLETE`, `EXIT_HOLD`, `LAMP`, `BLACKOUT`, `DOOR`), `complete_state` checkpoints, and `door_ack` confirmations.

## Recovery & Scheduling Safeguards
- **Durable gap detection:** Future snapshot watermark or revision pauses pose application (`door_recovery_frozen`), holds latest `_future_pose`, and requests `"complete_recover"` after `250 ms` (rate-limited `1/s`).
- **Door checkpoint recovery (Phase 06F fix):** Guest `complete_state` recovery with `map_revision > 0` emits `door_ack(round_id, map_revision, map_digest)` back to the host, clearing `_awaiting_door_ack` on matched `(round_id, rev, digest)` while preserving 2 s resends and 5 s timeout kicks for unresponsive clients.
- **Window pacing:** Unfocused guests and active hosts disable VSync while `Engine.max_fps = 60` prevents compositor throttling stalls.
