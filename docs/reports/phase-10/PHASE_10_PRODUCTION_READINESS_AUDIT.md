# SIGNAL LOST — Phase 10: Production Readiness Audit

**Audit Date:** 2026-12-30  
**Audited Revision:** `master` @ `2613ed6b8c41a590a36266a25f1f28b15d9ffc01` (`origin/master`)  
**Release Tag Parity:** `v0.9.1` @ `f3a39044f080b589aa2a7ee4f9123e5c27ee42ff`  
**Engine:** Godot `4.7.2.stable.arch_linux.ed1daf0bf` (GDScript, GL Compatibility renderer)  
**Scope:** Transitioning **SIGNAL LOST** from the `v0.9.1` Playtest Update to an independently playable, reliable **`v1.0.0` stable release**.

---

## 1. Baseline & Source Parity Verification

- **Git Baseline:** `master` (`2613ed6`) is clean and synchronized with `origin/master`.
- **Runtime Source Parity:** `git diff v0.9.1 master -- gameplay networking ui assets project.godot export_presets.cfg tools tests` is empty (`0` bytes). All GDScript gameplay, networking, presentation, export presets, and tooling on `master` match the published `v0.9.1` release tag byte-for-byte. Only four documentation files (`README.md`, `CHANGELOG.md`, `docs/ANDROID_MULTIPLAYER_GUIDE.md`, `docs/PROGRESS.md`) differ between `v0.9.1` and `master`, aligning doc links and `v0.9.1` package metadata.
- **CI/CD Baseline:** `.github/workflows/` does not exist; all builds and the 18 Godot + 12 Python regression suites are run manually.

---

## 2. Comprehensive Domain Audit

> Throughout this audit, **Observed Source Facts** are separated from **Assumptions & Proposed Improvements**.

### 2.1 Multiplayer Connectivity

| Capability | Current Source State (Observed) | Gap / Impact |
| :--- | :--- | :--- |
| **Automatic LAN Discovery** | **Absent.** Repo-wide search confirms zero `PacketPeerUDP` broadcast, mDNS, or LAN server-browser code. | Guests must manually obtain and type the host IPv4/IPv6 address (`ui/screens/session_interface.gd:391-403`). |
| **IP & `IP:port` Parsing** | Separate `LineEdit` inputs `_join_ip` and `_join_port` (`session_interface.gd:391-415, 430-446`). `Session.join_game()` (`networking/session.gd:138-153, 164-175`) requires `address.strip_edges().is_valid_ip_address()` (rejects hostnames and combined `IP:port` strings). | Pasting a copied `"192.168.1.25:31853"` string into the IP field fails validation. |
| **Shareable Connection Codes** | **Absent.** Lobby copies raw `"IP:port"` (`_lan_address`, `session_interface.gd:516-527, 868-870`). | No compact/readable room token (`SIGNAL-XXXX` or base32 endpoint encoding) for quick voice/chat sharing. |
| **Firewall & Interface Diagnostics** | `IP.get_local_addresses()` classifies `100.64.0.0/10` (`is_tailscale_ip`, `448-452`) and RFC1918 (`_is_rfc1918`, `454-460`). No active UDP bind/echo/firewall probe exists; 6 s join timeout shows a static hint (`session.gd:149, 542-544`). | Hosts behind `ufw`/`firewalld`/Windows Defender Firewall receive no pre-lobby warning or actionable port check. |
| **Tailscale & Internet Multiplayer** | **No NAT traversal / relay.** `(multiplayer as SceneMultiplayer).server_relay = false` (`session.gd:95`). No STUN, TURN, ICE, UPnP, or UDP hole punching exists. | External players must install/authenticate Tailscale (`100.64.0.0/10`) or manually forward UDP `31853` on their router. |

