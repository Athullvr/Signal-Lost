# SIGNAL LOST — v1.0.0 Stable Release Roadmap

> **Isolation & Release Policy:** Ongoing `v1.0.0` development is isolated on local branch `development/stable-v1`. Published `v0.9.1` (interview submission) and `v0.9.0` tags/assets, public `master`, and `README.md` remain frozen. Local Network stays the default offline-capable hosting mode, internet connectivity remains optional/independent without automatic port exposure, and no commit, push, merge into `master`, or release publication occurs without explicit owner approval.

This roadmap sequences all remaining work from **`v0.9.1`** (`master` @ `2613ed6`) to **`v1.0.0` Stable** across five dependency-ordered phases (**Phases 11–15**).

```mermaid
flowchart LR
    P10["Phase 10: Audit & Spec (Done)"] --> P11["Phase 11: Seamless Connectivity"]
    P11 --> P12["Phase 12: Networking & Reliability"]
    P12 --> P13["Phase 13: Gameplay & Presentation"]
    P11 --> P14["Phase 14: Cross-Platform & Release Eng"]
    P13 --> P14
    P14 --> P15["Phase 15: Physical Wi-Fi & v1.0.0 Acceptance"]
```

---

## Phase 11 — Seamless Multiplayer Connectivity

**Goal:** Eliminate raw IP friction on LAN while preserving zero-cost offline operation.

| Milestone | Scope | Measurable Success Criteria |
| :--- | :--- | :--- |
| **11.1 LAN Discovery Beacon** | Host answers lightweight UDP discovery probes on `UDP 31854` (`PacketPeerUDP`, `SLDR`/`SLDA`) with host name, environment, player count/capacity, and wire version; Join UI lists discovered lobbies live under **Nearby Expeditions**. | **Implemented & Hardened (`Phase 11A/11B`):** `51/51` automated checks + graphical 2-peer discovery verified (`< 2 s` discovery, `4 s` stale expiry, `34 B` host reply, private-only directed broadcasts, global + per-IP rate cap); physical Android–Linux & Windows–Linux hardware check pending. |
| **11.2 `IP:port` & Room Codes** | Single-field `IP:port` parsing (`192.168.1.5:31853`, `[::1]:31853`), plus offline reversible `SL1-` Base32 + CRC-16 connection codes (`Copy Address` / `Copy Code` / `Copy Virtual Code`). | **Implemented (`Phase 11B`):** `40/40` unit & live localhost ENet connection checks + Host/Join graphical captures verified (`0` broken links); physical Android clipboard/keyboard check pending. |
| **11.3 Host Socket & Firewall Diagnostics** | `ConnectionDiagnostics` lifecycle stages (`Validating` -> `Connected`/`Failed`/`Cancelled`), 14-category taxonomy, confirmed vs uncertain timeout separation, Retry/Cancel, redacted **Copy Diagnostics**, and Linux/Windows/Android/Tailscale guidance. | **Implemented (`Phase 11C`):** `33/33` automated checks (including IPv6 `::1` ENet verification), failure UI captures, and matched 3-trial 7-player `v5` parity verified; physical Windows & Android device UI checks pending. |
| **11.4 Zero-Cost Remote NAT Option *(Deferred Post-`v1.0.0`)*** | **Researched (`Phase 11D`):** Evaluated UPnP/NAT-PMP, `ENetConnection.socket_send()` hole punching, `libjuice`, `GameNetworkingSockets`, `coturn`, and Tailscale. **Decision:** Integrated internet hosting, UPnP, rendezvous, and relays are deferred beyond `v1.0.0` unless explicitly authorized; offline LAN (`Phase 11E` accepted on localhost/Linux) + external Tailscale fallback remain the `v1.0.0` connectivity baseline (`v0.9.2` tracked strictly as an internal dev milestone, not a public release). | Post-`v1.0.0` optional update. |

---

## Phase 12 — Networking Performance and Reliability

**Goal:** Harden session continuity, crash diagnostics, and physical Wi-Fi protocol readiness.

