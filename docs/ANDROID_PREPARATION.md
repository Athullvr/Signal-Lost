# Phase 08C Android Preparation Audit

Scope: Read-only architectural assessment of desktop UI, input handling, viewport scaling, and packaging prerequisites prior to Android implementation in Phase 08C. **No Android builds or touch controls are implemented in Phase 08B.**

---

## 1. Input Abstraction (Cleanly Decoupled)

Inspecting [ui/main.gd](../../ui/main.gd) lines 250–255 confirms gameplay networking is already cleanly decoupled from physical input hardware:
- `session.direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")`
- `session.sprint = enabled and Input.is_action_pressed("sprint")`
- `session.interact = enabled and Input.is_action_pressed("rescue")`
- `if enabled and Input.is_action_just_pressed("flashlight"): session.flashlight = not session.flashlight`

**Phase 08C integration path:** Add a touch HUD overlay (`CanvasLayer`, active on `OS.has_feature("mobile")`) driving a virtual thumbstick (`direction` + optional sprint threshold or Sprint toggle) and 3 touch buttons (`Interact E`, `Flashlight F`, `Pause Esc`) directly into those `session` intent fields (zero changes needed in `networking/` or `gameplay/`).

---

## 2. Desktop Assumptions Requiring Guards in Phase 08C

1. **Window & VSync APIs:**
   - [ui/main.gd](../../ui/main.gd) calls `DisplayServer.window_set_vsync_mode()` and connects `get_window().focus_entered` / `focus_exited`.
   - [ui/screens/session_interface.gd](../../ui/screens/session_interface.gd) shows a `Window mode` selector (`Windowed` / `Fullscreen`).
   - **Action for 08C:** Gate desktop window mode controls and `window_set_vsync_mode()` behind `not OS.has_feature("mobile")` and keep touchscreen app pause/resume (`NOTIFICATION_APPLICATION_PAUSED` / `RESUMED`) handled cleanly.
2. **Viewport & Responsive Touch Targets:**
   - `project.godot` uses `880×675` base resolution with `stretch/mode="canvas_items"`. Notice `_lobby_columns.columns = 2 if size.x >= 820.0 else 1` already adapts to portrait/narrow screens, and menus wrap inside `ScrollContainer`.
   - Minimum button height `42 px` works at `880×675`; mobile buttons (`Interact`, `Flashlight`, `Sprint`, `Copy`) should scale comfortably (≥ `56 dp` physical equivalents) and keep HUD edge margins clear of system cutouts/navigation bars.
3. **Renderer & Texture Formats:**
   - Already uses `GL Compatibility` (`renderer/rendering_method="gl_compatibility"`), avoiding Vulkan driver fragmentation on mid/low-tier Android GPUs.
   - Export preset for Android must enable **ETC2/ASTC** texture compression (`texture_format/etc2_astc=true`, unlike desktop S3TC/BPTC).

---

## 3. Prerequisites Required Before Starting Phase 08C

- **OpenJDK 17** (`jdk17-openjdk`)
- **Android SDK Command-line Tools** (Platform API 34+, Build-Tools, NDK if needed by plugins—none needed for pure GDScript)
- **Godot `4.7.2.stable` Android export templates** (`android_debug.apk` / `android_release.apk` in `~/.local/share/godot/export_templates/4.7.2.stable/`)
- **Android Debug Keystore** (`debug.keystore`) & `INTERNET` + `ACCESS_NETWORK_STATE` + `ACCESS_WIFI_STATE` permissions in Android preset (required for ENet UDP sockets over Wi-Fi / Tailscale).
