# SIGNAL LOST — Phase 11D: Remote Multiplayer Connectivity Research

**Status:** Research & Architectural Decision Complete (no production remote connectivity implemented)  
**Baseline:** `master` (`2613ed6` + Phase 11A–11C local worktree), Godot `4.7.2.stable.arch_linux.ed1daf0bf`

---

## 1. Current Baseline

- **Automatic LAN Discovery (`Phase 11A/11B`):** `LanDiscovery` (`SLDR`/`SLDA`, `UDP 31854`) discovers same-subnet lobbies (`0 B/s` idle, `34 B` reply payload, RFC1918 private-only directed broadcast, global `12/s` + `350 ms` per-IP rate limits).
- **Direct IPv4/IPv6 & `SL1-` Codes (`Phase 11B`):** `Endpoint.parse()` supports IPv4, `IPv4:port`, `[IPv6]:port`, Tailscale `100.64.0.0/10`, and offline Base32 + CRC-16 `SL1-` codes. Runtime IPv6 `::1` ENet handshake verified (`bind_err=OK`, `connected=true`).
- **Diagnostics & Admission (`Phase 11C`):** `ConnectionDiagnostics` tracks 8 stages, 14 categories, explicit `["reject", reason]` over Channel 3, and privacy-redacted local clipboard export (updated in Phase 11D follow-up to redact IPv6 literals, `SL1-` codes, and tokens/credentials; `36/36` checks pass).
- **Tailscale:** Works externally today (`100.64.0.0/10` detected in lobby with **Copy Virtual Code**), but requires every player to install, authenticate, and authorize device sharing.

---

## 2. Remote Connectivity Problem & Network Topologies

| Network Topology | Current Behavior in Signal Lost | Why `SL1-` Alone Fails |
| :--- | :--- | :--- |
| **Public IPv4 / Port-Forwarded Router** | **Works** if UDP `31853` is forwarded and host firewall allows it. | Requires manual router configuration. |
| **Ordinary Residential NAT (Cone / EIM)** | **Fails** inbound ENet `31853` unless UPnP or hole punching maps the port. | `SL1-` encodes local/private IP or unmapped port; router drops unsolicited inbound UDP. |
| **Double NAT / Carrier-Grade NAT (CGNAT) / 4G–5G** | **Fails** direct inbound connections and UPnP (router lacks public IPv4). | Carrier NAT sits upstream of home router; port forwarding & UPnP cannot open carrier NAT. |
| **Endpoint-Dependent (Symmetric) NAT** | **Fails** standard STUN port prediction (`PacketPeerUDP` -> ENet port mismatch). | External mapped port changes per destination `(ip, port)`; requires relay or `ENetConnection` socket punch. |
| **Restrictive / Corporate / AP-Isolated Wi-Fi** | **Fails** if peer-to-peer UDP or high ephemeral UDP ports are blocked. | Only outbound HTTPS/TURN-TCP/relay or VPN escapes restrictive firewalls. |
| **Public IPv6** | **Works** if both peers have global IPv6 and host firewall permits `UDP 31853` (ENet IPv6 verified on `::1`). | Many mobile/ISP networks still lack symmetric IPv6 or block unsolicited inbound IPv6 in CPE firewalls. |
| **Tailscale / Virtual LAN** | **Works** (`v0.9.1` remote play confirmed), including through DERP relays. | External app install + tailnet ACL/sharing onboarding friction. |

**Separation of Concerns:** *Endpoint sharing* (`SL1-`) != *session discovery* (`UDP 31854`) != *rendezvous/signaling* (exchanging candidate addresses) != *NAT traversal* (UPnP / UDP hole punching) != *relaying* (TURN / DERP forwarding traffic when direct UDP fails).

---

## 3. Candidate Technologies Evaluated (Primary Sources)

