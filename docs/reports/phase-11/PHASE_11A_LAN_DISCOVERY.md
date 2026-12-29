# SIGNAL LOST — Phase 11A: Automatic LAN Discovery

**Status:** Implemented & verified on Linux (`master` working tree; physical Android–Linux & Windows–Linux hardware discovery tests pending)  
**Discovery Port:** `UDP 31854` (isolated from ENet gameplay `UDP 31853`)

---

## 1. Architecture Decision & Alternatives Evaluated

Three `PacketPeerUDP` models were evaluated for Signal Lost:

1. **Passive periodic host broadcasts (`host -> 255.255.255.255:31854`, client binds `31854`):** Rejected because multiple local client instances on one machine contend for `UDP 31854` (`ERR_CANT_CREATE` without `SO_REUSEPORT` in Godot `PacketPeerUDP`), and stateful client firewalls (UFW / Windows Defender) can drop unsolicited inbound broadcast datagrams.
2. **Client-initiated broadcast probe (`ephemeral -> broadcast:31854`) + rate-limited unicast host reply (`31854 -> client_ephemeral`) — CHOSEN:**
   - **Zero client port conflicts:** Clients bind ephemeral port `0`, allowing arbitrary concurrent clients/instances on one machine.
   - **Stateful firewall friendly on clients:** Outbound client probes open stateful return paths for unicast host responses.
   - **Android & multi-NIC friendly:** Sends probes to `255.255.255.255` plus every derived local IPv4 `/24` directed broadcast (`a.b.c.255`, excluding loopback, `169.254.0.0/16` link-local, and `100.64.0.0/10` CGNAT/Tailscale), with `127.0.0.1` optional for loopback testing.
   - **Zero idle traffic:** `0 B/s` when no client is on the Join screen; `0` packets during active gameplay or headless benchmarks (`Session.discovery_enabled` defaults to `false` and is enabled only in normal interactive `ui/main.gd` runs).
   - **Host port-conflict resilience:** If `UDP 31854` is already bound on the same machine, `LanDiscovery.start_host()` records a readable non-fatal status and leaves ENet gameplay hosting on `31853` and manual IP join completely functional.
   - **Host firewall requirement:** Like `UDP 31853`, Linux hosts running UFW must allow inbound `UDP 31854` (`sudo ufw allow 31854/udp`) for remote subnet peers to reach the host beacon responder.
- **Transport vs Payload Overhead:** `12 B` probe and `34 B` reply figures measure UDP application payload; IPv4 (`20 B`) + UDP (`8 B`) headers add `+28 B` per datagram (`40 B` probe / `62 B` reply at IPv4 layer).
- **Router / AP client isolation:** Public/guest Wi-Fi networks that filter L2 broadcast while permitting unicast can fall back to **Manual Connection** or `SL1-` connection codes; if AP client isolation blocks all peer-to-peer Wi-Fi traffic, manual IP connections are also blocked.

---

## 2. Bounded Discovery Protocol (`SLDR` / `SLDA`, Version `1`)

- **Probe Request (`SLDR`, exact `12` bytes):**
  - `[0..3]` ASCII `"SLDR"` | `[4]` version (`1`) | `[5..7]` reserved (`0`) | `[8..11]` probe nonce (`u32`)
- **Host Response (`SLDA`, `27..96` bytes):**
  - `[0..3]` ASCII `"SLDA"` | `[4]` version (`1`) | `[5]` lobby state (`0=OPEN`, `1=FULL`, `2=IN_GAME`, `3=CLOSING`)
  - `[6..7]` gameplay port (`u16`) | `[8..9]` wire protocol (`u16`) | `[10]` environment ID (`u8`)
  - `[11]` player count (`u8`) | `[12]` capacity (`u8`) | `[13]` UTF-8 host name length (`1..48`)
  - `[14..17]` echoed probe nonce (`u32`) | `[18..25]` random 64-bit `session_id` (`u64`) | `[26..]` sanitized host name UTF-8 bytes
