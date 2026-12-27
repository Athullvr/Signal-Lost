# Changelog

All notable changes in **SIGNAL LOST** cross-platform previews are documented below. Product versions (`v0.8.2`, `v0.9.0`, `v0.9.1`) identify release packages and APK `versionName`/`versionCode`; ENet wire protocols (`v4` reference, `v5` lossless default, `v7` compact candidate) remain unchanged.

---

## [0.9.1] — Playtest Update (2026-12-27)

### Changed
- **All Three Environments Publicly Selectable (`gameplay/environment_registry.gd`, `ui/screens/environment_select.gd`, `ui/main.gd`):** Enabled **The Containment Facility**, **The Forgotten Bunker**, and **The Hollow Woods** for independent selection in normal multiplayer (`2–10` players) and Solo Practice, removing `preview` / `awaiting acceptance` gating labels while preserving each map's assets, procedural generation, audio, and authoritative gameplay. Preselection flags (`--preview-bunker`, `--preview-woods`) also work outside `--development`.
- **Smaller Crew Lobby Support (`2–10` Players):** Packaged builds now include the lowered two-player standard lobby minimum alongside Solo Practice (`1` player) and `--development` (`1` player minimum).
- **Desktop Native Installers + Cross-Platform Distribution (`build/dist/`):** Added `Signal-Lost-v0.9.1-Windows-x86_64-Setup.exe` (`28,995,855 B`), `Signal-Lost-v0.9.1-Linux-x86_64.AppImage` (`28,027,384 B` with `--install-desktop` / `--uninstall-desktop` XDG launcher integration), `Signal-Lost-v0.9.1-Windows-x86_64.zip` (`39,387,889 B`), `Signal-Lost-v0.9.1-Linux-x86_64.zip` (`29,828,723 B`), and `Signal-Lost-v0.9.1-Android-arm64-debug.apk` (`30,043,223 B`, `versionCode 91`), verified with `SHA256SUMS-v0.9.1.txt` while preserving existing `v0.9.0` assets intact.

### Fixed
- **Release Tooling Versioning (`tools/build_native_installers.sh`, `tools/packaging/windows.nsi`):** Parameterized native installer builds from `project.godot` `config/version` and appended installer SHA-256 digests cleanly to the version's manifest.

### Known Limitations & Pending Validation
- **Physical multi-device 802.11 Wi-Fi & human playtesting:** Field playtesting across independent physical devices, including the 7-player Wi-Fi run and human evaluation of all three maps, remains pending.
- **Windows & Android physical hardware execution:** Windows x86_64 NSIS installer and ZIP payloads and Android `arm64-v8a` APK manifest/signatures (`apksigner` v2/v3, `aapt2`) are verified, while native Windows execution and physical Android device runs remain pending.
- **Protocol default:** **Lossless v5** remains default; **Compact v7** remains the experimental candidate.

---

## [0.9.0] — Cross-Platform Preview (2026-12-26)

