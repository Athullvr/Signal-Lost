# SIGNAL LOST — Phase 08C Report
## Native Android Port, Touch Controls & Cross-Platform LAN Multiplayer

**Date:** 2026-12-26  
**Project Version:** `0.8.2`  
**Godot Engine:** `4.7.2.stable.arch_linux.ed1daf0bf` (GL Compatibility + ETC2/ASTC)  
**Git Branch / Base:** `phase-05e-environments` at `94b4f47` (uncommitted Phase 08C changes preserved; zero commits or pushes made)

---

## 1. Summary

Implemented native Android support (`arm64-v8a`), unified multitouch/keyboard input (`PlayerInput`), responsive safe-area/cutout/virtual-keyboard UI adaptation, application lifecycle stop-intent safeguards, unrooted local telemetry collection/export, and signed APK packaging while preserving desktop layouts, visual/audio assets, released map gates (`Facility` only), and ENet wire parity (`Lossless v5` default, `Compact v7` dev candidate).

---

## 2. Android Toolchain & Export Verification

- **Installed User-Space Toolchain (zero `sudo`, no Android Studio IDE):**
  - OpenJDK `17.0.21.1+2` (Temurin) at `~/Android/jdk-17`
  - Android SDK command-line tools (`cmdline-tools/latest`), `platform-tools` (`adb` `1.0.41` / `37.0.3-16887417`), `platforms;android-36`, `build-tools;36.1.0` (`apksigner` `0.9`, `aapt2`) at `~/Android/Sdk`
  - 2048-bit RSA debug keystore (`CN=Android Debug,O=Android,C=US`) at `~/.local/share/godot/keystores/debug.keystore`
  - Configured `~/.config/godot/editor_settings-4.7.tres` (`export/android/java_sdk_path`, `export/android/android_sdk_path`)
- **Exported APK ([build_android_apk.sh](../../../tools/build_android_apk.sh), `[preset.2]` in [export_presets.cfg](../../../export_presets.cfg)):**
  - **File:** `build/android/signal-lost-v0.8.2-debug.apk`
  - **Size:** `30,064,206 B`
  - **SHA-256:** `0926b2d2220625f1a2018298b6d45e7b9831f36eeabc75b64571768af1172341`
  - **Badging (`aapt2`):** `package='org.signallost.game'`, `versionCode='82'`, `versionName='0.8.2'`, `minSdkVersion='24'`, `targetSdkVersion='36'`, `native-code='arm64-v8a'`, landscape, `uses-gl-es='0x30000'`, permissions `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`.
  - **Signature (`apksigner verify`):** Passed APK Signature Scheme v2 & v3 (`RSA 2048`, `CN=Android Debug`).
  - **Exclusion Verification:** `ZERO_FORBIDDEN_IN_APK` (`.git/`, `.mcp/`, `benchmarks/`, `visual_refernce/`, `docs/`, `tools/`, regression tests excluded).
- **Updated Desktop Packages ([build_desktop_releases.sh](../../../tools/build_desktop_releases.sh)):** Rebuilt for shared source consistency (`build/dist/SHA256SUMS.txt`):
  - `Signal-Lost-v0.8.2-Linux-x86_64.zip` (`29M`, SHA-256 `84fcb581603b15712cc81b4e7651f02a15b9e836b5846b91624bc9e5c08188ad`)
  - `Signal-Lost-v0.8.2-Windows-x86_64.zip` (`38M`, SHA-256 `fe955894c9a02b6067b2282f4d41eadabec2acfaadb94175d1c01c3483a20b35`)

---

## 3. Architecture & UI Highlights

1. **Shared Input (`ui/player_input.gd`):** Combines desktop keyboard and touch controls cleanly into `session.{direction, sprint, interact, flashlight}`. Circular deadzone (`0.22`) + 16-sector unit vector normalization (`length_squared() <= 1.00001`) ensures diagonal speed parity and prevents sub-pixel thumb jitter from defeating ENet `10 Hz` unchanged-input suppression. Zero extra network packets added.
2. **Multitouch Controls (`ui/screens/touch_controls.gd`):** Lower-left dynamic virtual stick + lower-right `ACT` (dynamic `REPAIR` / `RELAY` / `RESCUE` / `EXTRACT`), `SPRINT`, and `LAMP` pads tracked per finger index, supporting 4-finger simultaneous input, drag-out hold release, OS touch cancel, pause/modal clear, and capture/round-end reset.
3. **Responsive Mobile UI & Cutouts (`ui/screens/session_interface.gd`, `ui/screens/round_hud.gd`):** Scales `DisplayServer.get_display_safe_area()`, cutouts, and virtual keyboard insets (`FEATURE_VIRTUAL_KEYBOARD`-guarded so desktop logs zero warnings); moves mobile `LAMP` readout below `SIGNAL` and `Menu` to top-right away from right-hand buttons; keeps desktop layouts/labels untouched; exposes unrooted Settings local telemetry toggle (`user://lan-telemetry`) + `Copy Latest Telemetry JSON`; keeps `v5` default (`v7` opt-in via `--development` or 5-tap lobby badge gesture for cross-platform testing).
4. **OS Suspension Safeguard (`ui/main.gd`, `networking/session.gd`):** `NOTIFICATION_APPLICATION_PAUSED` / `FOCUS_OUT` resets touch controls immediately and sends one unreliable ordered stop packet (`flush_stop_intent()`) before suspension alongside host 250 ms stale-intent cutoff.

---

## 4. Verification Status & Honest Separation

- **Automated Suites (Linux Host):**
  - `tests/android_mobile_regression.gd`: **35 passed, 0 failed**
  - All 18 Godot regression suites (`arena` 28, `audio` 53, `bunker` 687, `compact_snapshot` 23, `complete` 1555, `door_recovery` 30, `enet_init` 10, `environment` 14, `hunter` 46, `interface` 32, `lighting` 15, `multi_environment` 1454, `procedural` 1855, `selection` 34, `wire_efficiency` 25, `woods` 844, plus `android_mobile` 35) and `12/12` Python `unittest` cases passed.
- **Mobile 20:9 Captures Inspected:** [docs/screenshots/phase-08c-mobile/](../../screenshots/phase-08c-mobile/) (`01_mobile_menu_20x9.png` through `06_mobile_settings_20x9.png`).
- **Desktop Multiplayer Parity Check (7 players, Facility `v5`):** 3 matched trials via `tools/arena_bench.py` (`complete-7-b3b009ef`, `5e94026c`, `ef83701e`) passed all 7 checks (`0` errors, `0.0 px` convergence error, `2,892.3 B/s` mean / `2,913.9–2,940.8 B/s` peak client ENet rate, `0.325–0.396 ms` host tick P95).
- **Pending Hardware Validations (Explicitly Unverified):**
  - **Android runtime & emulator:** `adb devices` showed no attached device and `emulator` binary is not installed; actual device launch, touch ergonomics on phone glass, Android soft keyboard behavior, Android hosting, and mobile FPS remain **pending**.
  - **Physical Wi-Fi (`Laptop Host + Android Phones`), Remote Tailscale, and Windows Runtime:** Pending field testing with real devices (instructions in [ANDROID_MULTIPLAYER_GUIDE.md](../../ANDROID_MULTIPLAYER_GUIDE.md) and [LAN_TEST_GUIDE.md](../../LAN_TEST_GUIDE.md)).
