# SIGNAL LOST — Phase 11B: Connection Codes, Endpoint Parsing & Discovery Hardening

**Status:** Implemented & verified on Linux (`master` working tree; physical Android & Windows hardware checks pending)

---

## 1. Phase 11A Discovery Hardening (`networking/lan_discovery.gd`)

Inspected and hardened the following Phase 11A behaviors:
- **Subnet-Mask Handling & Private-Only Directed Broadcasts:** Godot `IP.get_local_interfaces()` does not expose netmasks; `LanDiscovery.broadcast_targets()` now accepts an optional `subnet_masks` map (`(host & mask) | ~mask`), restricts `/24` fallback broadcasts strictly to **RFC 1918 private LAN** ranges (`10/8`, `172.16/12`, `192.168/16`), and skips public routable IPv4s, `127/8`, `169.254/16`, and `100.64/10` CGNAT/Tailscale.
- **Per-Source & Global Rate Limiting + Bounded Storage:** Added `GLOBAL_MAX_REPLIES_PER_SEC = 12` sliding-window cap alongside per-IP cooldown (`350 ms`). Stale rate-limit entries (`>= 1400 ms`) are pruned before evicting only the oldest entry at `MAX_RATE_ENTRIES = 32`, avoiding mass-eviction burst bypasses.
- **Local-Peer Source Filtering:** `is_local_discovery_peer(src_ip)` drops discovery requests originating from public routable IPs so `UDP 31854` cannot act as an open internet responder/amplifier.
- **Payload vs Transport Overhead:** `SLDR` (`12 B`) and `SLDA` (`27–96 B`, observed `34 B`) are UDP application payloads; IPv4 (`20 B`) + UDP (`8 B`) adds `+28 B` per datagram (`40 B` probe / `62 B` reply at IPv4 layer).
- **AP Client Isolation Clarification:** Manual IP / connection codes help when an AP filters L2 broadcast while permitting L3 unicast; if AP client isolation blocks all peer-to-peer Wi-Fi traffic, manual IP connections are also blocked.

---

## 2. Offline Connection Code Format (`SL1-`, `networking/endpoint.gd`)

- **Structure:** `SL1-` + uppercase RFC 4648 Base32 (`A-Z2-7`, grouped in 4-character blocks) encoding:
  - `1 B` format version (`1`) | `1 B` address family (`1 = IPv4`, `2 = IPv6`) | `4 B` IPv4 or `16 B` IPv6 | `2 B` big-endian port (`1..65535`) | `2 B` CRC-16/CCITT (`0x1021`, init `0xFFFF`).
  - **IPv4 code length:** `10 B` = `16` Base32 chars (`SL1-XXXX-XXXX-XXXX-XXXX`).
  - **IPv6 code length:** `22 B` = `36` Base32 chars.
- **Properties & Non-Goals:**
  - Case- and separator-tolerant on decode (`sl1 ...` or `SL1-...` accepted); zero `0`/`1`/`8`/`9` characters in the alphabet.
  - CRC-16 detects accidental typos/corruption (**not** cryptographic authentication or encryption).
  - Contains no credentials, player lists, or metadata; **works 100% offline with zero servers/APIs**; does **not** provide NAT traversal, firewall bypass, or VPN connectivity.

---

## 3. Unified Endpoint Parser & Host/Join UI

- **Parser (`Endpoint.parse()`):** Accepts IPv4 (`192.168.1.24`), `IPv4:port`, Tailscale IPv4 (`100.64.x.y:port`), bare IPv6 (`::1`), bracketed `[IPv6]:port`, and `SL1-` codes with whitespace trimming. Rejects empty/oversized (`>128`) inputs, control chars, `0.0.0.0`/`::`, hostnames, ports outside `1..65535`, ambiguous unbracketed IPv6, corrupted checksums, unsupported `SL<n>-` versions, and conflicting explicit vs separate ports.
- **Host Lobby (`ui/screens/session_interface.gd`):** Added **Copy Address** (`IP:port`), offline **Connection Code** (`SL1-...` + **Copy Code**), and **Copy Virtual Code** alongside the Tailscale/CGNAT readout (`100.64.0.0/10`), keeping unrelated/loopback interfaces hidden.
- **Join Screen:** Supports **Nearby Expeditions** LAN discovery, pasteable `IP:port` / `SL1-` codes (auto-syncing the port field when unedited, flagging conflicts if manually overridden), inline validation messages, and **Manual Connection** fallback.

---

## 4. Files Changed

- [networking/endpoint.gd](../../../networking/endpoint.gd) — `Endpoint` parser and `SL1-` encoder/decoder.
- [networking/lan_discovery.gd](../../../networking/lan_discovery.gd) — Subnet-aware private directed broadcasts, global + per-IP rate limiting, stale eviction, and local-peer source filter.
- [networking/session.gd](../../../networking/session.gd) — Added `join_endpoint()` helper using `Endpoint.parse()`.
- [ui/screens/session_interface.gd](../../../ui/screens/session_interface.gd) — Host lobby address + code copy controls, virtual LAN code copy, and unified Join endpoint/code validation.
- [tests/endpoint_connection_regression.gd](../../../tests/endpoint_connection_regression.gd) & [tests/lan_discovery_regression.gd](../../../tests/lan_discovery_regression.gd).
- Documentation updates: `PHASE_11A_LAN_DISCOVERY.md`, `ARCHITECTURE.md`, `LAN_TEST_GUIDE.md`, `ANDROID_MULTIPLAYER_GUIDE.md`, `STABLE_RELEASE_ROADMAP.md`, `PROGRESS.md`.

---

## 5. Verification & Benchmark Sanity

- **Endpoint & Connection Code Suite (`tests/endpoint_connection_regression.gd`):** `40/40` passed (`0` failures), including live localhost ENet host+guest connections via `127.0.0.1:31862` and `SL1-` connection code (`31863`).
- **Hardened LAN Discovery Suite (`tests/lan_discovery_regression.gd`):** `51/51` passed (`0` failures), verifying subnet mask derivation, public-IP rejection, global rate cap (`12/s`), and live probe (`34 B` host reply).
- **Full Regression Suites:** All `20` Godot regression suites and `12/12` Python unit tests passed (`0` failures).
- **7-Player `v5` Sanity Benchmark (`tools/arena_bench.py`, `complete`, 7p, 3 s warmup + 10 s active):** Passed all checks (`0` errors, `0.0 px` convergence error, `0.424 ms` host tick P95, `3,422.2 B/s` peak client ENet; `0` discovery impact).
- **Graphical Evidence:** [phase-11b-host-lobby.png](../../screenshots/phase-11b-host-lobby.png) and [phase-11b-join-screen.png](../../screenshots/phase-11b-join-screen.png).
- **Remaining Limitations:** Physical Android clipboard/keyboard and native Windows UI tests remain pending.