| Milestone | Scope | Measurable Success Criteria |
| :--- | :--- | :--- |
| **12.1 Mid-Round Reconnect Grace Window** | Replace permanent mid-round kick with a configurable grace window (e.g., `30 s`) allowing a dropped peer (matching name/token) to rejoin and restore via `complete_state` checkpoint. | Automated loopback & UDP-fault regression tests prove a peer dropped for 3–10 s reconnects cleanly with matching map revision and objectives. |
| **12.2 Crash & Endurance Diagnostics** | Structured error/exception logging to `user://logs/` alongside `user://lan-telemetry/`, plus resolving the Phase 07A.2 7-player endurance host-drop gap. | 8-minute 7-player rendered-host endurance passes `3/3` consecutive trials with `0` unexpected disconnects. |
| **12.3 Protocol `v5` / `v7` Wi-Fi Evaluation** | Prepare matched `v5` vs `v7` field comparison harness and promotion criteria; keep `v5` default until physical Wi-Fi passes. | Field summary script cleanly compares `v5` and `v7` bandwidth, RTT, and position convergence without modifying wire stability. |

---

## Phase 13 — Gameplay and Presentation

**Goal:** Close solo, small-crew, replayability, and accessibility gaps for standalone players.

| Milestone | Scope | Measurable Success Criteria |
| :--- | :--- | :--- |
| **13.1 Solo Practice & 2–3p Tuning** | Direct Solo Practice launch option, solo-friendly relay pacing (`<= 10 s`), instant solo capture resolution, and dedicated 2–3 player scaling adjustments. | Solo Practice and 2-player automated/manual rounds complete cleanly without multiplayer-lobby artifacts. |
| **13.2 Environment & Objective Polish** | Add light environment-specific tactical modifiers (e.g., Bunker blast-door acoustics/chokepoints, Woods sightline/fog density) while preserving deterministic seeds and performance. | All 3 maps feel distinct in playtests while passing `selection`, `multi_environment`, and `procedural` regression suites. |
| **13.3 Accessibility Baseline** | Keybinding remapping UI (`user://controls.cfg`), UI scale selector (`100% / 115% / 130%`), colorblind-friendly status shapes/icons, and optional visual audio captions (`[Hunter nearby]`, `[Low battery]`). | All settings persist across restarts, pass `interface_regression`, and never obstruct mobile `TouchControls`. |

---

## Phase 14 — Cross-Platform Acceptance and Release Engineering

**Goal:** Automate quality gates and complete native Windows + physical Android verification.

| Milestone | Scope | Measurable Success Criteria |
| :--- | :--- | :--- |
| **14.1 Legal & CI/CD Pipeline** | Add root `LICENSE`, fix `export_presets.cfg` exclusion naming clarity, and add GitHub Actions CI running all 18+ Godot suites and Python unit tests on PRs. | Green CI badge on `master` PRs; `McpBridge` and dev-exclusion checks automated. |
| **14.2 Native Windows Verification** | Execute `Signal-Lost-vX.Y.Z-Windows-x86_64-Setup.exe` and portable ZIP on real Windows 10/11 hardware (install, host/join, gameplay, SmartScreen docs, uninstall). | Signed-off Windows test checklist with telemetry and screenshots archived. |
| **14.3 Physical Android Verification & Release Signing** | Configure non-debug release keystore pipeline (`tools/build_android_apk.sh`) and run the 11-point physical Android checklist on real `arm64-v8a` phones (touch, soft keyboard, 60 FPS target, background/resume). | Physical Android telemetry + compatibility report archived with `0` P0/P1 mobile blockers. |

---

## Phase 15 — Stable Release Acceptance (`v1.0.0`)

**Goal:** Complete physical multi-device validation and ship `v1.0.0`.

| Milestone | Scope | Measurable Success Criteria |
| :--- | :--- | :--- |
| **15.1 7-Player Offline Wi-Fi Field Validation** | Run physical 7-player offline 802.11 Wi-Fi session (mixed Linux/Windows/Android), collecting `lan-*.json` and `tshark` IP-layer captures. | Complete round (`Victory` / `Partial Escape` / `Time Expired`) with `0` unrecovered disconnects and measured bandwidth/RTT documented. |
| **15.2 `v1.0.0` Release Freeze & Publication** | Bump `project.godot` & `export_presets.cfg` to `1.0.0` (`versionCode 100`), finalize `CHANGELOG.md` and `README.md`, build verified assets, tag `v1.0.0`, and publish GitHub Release. | All 5 release packages + checksums verified, Gate A–E checklists 100% signed off. |
