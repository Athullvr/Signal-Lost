# SIGNAL LOST — v1.0.0 Stable Release Specification

This specification defines the mandatory, measurable acceptance gates for promoting **SIGNAL LOST** from `v0.9.x` playtest previews to **`v1.0.0` Stable**.

---

## 1. Architectural Invariants (Non-Negotiable)

1. **Authoritative Listen Server:** One participating player hosts the authoritative ENet UDP listen server; clients send intents only.
2. **Offline-First LAN Operation:** Full multiplayer functionality must work on a local Wi-Fi network with zero internet access, zero cloud accounts, and zero mandatory paid infrastructure.
3. **Network Efficiency:** Maintain `< 3.0 KB/s` ENet per client on default Lossless `v5` (target `< 2.0 KB/s` on Compact `v7` if promoted after physical Wi-Fi validation) at 7 players without movement degradation or event loss.
5. **Local Network Default & No Auto-Exposure:** Local Network must remain the default hosting mode. Internet connectivity must remain optional and independent; internet failures must never prevent LAN gameplay, and gameplay ports must never be automatically exposed to the internet.
6. **Frozen `v0.9.1` Submission & Release Authorization:** Published `v0.9.1` (`f3a3904`) and `v0.9.0` (`09c2a53`) tags/assets/checksums and public `master` `README.md` remain frozen. Ongoing `v1.0.0` work stays isolated on `development/stable-v1`, and no release (`v0.9.2`, RC, or `v1.0.0`) may be committed, pushed, merged, or published without explicit owner authorization.

---

## 2. Release Acceptance Gates for `v1.0.0`

### Gate A — Connectivity & Onboarding (Phase 11)
- [x] **Automatic LAN Discovery (`Phase 11A/11B/11E`, Linux/localhost verified; physical multi-device Wi-Fi pending):** Same-subnet lobbies appear under **Nearby Expeditions** (`UDP 31854`, `SLDR`/`SLDA`, `0 ms` loopback probe, `4 s` stale expiry, `0 B/s` idle; `51/51` checks).
- [x] **Endpoint & Code Entry (`Phase 11B/11E`):** Join screen accepts `IPv4`, `[IPv6]`, `IP:port`, and shareable `SL1-` connection codes with inline validation (`40/40` checks + live `::1` ENet verified).
- [x] **Firewall & Socket Diagnostics (`Phase 11C/11E`, Linux/localhost verified; Windows/Android hardware pending):** Host lobby reports actual socket bind/discovery state and supported methods; Join lifecycle surfaces progress, Retry/Cancel, redacted **Copy Diagnostics**, and contextual Linux/Windows/Android/Tailscale guidance (`36/36` checks).
- [ ] **Optional Remote Connectivity *(Deferred beyond `v1.0.0`)*:** Integrated UPnP, internet rendezvous, NAT traversal, and relay infrastructure are deferred beyond `v1.0.0`; external Tailscale remains optional and independent of offline LAN play.

### Gate B — Networking & Reliability (Phase 12)
- [ ] **Protocol Decision (`v5` vs `v7`):** Controlled 7-player physical Wi-Fi comparison completed; Compact `v7` promoted to default only if `0` unrecovered desyncs and comparable responsiveness (`P95` within `15 ms` of `v5`), otherwise Lossless `v5` retained with `v7` selectable.
- [ ] **Reconnection / Drop Resilience:** Disconnected clients can reconnect within a bounded grace window (or clean round recovery) without soft-locking objectives, cooperative relays, or Hunter targeting.
- [ ] **Endurance & Crash Diagnostics:** Unattended 8-minute 7-player rendered-host endurance passes cleanly without unexpected host drops; unexpected errors write structured local crash/diagnostic logs to `user://logs/` and `user://lan-telemetry/`.

### Gate C — Gameplay & Presentation (Phase 13)
- [ ] **Solo Practice Polish:** Dedicated Solo Practice flow with balanced solo relay pacing and immediate clean defeat/retry handling on capture.
- [ ] **Balanced 2–10 Player Scaling:** Tuned 2–3 player scaling (distinct from 4–5p) and verified 4–7p / 8–10p pacing across human playtests.
- [ ] **Environment & Objective Polish:** Distinct tactical/environmental identity verified across *Containment Facility*, *Forgotten Bunker*, and *Hollow Woods* without breaking deterministic seed parity.
- [ ] **Accessibility Baseline:** Configurable keybindings, UI scale option, colorblind-safe objective/status cues, and visual indicators/captions for critical Hunter and battery/blackout audio cues.

### Gate D — Cross-Platform & Release Engineering (Phase 14)
- [ ] **Legal & Provenance:** Root `LICENSE` file present and referenced accurately by `assets/PROVENANCE.md` and `export_presets.cfg`.
- [ ] **CI/CD Gate:** Automated workflow runs all Godot and Python regression suites on every PR to `master` and verifies zero `McpBridge` / excluded dev artifacts.
- [ ] **Release Signing & Packaging:** Android release APK signed with non-debug release keystore (or documented release signing workflow); Linux AppImage/ZIP and Windows `Setup.exe`/ZIP verified at `versionName="1.0.0"`.
- [ ] **Native Platform Execution:** Verified full round (host + join + extraction + restart + uninstall) natively on:
  - [ ] Linux `x86_64` (AppImage + portable ZIP; *user-reported 2-device `v0.9.1` Wi-Fi host play demonstrated after allowing `UDP 31853` in UFW; formal multi-device suite pending*)
  - [ ] Windows `x86_64` (`Setup.exe` + portable ZIP)
  - [ ] Android `arm64-v8a` (physical device, multitouch + virtual keyboard + background/resume; *user-reported 2-device `v0.9.1` Wi-Fi play demonstrated; formal Android performance measurements & broader device compatibility pending*)

### Gate E — Physical Wi-Fi & Human Acceptance (Phase 15)
- [ ] **7-Player Offline Wi-Fi Validation:** At least 1 complete 7-player expedition on physical devices over offline 802.11 Wi-Fi with measured telemetry (`ENet B/s`, RTT, packet loss, host tick rate). *(Two-device physical Wi-Fi connectivity and Tailscale remote connectivity have been demonstrated via user-reported `v0.9.1` playtesting, which is tracked separately from instrumented 7-player benchmark acceptance.)*
- [ ] **Cross-Platform Human Playtest:** Verified mixed desktop + Android playtest across *Facility*, *Bunker*, and *Woods* with zero `P0`/`P1` defects open.