**Connectivity Architectural Recommendation (Proposed):**
- Preserve offline-first LAN UDP (`31853`) with **zero mandatory paid servers**:
  1. Add **UDP LAN broadcast discovery** (e.g., `PacketPeerUDP` on a dedicated discovery port with signed/versioned beacon packets) so same-subnet peers see active lobbies in 1 click.
  2. Add **`IP:port` normalization** in `_join_ip` and **reversible offline room codes** (encoding LAN/WAN IPv4 + port + protocol tag into a short, unambiguous code) alongside manual IP entry.
  3. Add **non-intrusive firewall/bind self-diagnostics** (verifying `0.0.0.0:31853` socket health and distinguishing local interface states).
  4. For zero-cost internet play without paid TURN relays, evaluate **UPnP/NAT-PMP (`UPNP` built into Godot)** plus optional **community/self-hosted STUN UDP hole punching** while retaining Tailscale as an optional fallback.

---

### 2.2 Networking Architecture

- **Topology & ENet Channels (`networking/session.gd:16-18, 95, 111-153`):**
  - Authoritative player-hosted **listen server** over ENet UDP (`CAPACITY := 10`, up to 9 remote peers + host).
  - `GAME_CHANNELS := 3`, `ENET_CHANNELS := 5` (Ch `1` `unreliable_ordered` client intent; Ch `2` `unreliable_ordered` host snapshots; Ch `3` `reliable` `_control` for admission, seeds/digests, phases, `hunter_event`, `complete_delta`, `complete_state`, `door_ack`, recovery).
- **Wire Protocols (`networking/protocol.gd:4-173`, `networking/session.gd:845-852`):**
  - **Reference v4 (`REFERENCE_COMPLETE_VERSION := 4`):** Uncompressed ENet (`--reference`).
  - **Lossless v5 (`COMPLETE_VERSION := 5`, default):** ENet `COMPRESS_RANGE_CODER` + unchanged-intent suppression (`KEEPALIVE_HZ := 10`, `CHANGE_REPEATS := 2`). Standard snapshot = `32 + 16N` bytes (`144 B` at 7p).
  - **Compact v7 (`7`, experimental):** Adds `14 + 6N` byte snapshots (`56 B` at 7p) with `COMPACT_SCALE := 32.0` (`1/32 px`, `u16` range `0..2047.96875 px`) and wall-safe rounding fallback.
  - **Measured 7-Player Loopback Evidence ([BENCHMARK_RESULTS.md](../../BENCHMARK_RESULTS.md)):**
    - `v4`: `4,249.2 B/s` | `v5`: `2,898.9 B/s` (`-31.8%`) | `v7`: `1,549.5 B/s` (`-63.5%`, `0.0147–0.0151 px` position error, `60.00 Hz` host tick, `17.197 ms` rendered host P95).
- **Prediction, Interpolation & Jitter (`ui/arena_view.gd:9-15, 86-99, 197-204`, `networking/session.gd:58-60, 641`):**
  - **Zero client-side prediction / server reconciliation** (`telemetry.gd:165-166` keeps `reconciliation_count = null`).
  - Local player renders authoritative snapshot positions directly; remote actors and Hunter use 2-state lerp (`_blend_seconds = clampf(tick_delta / 60.0, 0.01, 0.2)`).
  - Host simulation runs at `60 Hz`, inputs at `30 Hz` (suppressed to `10 Hz` idle), snapshots at `20 Hz` (`50 ms`), stale-input expiry at `0.25 s` (`15` ticks).
  - **Latency Impact (Observed):** Loopback direction-change response is `66.4 ms` P50 / `83.4 ms` P95 / `116.7 ms` P99. Under higher Wi-Fi/WAN RTT (`50–120 ms`), pure server-authoritative movement without local prediction will feel noticeably heavier than on loopback.
- **Host Scalability:** Host executes `60 Hz` movement, `10 Hz` LOS + cached BFS (`HunterNavigation`), interaction resolution, door connectivity BFS, and broadcasts `N - 1` snapshots at `20 Hz`. Host aggregate ENet scaling in Phase 05E was `9.9 → 25.7 → 47.6 KB/s` (4 / 7 / 10 players). Host hardware constraints on mobile (an Android phone hosting 7–10 players) remain untested.

