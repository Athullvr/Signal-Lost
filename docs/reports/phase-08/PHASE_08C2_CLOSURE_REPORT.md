# SIGNAL LOST — Phase 08C.2 Closure Report
## Desktop Visual Regression, Release Versioning & Cross-Platform Preparation

**Date:** 2026-12-26  
**Cross-Platform Version:** `0.9.0` (Android `versionCode 90`)  
**Godot Engine:** `4.7.2.stable.arch_linux.ed1daf0bf` (GL Compatibility)  
**Branch State:** `phase-05e-environments` (all changes preserved uncommitted; no commits or pushes issued)

---

## 1. Desktop Visual Regression Verification (`94b4f47` vs `HEAD`)

Comparing matched pre-Android (`94b4f47`) and post-Android desktop builds exposed **one real regression** introduced when `window/stretch/aspect="expand"` was set globally in `project.godot`:
- **Defect Found:** On tiled desktop windows taller than 4:3 (e.g. half-screen `930×1042`), `"expand"` expanded the canvas viewport from `880×675` to `880×985`, pushing `ArenaView`'s height-based zoom from `1.339286` up to the `1.8` cap.
- **Fix Applied:** Removed `window/stretch/aspect="expand"` from [project.godot](../../../project.godot) (restoring `"keep"` on desktop) and enabled `Window.CONTENT_SCALE_ASPECT_EXPAND` at runtime in [ui/main.gd](../../../ui/main.gd) **only** when `OS.has_feature("mobile")`.

### Post-Fix Comparison Results (`Image.compute_image_metrics` vs `94b4f47`)
| Capture (`docs/screenshots/phase-08c2-desktop/`) | Size Match | Mean Diff (0–255) | Max Diff | Notes |
| --- | --- | ---: | ---: | --- |
| `ui_menu_880x675.png` | Yes | `0.000` | `0.0` | Bit-identical desktop title menu (`touch_vis=false`) |
| `ui_menu_1280x720.png` | Yes | `0.000` | `0.0` | Bit-identical `16:9` desktop menu (`vp_rect=880×675`) |
| `ui_hud_1280x720.png` | Yes | `0.00016` | `1.0` | Identical framing (`zoom=1.339286`, `F   FLASHLIGHT`, `Esc   Menu`) |
| `ui_hud_880x675.png` | Yes | `0.00308` | `28.0` | Live particle frame delta (`PSNR 72.04 dB`); `audio=true` |
| `env_facility_1280x720.png` | Yes | `0.04362` | `114.0` | Matched seed `2026`, crisp textures/beam/actors (`PSNR 59.15 dB` particles) |
| `env_bunker_1280x720.png` | Yes | `0.02706` | `78.0` | Matched seed `2026`, lighting/occlusion intact (`PSNR 62.15 dB`) |
| `env_woods_1280x720.png` | Yes | `0.00921` | `4.0` | Matched seed `2026`, mist/canopy/beam intact (`PSNR 68.49 dB`) |

ETC2/ASTC texture import (`import_etc2_astc=true` in `project.godot`) introduced zero observable texture degradation on desktop (`preset.0` and `preset.1` keep `texture_format/etc2_astc=false`).

---

## 2. Release Preservation & Non-Overwriting `v0.9.0` Artifacts

- **Original `v0.8.2` Archive Investigation:** `build/` is gitignored, and `tools/build_desktop_releases.sh` previously executed `rm -rf build/linux build/windows build/dist`, overwriting the original `v0.8.2` ZIPs (`adc9bbb...`, `dc4b1b8d...`). Those ZIPs are not recoverable byte-identically due to ZIP/PCK timestamps, though source `94b4f47` remains in Git. However, the **exact extracted pre-08C Linux executable** (`signal-lost.x86_64`, `75,122,440 B`, SHA-256 `aeba6e44c68f2845bd49cd85c798a6c6c219c9a0b165ee2c644df3049267a66a`) and its 4 support docs survived in `/tmp/linux-standalone-eval/` and were preserved under `build/archive/v0.8.2/linux/`.
- **Overwrite Prevention:** Updated [build_desktop_releases.sh](../../../tools/build_desktop_releases.sh) and [build_android_apk.sh](../../../tools/build_android_apk.sh) to stage per-version (`build/{linux,windows,android}/v<ver>/`) and fail with an error if a target artifact already exists in `build/dist/` without `--force`. Verified refusal guard (`OVERWRITE_GUARD_OK`).

### Generated `v0.9.0` Distributables (`build/dist/SHA256SUMS-v0.9.0.txt`)
| Artifact | Size | SHA-256 | Notes |
| --- | ---: | --- | --- |
| `Signal-Lost-v0.9.0-Linux-x86_64.zip` | 29,847,355 B | `7b264a3ffa14858e1fb8ae48090f7c5dfa09c1fea83b76bdc9b3e9267a9d449b` | Embedded PCK `82b35d7...`; zero dev files |
| `Signal-Lost-v0.9.0-Windows-x86_64.zip` | 39,406,532 B | `087efbcbe67f34948529d44fe02b702a3382217652d8049c1ae44e417974ee15` | External `signal-lost.pck` (`4a3e55f...`); runtime pending |
| `Signal-Lost-v0.9.0-Android-arm64-debug.apk` | 30,064,206 B | `6e5350c5b791d9ad4a0af8e29c244e699cf2653ec01fc3457f150ace5febb001` | `org.signallost.game`, `versionCode 90`, `apksigner` v2+v3 verified, `ZERO_FORBIDDEN_IN_APK` |

Wire defaults (**Lossless v5** default; **Compact v7** lab-validated candidate) and environment gates (**Facility** released; **Bunker** / **Woods** `--development` gated) remain unchanged.

---

## 3. Documentation, Guides & Final Verification

- Added [CHANGELOG.md](../../../CHANGELOG.md) covering `v0.8.2 → v0.9.0` factual changes and limitations.
- Updated [REMOTE_MULTIPLAYER_TAILSCALE.md](../../REMOTE_MULTIPLAYER_TAILSCALE.md) with clear Windows & Linux participant onboarding, UDP `31853`, wire-flag matching, and telemetry/bug reporting steps (zero private IPs exposed).
- Updated [ANDROID_MULTIPLAYER_GUIDE.md](../../ANDROID_MULTIPLAYER_GUIDE.md) with verified `v0.9.0` APK paths/checksums and an 11-item **Linux Laptop Host + 2–4 Android Phone Guests** physical Wi-Fi checklist (kept strictly separate from Tailscale WAN tests).
- Final post-edit checks (`android_mobile_regression`, `interface_regression`, `wire_efficiency_regression`, `door_recovery_regression`, `compact_snapshot_regression`, `python3 -m unittest`, markdown link integrity, `McpBridge` absence, `v0.9.0` desktop runtime verification) reported in Phase 08C.2 closure verification.
- **Unresolved Pending Validations:** Physical Android phone execution, Windows desktop runtime, remote Tailscale play, and multi-device physical Wi-Fi validation.