| Technology | License / Maintainer | Platform Support | Key Limitations & Operational Reality |
| :--- | :--- | :--- | :--- |
| **Godot `UPNP` (IGD / NAT-PMP)** | MIT (Godot Engine core) | Linux, Windows, Android | Fails on CGNAT, Double NAT, university/enterprise Wi-Fi, or disabled router IGD; must be **opt-in & time-bounded** (never automatic on LAN). |
| **UDP Hole Punching via `ENetConnection.socket_send()`** | MIT (Godot 4.7.2 + ENet) | Linux, Windows, Android | Zero GDExtension needed, preserves `v5`/`v7`. Fails when **both** peers are behind Endpoint-Dependent (Symmetric) NAT or strict UDP firewalls; requires a lightweight rendezvous server. |
| **STUN + `PacketPeerUDP`** | RFC 5389 / 8489 | All | **Cannot** share socket with `ENetMultiplayerPeer` (verified in Godot 4.7.2); separate socket port fails on Symmetric NAT. |
| **`libjuice`** (`paullouisageneau/libjuice`) | MPL-2.0 (C library) | Linux, Windows, Android | Full ICE/STUN/TURN agent, but requires C/GDExtension native builds for 3 platforms and cannot drive `ENetMultiplayerPeer` directly without custom `MultiplayerPeer` adapter. |
| **Valve `GameNetworkingSockets`** | BSD-3-Clause (`ValveSoftware`) | Linux, Windows, Android | Production-grade encryption + ICE/STUN/TURN, but requires C++ GDExtension, replaces ENet wire stack, and still requires self-hosted signaling + TURN servers outside Steam. |
| **Self-Hosted `coturn` (TURN/STUN)** | BSD-3-Clause (`coturn`) | Server (Linux) | Open-source software is free, **bandwidth & VPS hosting are not** (relays 100% of fallback gameplay bytes). |
| **Tailscale (External WireGuard Mesh)** | BSD-3-Clause client + proprietary control plane | Linux, Windows, Android | Free Personal tier supports up to 6 users / unlimited devices for non-commercial personal use; external install & tailnet sharing friction; not embeddable without commercial licensing. |

---

## 4. Godot 4.7.2 & ENet Compatibility (Verified Experiments)

Executed `scratch/probe_enet_api.gd` and `scratch/exp_enet_socket.gd` against Godot `4.7.2.stable.arch_linux.ed1daf0bf`:
1. **Socket Ownership (`EXP1`):** `ENetMultiplayerPeer.create_server(31890)` succeeded; `PacketPeerUDP.bind(31890, "*")` immediately failed with `Unavailable`. **Godot `PacketPeerUDP` and `ENetMultiplayerPeer` cannot share a bound UDP socket**, and `ENetConnection` has no method to adopt an existing `PacketPeerUDP` handle.
2. **Raw Punch-Through on Live ENet Socket (`EXP2`):** `ENetMultiplayerPeer.get_host()` returns `ENetConnection`. Calling `enet_conn.socket_send("127.0.0.1", 31891, "PUNCH_PROBE")` from an active `ENetMultiplayerPeer` client delivered `1` raw UDP packet (`PUNCH_PROBE`) to the rendezvous `PacketPeerUDP` listener.
3. **Critical API Gap (`ENetConnection`):** `ENetConnection` exposes `socket_send()` and `get_local_port()`, **but has no `socket_recv()`** for non-ENet packets. Therefore, STUN responses cannot be read directly from `ENetConnection`; instead, a **lightweight UDP rendezvous responder** can observe the `ENetConnection.socket_send()` source `(ip, port)` and return it to peers over HTTPS/WebSocket signaling.
4. **`UPNP` Class (`EXP3`):** `ClassDB.class_exists("UPNP")` is `true` and instantiates cleanly in Godot `4.7.2`.

---

## 5. Infrastructure, Cost & Relay Bandwidth Estimation