---

### 2.3 Reliability

- **No Mid-Round Reconnection / Rejoin:**
  - `_lock_roster(true)` sets `peer.refuse_new_connections = true` on round start (`session.gd:261, 343, 355-357`), and `_admission_error()` (`1051-1052`) rejects joins whenever `playing or round_state.phase != LOBBY`.
  - `_peer_disconnected` (`864-888`) permanently deletes the peer from `roster`, `positions`, `acks`, `_intents`, and `_awaiting_door_ack`. A brief Wi-Fi drop that exceeds ENet peer timeout cannot rejoin the active round.
- **In-Round Checkpoint Recovery (Connected Peers):**
  - Connected clients detect watermark/revision gaps, freeze door state (`door_recovery_frozen = true`), and request `complete_recover` after `250 ms` (1/s rate limit, `session.gd:563-570, 799-805, 980-993, 1140-1148`). Door checkpoint recovery (`door_ack`) passed 30/30 regression checks and 4/4 UDP fault recovery runs.
- **Host Disconnection:** `multiplayer.server_disconnected` invokes `leave("Host disconnected.", true)` (`session.gd:100-102, 191-200`), abruptly terminating the session for all clients with no host migration.
- **Android Lifecycle:** `NOTIFICATION_APPLICATION_PAUSED`, `APPLICATION_FOCUS_OUT`, and `WM_WINDOW_FOCUS_OUT` clear touch state and call `session.flush_stop_intent()` (`ui/main.gd:235-245`). However, OS background suspension on Android can still sever the UDP socket if backgrounded longer than ENet's peer timeout.
- **Crash Handling & Diagnostic Logging:**
  - Opt-in JSON telemetry (`--lan-telemetry` or Settings toggle) records RTT, reliable loss, ticks, frames, and `errors` (`networking/telemetry.gd`, `ui/main.gd:206-240`).
  - **Gap:** No automatic crash handler or fatal-exit stack capture exists. In Phase 07A.2 (`PHASE_07A2_NETWORK_ENDURANCE_AUDIT.md:42`), a 7-player `v5` endurance run dropped at `~204 s` with guests reporting host departure and no recorded host exit cause.

---

### 2.4 Gameplay and Presentation

- **2–10 Player Scaling (`environment_registry.gd:36-40`, `hunter_round.gd:63`, `signal_round.gd:104-112`):**
  - Quantized into **3 bands** (`Band 0`: 1–5p, `Band 1`: 6–7p, `Band 2`: 8–10p) scaling grid dimensions, loop counts, room count (`4/5/6`), required fragments (`3/4/5`), Hunter patrol/pursuit speed (`88/96/100` & `153/163/172 px/s`), sight range (`240/288/288 px`), hearing bonus (`0/1/2`), search duration (`4/5/6 s`), and blackout start times.
  - **Gap:** 2–3 player crews share Band 0 (`3` fragments, `2` terminals + `1` cooperative relay) with 4–5 player crews, leaving 2-player teams with no dedicated scaling or solo-friendly relay adjustment.
- **Solo Practice (`session_interface.gd:416-423`, `session.gd:127, 212-217`):**
  - Launches a 1-player loopback host (`allow_small = true`, `development = true`).
  - **Gaps:** Routes through the multiplayer lobby (displaying `"(development)"` in `_crew_count`); keeps the `18 s` solo penalty on the cooperative relay; and if captured, the lone player has no teammate to rescue them and waits up to `45 s` for the rescue timer to expire instead of resolving cleanly.
- **Hunter AI & Unused Spawn (`hunter_round.gd`, `hunter_navigation.gd`, `maze.gd:147-152`):**
  - 6-state FSM (`PATROL`, `INVESTIGATE`, `PURSUE`, `SEARCH`, `CAPTURE`, `RECOVERY`) at 10 Hz sight / 5 Hz decision / 60 Hz movement, with 4-cell BFS captive sanctuary immunity and deterministic RNG (`map.seed ^ 0x5f3759df`).
  - **Observation:** `maze.gd` generates 2 hunter spawn cells (`map.hunters`), but `hunter_round.gd:60` only ever spawns `map.hunters[0]`.
