# Phase 08C Android Preparation Audit

Scope: Read-only architectural assessment and environment check prior to Phase 08C Android implementation. **No mobile controls, mobile UI changes, or Android builds are implemented in Phase 08B / 08B.2.**

---

## 1. Host Environment Check (Step 12 Audit)

Verified on current Arch Linux / Omarchy system:
- **Java / JDK (`java`, `javac`, `keytool`):** **Missing** (`jdk17-openjdk` not installed).
- **Android SDK (`sdkmanager`, platforms, build-tools):** **Missing** (no `/opt/android*` or `~/Android*`).
- **Android Platform Tools (`adb`):** **Missing** (`android-tools` not installed).
- **Android Signing (`apksigner`, `debug.keystore`):** **Missing**.
- **Godot `4.7.2.stable` Android Export Templates:** Check `~/.local/share/godot/export_templates/4.7.2.stable/android_*.apk` alongside official `4.7.2.stable` templates.

---

## 2. Input & Architecture Readiness

- **Clean Input Decoupling ([ui/main.gd](../ui/main.gd)):** Gameplay reads only `session.direction`, `session.sprint`, `session.interact`, and `session.flashlight`. Phase 08C virtual thumbstick + buttons can write directly into those four fields on `OS.has_feature("mobile")` without touching gameplay or networking.
- **Desktop Windowing Guards Required in 08C:** [ui/main.gd](../ui/main.gd) (`DisplayServer.window_set_vsync_mode()`, window focus signals) and [ui/screens/session_interface.gd](../ui/screens/session_interface.gd) (`Window mode` OptionButton) should be gated behind `not OS.has_feature("mobile")`.
- **Viewport & Graphics:** `project.godot` uses `880×675` (`canvas_items` stretch) and `GL Compatibility`, matching mobile OpenGL ES 3.0. Phase 08C Android export presets must enable ETC2/ASTC texture compression (`texture_format/etc2_astc=true`) and declare `INTERNET`, `ACCESS_NETWORK_STATE`, and `ACCESS_WIFI_STATE` permissions.
