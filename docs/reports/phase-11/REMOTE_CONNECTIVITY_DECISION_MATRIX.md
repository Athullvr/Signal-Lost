# SIGNAL LOST — Remote Connectivity Decision Matrix

Weights reflect Signal Lost's core constraints: **offline LAN independence**, **zero mandatory paid infrastructure**, **ENet `v5`/`v7` compatibility**, and **Linux/Windows/Android parity**.  
Scale: `1` (Poor) to `5` (Ideal).

| Criterion | Weight | A. Zero Infra (Direct + Opt-In UPnP + IPv6) | B. Lightweight Rendezvous + ENet `socket_send` Punch | C. Rendezvous + Always-On Managed Relay | D. Steam `GameNetworkingSockets` (SDR) | E. External Tailscale (Current Remote Fallback) |
| --- | ---: | :---: | :---: | :---: | :---: | :---: |
| **Connection Success Across Realistic NATs** | `15%` | 2 *(fails CGNAT/Sym)* | 4 *(fails dual-Sym)* | 5 *(~99%+)* | 5 *(SDR)* | 5 *(DERP fallback)* |
| **User Onboarding Friction** | `15%` | 3 *(manual port/UPnP)* | 4 *(room code)* | 5 *(1-click room code)* | 5 *(Steam invites)* | 2 *(external app + ACL)* |
| **Linux / Windows / Android Parity** | `10%` | 5 | 5 *(pure GDScript)* | 3 *(needs custom relay/TURN)* | 2 *(non-Steam Android/itch)* | 4 *(Android app needed)* |
| **ENet `v5`/`v7` Compatibility** | `15%` | 5 | 5 *(zero wire change)* | 2 *(tunnel/proxy needed)* | 1 *(replaces ENet)* | 5 *(transparent WireGuard)* |
| **Added Latency** | `10%` | 5 *(0 ms)* | 5 *(direct P2P)* | 3 *(relay hop)* | 4 | 4 *(direct) / 2 (DERP)* |
| **Added Bandwidth** | `5%` | 5 | 5 | 4 *(tunnel framing)* | 4 | 4 *(WireGuard header)* |
| **Implementation Complexity** | `10%` | 5 *(minimal)* | 3 *(signaling + punch)* | 2 *(relay + auth + quotas)* | 1 *(C++ GDExtension)* | 5 *(already supported)* |
| **Operating Cost (`$0` target)** | `10%` | 5 (`$0`) | 4 (`$0–$5/mo` VPS) | 1 (`$5–$50+/mo` egress) | 3 *(Steam app fee)* | 5 (`$0` personal tier) |
| **Security & Abuse Resistance** | `5%` | 4 | 4 *(room passcode)* | 3 *(relay DoS risk)* | 5 | 5 *(WireGuard keys)* |
| **Offline LAN Independence** | `5%` | 5 | 5 | 5 | 4 | 5 |
| **Weighted Total (`/ 5.00`)** | **100%** | **4.15** | **4.40** | **3.55** | **3.25** | **4.25** |

---

## Key Conclusions

1. **No zero-cost client-only technique solves Symmetric/Double/CGNAT without a relay:** Under dual Endpoint-Dependent NAT or strict UDP firewalls, **only** an intermediate relay (TURN, custom UDP forwarder, Steam SDR, or Tailscale DERP) can forward traffic.
2. **Primary Near-Term Choice (`v1.0.0`):** **Option A (Opt-In UPnP + IPv6 Direct)** paired with **Option E (Documented Tailscale Fallback)** scores **`4.15–4.25`**, costs **`$0/mo`**, preserves 100% of ENet `v5`/`v7` and offline LAN, and introduces zero external server failure modes for `v1.0.0`.
3. **Post-`v1.0.0` / `v1.1` Internet Upgrade:** **Option B (Stateless UDP Rendezvous + `ENetConnection.socket_send()` Hole Punching)** scores highest (**`4.40`**) without replacing ENet or adding GDExtensions, and can be layered cleanly onto `Session` once a minimal community/self-hosted rendezvous endpoint is desired.