- **Objective Diversity & Environment Differentiation:**
  - Every round uses the same loop: `N - 1` Terminals (`6 s` hold) + `1` Cooperative Relay (`18 s` solo / `6 s` duo) + `1` Dynamic Shortcut (`75 s` open / `210 s` close) + Extraction (`1 s` hold).
  - *Facility*, *Bunker*, and *Woods* differ visually and acoustically (`ui/environment_presentation.gd`), plus grid size, loop count, and rectangular vs elliptical clearing shape (`maze.gd:109-117`), but **share 100% identical gameplay mechanics, hazards, and objective rules**.
- **Visuals, Audio, Accessibility & Touch Controls:**
  - **Strong baseline:** Custom raycast flashlight shader (`lab_beam.gdshader`), spatialized 2D audio with LOS wall muffling (`-7.0 dB`, `0.88` pitch, `ui/lab_audio.gd`), and per-finger multitouch overlay (`ui/screens/touch_controls.gd`) with `0.22` deadzone, 16-sector quantization (`ui/player_input.gd`), safe-area/cutout insets, and virtual keyboard margin adjustment.
  - **Accessibility Gaps (`session_interface.gd:598-704`):** No input/key remapping (hardcoded in `project.godot:21-54`), no UI scale/text size control, no colorblind-safe indicators, and no visual captions/subtitles for critical audio cues (`hunter_pursue`, `hunter_breath`, `battery_low`, `blackout_drop`).

---

### 2.5 Cross-Platform Compatibility

| Platform | Packaging & Tooling (Observed) | Verified State | Gaps / Untested Risks |
| :--- | :--- | :--- | :--- |
| **Linux (`x86_64`)** | Embedded PCK (`Signal-Lost-v0.9.1-Linux-x86_64.zip`, `29.8 MB`) + AppImage (`28.0 MB`, FUSE-free `--appimage-extract-and-run --install-desktop` / `--uninstall-desktop` in `tools/packaging/AppRun`). | **Verified:** Standalone graphical launch, XDG launcher integration, `user://lan-telemetry`, and 4-peer localhost ENet rounds across all 3 maps. | Physical multi-device Wi-Fi playtesting pending. Note: embedded PCK disables `--path` benchmark overrides (`PHASE_07A2_NETWORK_ENDURANCE_AUDIT.md:13`). |
| **Windows (`x86_64`)** | External `signal-lost.pck` ZIP (`39.4 MB`) + per-user NSIS installer (`29.0 MB`, `tools/packaging/windows.nsi`, `RequestExecutionLevel user`, Start Menu + optional Desktop shortcut + `HKCU` uninstall). | **Export & archive payload verified on Linux only.** | **100% untested on native Windows.** Binaries & installer are **unsigned** (triggers Windows Defender SmartScreen). |
| **Android (`arm64-v8a`)** | `arm64-v8a` only (`minSdk 24`, `targetSdk 36`, `versionCode 91`, `ETC2/ASTC`), `INTERNET`/`ACCESS_NETWORK_STATE`/`ACCESS_WIFI_STATE`. Built via `--export-debug` (`debug.keystore`). | **APK build, `apksigner` v2/v3, `aapt2`, and 35/35 desktop-simulated mobile tests pass. User-reported physical two-device Wi-Fi gameplay between an Android phone and a Linux laptop (`v0.9.1`) succeeded** *(uninstrumented manual playtest)*. | **Formal Android performance measurements, broader device compatibility, and automated hardware/emulator suites remain untested.** Debug keystore only (blocks store/trusted release distribution); 32-bit/x86 ABIs disabled. |

---

### 2.6 Security and Release Engineering