- **Security & Validation:**
  - Connection endpoint is taken strictly from `udp.get_packet_ip()` + validated `gameplay_port`, never from an advertised IP inside the packet.
  - Strict validation drops empty, truncated, oversized (`> 96 B`), bad-magic, unsupported-version, invalid-environment, `players > capacity`, or control-character packets.
  - Host enforces per-source-IP reply cooldown (`350 ms`, max `32` tracked IPs) to prevent UDP amplification.
  - Exposes zero player roster lists, credentials, or OS metadata.

---

## 3. Files Changed

- [networking/lan_discovery.gd](../../../networking/lan_discovery.gd) — `LanDiscovery` UDP protocol codec, validation, rate-limited host responder, client scanner, and stale expiry (`4000 ms`).
- [networking/session.gd](../../../networking/session.gd) — `discovery_enabled` opt-in guard (benchmarks remain isolated), `discovery_changed` signal, host/solo/loopback gating, live metadata sync (`OPEN` / `FULL` / `IN_GAME`), and socket cleanup on `leave()` / `_exit_tree()`.
- [ui/main.gd](../../../ui/main.gd) — Enables `session.discovery_enabled = true` in interactive play (never in `*-bench` mode) and calls `session.discovery.shutdown()` in `quit_game()`.
- [ui/screens/session_interface.gd](../../../ui/screens/session_interface.gd) — Added **Nearby Expeditions** list, `Refresh` button, searching/empty states, compatible/incompatible/full/in-round badges, one-click `Join`, measured probe RTT display, and preserved **Manual Connection** fallback.
- [tests/lan_discovery_regression.gd](../../../tests/lan_discovery_regression.gd) — `48` automated unit, socket, conflict, UI, and manual-fallback checks.
- Documentation updates: `PHASE_10_PRODUCTION_READINESS_AUDIT.md`, `STABLE_RELEASE_SPEC.md`, `STABLE_RELEASE_ROADMAP.md`, `ARCHITECTURE.md`, `LAN_TEST_GUIDE.md`, `ANDROID_MULTIPLAYER_GUIDE.md`, `GAMEPLAY_GUIDE.md`, `PROGRESS.md`.

---

## 4. Verification & Measured Overhead

- **Automated LAN Discovery Suite (`tests/lan_discovery_regression.gd`):** `48/48` passed (`0` failures), covering valid/malformed/oversized packets, source-IP endpoint enforcement, deduplication, `4000 ms` staleness expiry, `CLOSING` removal, protocol mismatch UI state, `FULL`/`IN_GAME` badges, Solo Practice silence, port conflict handling, repeated host/leave cycles, and manual IP join fallback.
- **Measured Loopback Discovery Probe:** `elapsed_ms=0` (`< 2000 ms` target), `host_tx_bytes=34` per reply (`< 500 B/s` target even at maximum `1.2 s` polling rate: `~28.3 B/s` per active searching client, `0 B/s` idle/in-round), `client_tx_bytes=36` (`3` targets × `12 B`).
- **Graphical Localhost Verification:** `docs/screenshots/phase-11a-join-discovery.png` (`910×698`, Mesa Intel Compatibility renderer) rendered `HostAlpha · The Containment Facility · 1/10 players · Open · 9 ms` with one-click `Join` (`admitted=true`).
- **Full Regression Pass:** All `19` Godot regression suites and `12/12` Python unit tests passed (`0` failures); existing ENet gameplay wire format and steady-state replication are unchanged.

---

## 5. Known Limitations & Pending Physical Acceptance

- **Firewall rules:** Linux hosts using UFW must allow `UDP 31854` alongside `UDP 31853`.
- **Router / AP client isolation:** See Section 1 above for L2 broadcast filtering vs full AP client isolation behavior.
- **Pending Physical Tests:** Physical Android–Linux and Windows–Linux LAN discovery tests on real hardware remain pending (see [LAN_TEST_GUIDE.md](../../LAN_TEST_GUIDE.md)).