### Added
- **Native Android Support (`arm64-v8a`):** Added Android export preset (`org.signallost.game`, `versionCode 90`, `minSdk 24`, `targetSdk 36`, GL Compatibility + ETC2/ASTC texture compression, landscape immersive mode, permissions `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`) and build/verify script (`tools/build_android_apk.sh`).
- **Multitouch Landscape Overlay (`ui/screens/touch_controls.gd`):** Lower-left dynamic virtual thumbstick and lower-right **ACT** (context-aware `REPAIR` / `RELAY` / `RESCUE` / `EXTRACT`), **SPRINT**, and **LAMP** controls tracked per finger index, supporting simultaneous 4-finger input, drag-out hold release, OS touch cancellation, and clean reset on pause, modal, or capture.
- **Shared Input Abstraction (`ui/player_input.gd`):** Unified desktop keyboard, mobile touchscreen, and scripted benchmark input handling without adding network packets or modifying authoritative simulation. Applies a `0.22` circular deadzone and 16-sector unit vector normalization (`length_squared() <= 1.00001`) to preserve diagonal speed parity and `10 Hz` ENet unchanged-input suppression.
- **Responsive Mobile UI (`ui/screens/session_interface.gd`, `ui/screens/round_hud.gd`):** Added display safe-area/cutout inset scaling, virtual keyboard bottom-margin avoidance (guarded by `FEATURE_VIRTUAL_KEYBOARD`), touch-sized targets (`48 px` buttons / `44 px` inputs) on mobile only, unobstructed top-corner mobile HUD placement (`LAMP` battery below `SIGNAL`, `Menu` top-right), and mobile-specific *How to Play* instructions.
- **Application Lifecycle Safeguards (`ui/main.gd`, `networking/session.gd`):** Reset local touch state on `NOTIFICATION_APPLICATION_PAUSED` / `FOCUS_OUT` and send one immediate stop packet (`flush_stop_intent()`) before OS suspension alongside the host's 250 ms stale-input expiry.
- **Cross-Platform Telemetry Access (`Settings`):** Added unrooted `Record local LAN telemetry` toggle (`user://lan-telemetry`) and `Copy Latest Telemetry JSON` clipboard helper alongside ADB `run-as` retrieval instructions.
- **Release Overwrite Protection:** Updated `tools/build_desktop_releases.sh` and `tools/build_android_apk.sh` to write version-stamped archives/checksums and refuse silent overwrites unless `--force` is passed.

### Fixed
- **Desktop Viewport Stretch Parity (`project.godot`, `ui/main.gd`):** Reverted desktop `window/stretch/aspect` to `"keep"` and enabled `CONTENT_SCALE_ASPECT_EXPAND` exclusively when `OS.has_feature("mobile")`, preventing tall/tiled desktop windows from zooming `ArenaView` camera framing in tightly (`1.8` vs `1.339`).

### Regression & Parity Evidence
- **Desktop Visual Comparison (`94b4f47` pre-Android vs `HEAD`):** Matched desktop menus at `880×675` and `1280×720` are pixel-identical (`max=0.0`, `mean=0.0`); all three environments (`Facility`, `Bunker`, `Woods`) preserve textures, flashlight occlusion, actor presentation, particles, and audio behavior.
- **Desktop Network Parity (7p Facility, `v5` default):** `2,892.3 B/s` mean ENet/client across 3 trials (`0.0 px` convergence error, `0.325–0.396 ms` host tick P95).
- **Automated Suites:** 18/18 Godot regression suites (`35/35` mobile/input checks) and `12/12` Python unit tests pass.

### Known Limitations & Pending Validation
- **Physical Android runtime & emulator:** Not yet executed on real Android hardware or emulator (`adb devices` empty); touchscreen ergonomics, soft keyboard, and device FPS remain unverified.
- **Windows runtime:** Windows x86_64 archive and external PCK verified structurally; runtime untested on a Windows host.
- **Remote Tailscale & physical multi-device 802.11 Wi-Fi:** Field validation across multiple independent physical devices remains pending.
- **Environment gates & wire defaults:** **Lossless v5** remains default (`Compact v7` remains lab-validated candidate); **Bunker** and **Woods** remain gated behind `--development`.

---

## [0.8.2] — Desktop Release Preview (2026-12-25)

- Standalone Linux (`x86_64`, embedded PCK) and Windows (`x86_64`, external PCK) builds with evaluator title menu, Solo Practice mode, in-game *How to Play* manual, `Copy` LAN address & neutral virtual-LAN/CGNAT readout, and writable `user://lan-telemetry` logging.
- Consolidated `docs/` structure (`TECHNICAL_REPORT.md`, `GAMEPLAY_GUIDE.md`, `ARCHITECTURE.md`, `NETWORKING.md`, `BENCHMARK_RESULTS.md`, `LAN_TEST_GUIDE.md`, `REMOTE_MULTIPLAYER_TAILSCALE.md`).
- *Release archival note:* Original `v0.8.2` ZIPs were overwritten in `build/dist/` during Phase 08C; the exact recovered pre-08C Linux executable (`aeba6e44...`) and support files remain archived under `build/archive/v0.8.2/linux/`.