- **Network Input Validation & Authority (Strong):**
  - Input RPC validates `multiplayer.get_remote_sender_id()`, active round, `16 B` size, strict sequence monotonicity, `is_finite()`, `length_squared() <= 1.00001`, and bitmask bounds (`protocol.gd:24-32`, `session.gd:762-776`).
  - Control RPC enforces `4096 B` cap (`256 B` client-to-host), host-only authority (`sender == 1` on clients), and `roster.has(sender)` (`session.gd:967-975`).
  - Snapshot RPC restricts to `@rpc("authority")`, validates exact length, sequence/tick monotonicity, roster membership, and walkable bounds (`session.gd:778-843`).
  - Admission enforces capacity (`10`), 4 s handshake timeout, wire version equality, name length/control-char filtering, and case-insensitive duplicate rejection (`session.gd:1049-1061`).
- **Asset Provenance & Licensing:**
  - All visual (`assets/lab/`, `assets/bunker/`, `assets/woods/`, `assets/ui/`) and audio (`assets/audio/`) assets are original procedural creations (`tools/generate_*.py`, documented in `assets/PROVENANCE.md`), using Godot's default embedded font (`Open Sans` notices referenced).
  - **Defect:** `assets/PROVENANCE.md` and `export_presets.cfg:63` reference `"Project license"` / `"Project License"`, yet **no `LICENSE` file exists in the repository**.
- **Exclusions & Guardrails:**
  - `export_presets.cfg` excludes `.git/*`, `.mcp/*`, `.local-evidence/*`, `benchmarks/*`, `visual_refernce/*` (typo matches `.local-evidence/visual_refernce`, also covered by `.local-evidence/*`), `docs/*`, `tools/*`, `tests/*_regression.gd`, while intentionally retaining `tests/arena_workload.gd` for source parity.
  - `build_desktop_releases.sh` and `build_android_apk.sh` fail if `McpBridge` is present in `project.godot` and refuse overwrites without `--force`.
- **CI/CD, Reproducibility & Bug Reporting:**
  - **No CI/CD:** Zero GitHub Actions workflows (`.github/workflows` absent).
  - **Non-reproducible builds:** ZIP/PCK/NSIS/APK timestamps are not pinned (`PHASE_08C2_CLOSURE_REPORT.md:34`).
  - **No issue templates or automated crash log export** beyond manual `--lan-telemetry` JSON copy.

---

## 3. Prioritized Findings & Release Readiness Classification

### Severity Scale
- **P0 (Critical):** Blocks `v1.0.0` release; must be resolved and verified before tagging `v1.0.0`.
- **P1 (High):** Required for reliable standalone product quality; should be resolved prior to `v1.0.0` unless explicitly waived.
- **P2 (Medium):** Important polish/maintainability improvement for `v1.0.0` or `v1.0.x`.
- **P3 (Optional):** Post-`v1.0.0` enhancement.

### Findings Matrix

