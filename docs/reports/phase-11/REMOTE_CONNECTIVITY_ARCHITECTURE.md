# SIGNAL LOST — Recommended Remote Connectivity Architecture

## 1. Architectural Decision: Staged Zero-Cost Strategy

- **For `v1.0.0` Stable (Mandatory Scope):**
  1. **Primary Offline & LAN Path:** Automatic `UDP 31854` LAN Discovery (`Phase 11A`) + `SL1-` Connection Codes (`Phase 11B`) + Structured Diagnostics (`Phase 11C`).
  2. **Zero-Cost Remote Option (Phase 11E — Opt-In Only):** Explicit opt-in **UPnP port mapping** (`UPNP` built into Godot `4.7.2`, disabled by default, time-bounded lease, deleted on lobby close/`quit_game()`) + **IPv6 Direct** (`[IPv6]:31853` / `SL1-` IPv6 codes) + **Optional Session Passcode** for internet-exposed lobbies.
  3. **Symmetric/CGNAT Fallback:** Existing **Tailscale (`100.64.0.0/10`)** workflow with **Copy Virtual Code** and streamlined in-app guidance.
- **For Post-`v1.0.0` (`v1.1` Optional Internet Update):**
  - Layer **Stateless UDP Rendezvous + `ENetConnection.socket_send()` Hole Punching** (Option B) behind a lightweight self-hostable signaling/echo service (`$0–$5/mo`) without modifying ENet `v5`/`v7` gameplay packets or adding C++ GDExtensions.
  - **Why deferred from `v1.0.0` mandatory gates:** Maintaining external internet rendezvous/relay servers introduces operational uptime, abuse/DoS mitigation, and recurring bandwidth costs (`~24.6 MB` per 7p `v5` round if relayed) that are unnecessary to ship a rock-solid offline LAN + cross-platform `v1.0.0` release.

---

## 2. Target User Experience & Required Changes

```mermaid
flowchart TD
    Host["Host clicks Create Lobby"] --> Opt{"Remote Play Mode?"}
    Opt -->|"LAN Only (Default)"| LAN["Bind 0.0.0.0:31853 + LAN Discovery 31854"]
    Opt -->|"Opt-In UPnP"| UPNP["Async/bounded UPNP.add_port_mapping(31853) -> Show Public SL1- Code"]
    Opt -->|"Virtual LAN (Tailscale)"| TS["Detect 100.64.0.0/10 -> Copy Virtual Code"]
    LAN --> Cleanup["Delete UPnP lease + close sockets on leave()/quit()"]
    UPNP --> Cleanup
```

- **Code Changes Needed in Phase 11E (Small, Isolated):**
  1. `networking/upnp_mapper.gd`: Non-blocking threaded/bounded `UPNP` discovery + `add_port_mapping(31853, 31853, "SIGNAL LOST", "UDP", 3600)` + guaranteed `delete_port_mapping` on `leave()`/`_exit_tree()`.
  2. `ui/screens/session_interface.gd`: Explicit opt-in `"Enable UPnP port forwarding (internet)"` checkbox (default `false`) + optional lobby passcode field.
  3. `networking/session.gd`: Optional passcode check in `_admission_error()` (preserving existing 3-element `["hello", wire, name]` default when no passcode is set, or 4th optional element).

---

## 3. Security Model & Limitations

- **Zero Automatic Exposure:** Gameplay port `31853` is **never** automatically mapped via UPnP without explicit host opt-in.
- **Passcode Protection:** Internet-exposed lobbies should prompt the host to set a lobby passcode so random port scanners cannot join an open `SL1-` port.
- **Known Trade-Off:** Users behind **both** CGNAT/Symmetric NAT *and* unable to use IPv6 must continue using **Tailscale** (or a future optional `v1.1` rendezvous/relay service) for cross-internet play.
