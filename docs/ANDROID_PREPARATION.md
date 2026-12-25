# Phase 08C Android Preparation & Toolchain Record

Scope: Records the installed Android toolchain on the Arch Linux / Omarchy development host and the implemented mobile architecture for **SIGNAL LOST** (`0.8.2`). **APK signing, manifest badging, and desktop/unit regressions are verified; physical Android device and emulator runtime execution remain pending.**

---

## 1. Host Environment & Configured Toolchain

Verified on current Arch Linux / Omarchy host (`260 GB` free on workspace volume; zero `sudo` or Android Studio IDE installed):
- **OpenJDK 17 (`jdk-17`):** Installed at `~/Android/jdk-17` (`Temurin 17.0.21.1+2`; `java`, `javac`, `keytool`).
- **Android SDK Command-Line Tools:** Installed at `~/Android/Sdk/cmdline-tools/latest` (`sdkmanager`).
- **Platform Tools & ADB:** Installed at `~/Android/Sdk/platform-tools` (`adb` `1.0.41` / `37.0.3-16887417`).
- **SDK Platform & Build Tools:** Installed `platforms;android-36` and `build-tools;36.1.0` (`apksigner` `0.9`, `aapt2`).
- **Debug Keystore:** Generated 2048-bit RSA keystore (`CN=Android Debug,O=Android,C=US`) at `~/.local/share/godot/keystores/debug.keystore`.
- **Godot `4.7.2.stable` Export Templates & Settings:** `~/.local/share/godot/export_templates/4.7.2.stable/` (`android_debug.apk`, `android_release.apk`, `android_source.zip`) and `~/.config/godot/editor_settings-4.7.tres` configured (`export/android/java_sdk_path`, `export/android/android_sdk_path`).
- **Emulator / Connected Devices:** None (`adb devices` lists no attached hardware; Android SDK `emulator` package not installed).

---

## 2. Implemented Cross-Platform Architecture

- **Shared Input Abstraction ([ui/player_input.gd](../ui/player_input.gd)):** Unifies desktop keyboard actions (`move_*`, `sprint`, `rescue`, `flashlight`), multitouch virtual controls, and scripted benchmarks without adding network packets or altering authoritative gameplay. Uses circular deadzone (`0.22`) and 16-sector unit vector normalization (`length_squared() <= 1.00001`), keeping steady thumb angles bit-exact to preserve ENet `10 Hz` unchanged-input suppression.
- **Landscape Multitouch Overlay ([ui/screens/touch_controls.gd](../ui/screens/touch_controls.gd)):** Lower-left dynamic virtual stick + lower-right `ACT` (`HOLD`), `SPRINT` (`HOLD`), and `LAMP` (`TAP`) tracked by independent finger index (`InputEventScreenTouch` / `InputEventScreenDrag`), supporting simultaneous multitouch, drag-out hold release, OS touch cancellation, and reset on modal/capture/focus-out.
- **Responsive Safe Areas & Virtual Keyboard ([ui/screens/session_interface.gd](../ui/screens/session_interface.gd), [ui/screens/round_hud.gd](../ui/screens/round_hud.gd)):** Scaled `DisplayServer.get_display_safe_area()`, `get_display_cutouts()`, and `virtual_keyboard_get_height()` (guarded by `FEATURE_VIRTUAL_KEYBOARD` so desktop logs zero warnings); `project.godot` uses `window/stretch/aspect="expand"` and `window/handheld/orientation="landscape"`. Desktop HUD placement, keybind copy, and `Window mode` / `VSync` settings stay unchanged on desktop.
- **Lifecycle Stop-Intent Safeguard ([ui/main.gd](../ui/main.gd), [networking/session.gd](../networking/session.gd)):** `NOTIFICATION_APPLICATION_PAUSED` / `FOCUS_OUT` immediately clears local touch state and calls `session.flush_stop_intent()`.
- **Export Preset (`[preset.2]` in [export_presets.cfg](../export_presets.cfg)):** `org.signallost.game`, version `0.8.2` (`82`), `arm64-v8a`, `minSdk 24` / `targetSdk 36`, GL Compatibility + `import_etc2_astc=true`, landscape immersive mode, permissions `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, excluding dev/benchmark/MCP/test assets via [build_android_apk.sh](../tools/build_android_apk.sh).

---

## 3. Verified APK Artifact

- **File:** `build/android/signal-lost-v0.8.2-debug.apk` (`30,064,206 B`, v2+v3 APK Signature verified via `apksigner`)
- **SHA-256:** `0926b2d2220625f1a2018298b6d45e7b9831f36eeabc75b64571768af1172341`
- **Runtime Validation:** **Pending** real Android phones (or emulator) on physical Wi-Fi.