### 5.1 Infrastructure Options
- **A. Zero Infrastructure (Current + Opt-In UPnP + IPv6):** `$0/mo`, zero vendor lock-in; works on public IPv4/IPv6 and UPnP-enabled residential NAT; fails on CGNAT, Double NAT, and disabled UPnP.
- **B. Lightweight Rendezvous / Signaling Only (Cloudflare Workers / Free VPS):** `$0/mo` within Cloudflare Workers Free Tier (`100,000` req/day, `10 ms` CPU) + minimal stateless UDP echo endpoint (needs a tiny `$0–$5/mo` always-free/micro VPS such as Oracle Always Free ARM or Fly/VPS for raw UDP port observation). Solves Cone NAT + most residential NATs; still fails on dual Symmetric NAT (~10–20% of mobile/CGNAT topologies).
- **C. Rendezvous + TURN/UDP Relay Fallback (`coturn` / custom relay):** Solves ~99%+ of NATs/firewalls, **but cannot be guaranteed at `$0/mo`** once traffic grows due to VPS egress costs (`~$5–$20+/mo`).
- **D. Third-Party Platform (Steamworks SDR):** Free for Steam releases, locks out standalone itch.io/Android/direct builds.
- **E. External Tailscale:** `$0` for personal 6-user tailnets, zero hosting cost to developer, high onboarding friction.

### 5.2 Relay Bandwidth Estimation (8-Minute = `480 s` Rounds)
*(Extrapolated from localhost `v5` `2,873.0 B/s` and `v7` `1,549.5 B/s` 7p benchmarks; **not** measured internet traffic. Assumes `~50` UDP datagrams/s/remote client = `+28 B` IPv4+UDP header overhead per datagram, and `Relay Total = Ingress + Egress = 2 × Host Aggregate`.)*

| Crew Size (`N`) | Protocol | Est. Host Aggregate ENet | UDP/IPv4 Overhead | Relay Traffic / 8-min Round (In+Out) | 100 Rounds / mo | 1,000 Rounds / mo | 10,000 Rounds / mo |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **2p** (`1` guest) | `v5` | `~2.87 KB/s` | `~1.40 KB/s` | `~4.1 MB` | `~0.41 GB` | `~4.1 GB` | `~41 GB` |
| **4p** (`3` guests) | `v5` | `~8.62 KB/s` | `~4.20 KB/s` | `~12.3 MB` | `~1.23 GB` | `~12.3 GB` | `~123 GB` |
| **7p** (`6` guests) | `v5` | **`17.24 KB/s`** | `~8.40 KB/s` | **`~24.6 MB`** | **`~2.46 GB`** | **`~24.6 GB`** | **`~246 GB`** |
| **10p** (`9` guests) | `v5` | `~25.86 KB/s` | `~12.60 KB/s` | `~36.9 MB` | `~3.69 GB` | `~36.9 GB` | `~369 GB` |
| **7p** (`6` guests) | `v7` | **`~9.30 KB/s`** | `~8.40 KB/s` | **`~17.0 MB`** | **`~1.70 GB`** | **`~17.0 GB`** | **`~170 GB`** |

*(Even with `v7`, `10,000` 7p relayed rounds/month consume `~170 GB` of relay egress, exceeding typical free tiers and demonstrating why relay must be an optional fallback rather than default.)*

---

## 6. Security & Privacy Analysis

- **Connection Code vs Authentication:** `SL1-` codes provide CRC-16 typo detection only; unauthorized access on public/punched endpoints requires an **optional session passcode / join token** checked in Channel 3 `["hello", ...]` (or signaling room secret).
- **IP Exposure & Relay Abuse:** P2P listen-server architecture inherently exposes the host IP to connected peers; signaling rooms must use short TTLs (`<= 10 min`), rate limits per IP, and zero unauthenticated UDP reflection (signed room tokens on `SLDR`/punch probes).
- **Opt-In UPnP Guardrails:** Router port mapping must be **explicitly opt-in** (disabled by default), lease-bounded where supported, and immediately deleted (`delete_port_mapping`) on lobby close or `quit_game()`.
- **Phase 11C Diagnostic Redaction Follow-Up:** Fixed [connection_diagnostics.gd](../../../networking/connection_diagnostics.gd) `redact_text()` to also strip IPv6 literals, `SL1-` connection codes, and `Bearer`/`tskey-`/`password=`/`token=` strings (`36/36` checks in `connection_diagnostics_regression.gd`).