| ID | Severity | Category | Classification | Finding | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **F-01** | **P0** | Cross-Platform | Pending Physical Gate | Native Windows runtime (`signal-lost.exe` & `Setup.exe`) completely untested. | `CHANGELOG.md:19`, `PHASE_08C2_CLOSURE_REPORT.md` |
| **F-02** | **P0** | Cross-Platform | Partially Validated / Pending Formal Gate | User-reported 2-device Wi-Fi play (`v0.9.1` Android phone + Linux laptop) succeeded, but formal Android performance measurements, broader device compatibility, and automated device/emulator runs remain pending. | User-reported `v0.9.1` playtest; `PHASE_08C_ANDROID_REPORT.md` §4 |
| **F-03** | **P0** | Connectivity / Net | Partially Validated / Pending 7p Gate | Physical 2-device Wi-Fi connectivity & gameplay demonstrated; 7-player physical 802.11 Wi-Fi benchmarks remain unexecuted (only loopback instrumented). | User-reported `v0.9.1` playtest; `BENCHMARK_RESULTS.md:3` |
| **F-04** | **P0** | Reliability | Known Defect / Gap | Phase 07A.2 7-player `v5` endurance dropped at ~204 s without host exit cause or crash trace. | `PHASE_07A2_NETWORK_ENDURANCE_AUDIT.md:42` |
| **F-05** | **P0** | Legal / Release | Known Defect | Missing `LICENSE` file in repository despite `PROVENANCE.md` and `export_presets.cfg` citing it. | `assets/PROVENANCE.md`, `export_presets.cfg:63` |
| **F-06** | **P0** | Release Eng | Missing Capability | Android builds use `debug.keystore` (`--export-debug`); release keystore signing required for public distribution. | `tools/build_android_apk.sh:52` |
| **F-07** | **P1** | Connectivity | Missing Capability | No automatic LAN discovery (UDP broadcast/mDNS); guests must manually enter raw IP. | `session_interface.gd:391-403` |
| **F-08** | **P1** | Connectivity | Missing Capability | No `IP:port` single-field parsing or shareable room/connection codes. | `session_interface.gd:430-446`, `session.gd:164-175` |
| **F-09** | **P1** | Connectivity | Missing Capability / Friction | No active firewall/port diagnostics (Linux host connectivity initially required manually allowing inbound `UDP 31853` in UFW). Remote Tailscale play has been demonstrated, but onboarding remains cumbersome; zero-cost NAT traversal (UPnP/STUN) is absent. | User-reported `v0.9.1` playtest; `session.gd:95, 542-544` |
| **F-10** | **P1** | Reliability | Missing Capability | No mid-round reconnect/grace window; brief network drop permanently removes player (`refuse_new_connections = true`). | `session.gd:355-357, 864-888` |
| **F-11** | **P1** | Reliability | Missing Capability | No crash handler or automatic diagnostic log capture for unexpected host/client exits. | `ui/main.gd`, `telemetry.gd` |
| **F-12** | **P1** | Release Eng | Missing Capability | No CI/CD pipeline (`.github/workflows`) running the 18 Godot + 12 Python suites and export checks. | Repo root inspection |
| **F-13** | **P1** | Gameplay | Partially Validated | Human playtesting across Facility, Bunker, and Woods remains pending. | `CHANGELOG.md:18` |
| **F-14** | **P2** | Networking | Partially Validated | Compact `v7` (`1,549.5 B/s`) remains behind experimental flag pending physical Wi-Fi acceptance vs `v5` (`2,898.9 B/s`). | `BENCHMARK_RESULTS.md:11-12` |
| **F-15** | **P2** | Gameplay | Known Gap | Solo Practice routes through multiplayer lobby, keeps 18 s relay penalty, and waits 45 s on lone capture. | `session_interface.gd:416-423`, `signal_round.gd:436` |
| **F-16** | **P2** | Gameplay | Known Gap | All 3 environments share identical mechanics; 2–3p crews share Band 0 with 4–5p; `hunters[1]` unused. | `environment_registry.gd:36-56`, `hunter_round.gd:60` |
| **F-17** | **P2** | Accessibility | Missing Capability | No key remapping, UI scale slider, colorblind-safe indicators, or visual captions for audio cues. | `session_interface.gd:598-704`, `project.godot:21-54` |
| **F-18** | **P2** | Release Eng | Known Gap | Windows/macOS installers unsigned (SmartScreen); builds not timestamp-pinned for byte reproducibility. | `windows.nsi`, `PHASE_08C2_CLOSURE_REPORT.md` |
| **F-19** | **P3** | Networking | Optional Enhancement | Client-side prediction & reconciliation for high-RTT internet sessions (`telemetry.gd` hooks already stubbed). | `arena_view.gd:197-204`, `telemetry.gd:165-166` |
| **F-20** | **P3** | Connectivity | Optional Enhancement | Optional host migration on host disconnect or dedicated headless server binary mode. | `session.gd:100-102` |
