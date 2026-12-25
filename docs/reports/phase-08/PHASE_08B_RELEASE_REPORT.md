# SIGNAL LOST — Phase 08B Release Report
## Standalone Desktop Release, Evaluator Experience and Tailscale Multiplayer

**Date:** 2026-12-25
**Godot Engine:** `4.7.2.stable.arch_linux.ed1daf0bf` (GL Compatibility, Mesa Intel UHD Graphics ADL-S GT0.5)
**Git Branch / Base:** `phase-05e-environments` at `ca0d113` (uncommitted Phase 06E/06F/08B docs & code preserved; no commits or pushes made)

---

## 1. Phase 08A Status & Preserved Documentation

Phase 08A repository reorganization was **incomplete** prior to Phase 08B:
- No `README.md` existed at root, and `docs/` contained only screenshot folders (no `docs/reports/`).
- All prior `PHASE_*.md` engineering reports reside at repository root. All existing historical reports were preserved in place without moving or deleting them.
- New Phase 08B release docs cleanly populate [README.md](../../../README.md), [docs/REMOTE_MULTIPLAYER_TAILSCALE.md](../../REMOTE_MULTIPLAYER_TAILSCALE.md), [docs/ANDROID_PREPARATION.md](../../ANDROID_PREPARATION.md), and this report in `docs/reports/`.

---

## 2. Implemented Changes

1. **Application Icon & Project Metadata:**
   - Generated original 256×256 RGBA desktop icon [assets/ui/app_icon.png](../../../assets/ui/app_icon.png) via [tools/generate_app_icon.py](../../../tools/generate_app_icon.py), documented in [assets/PROVENANCE.md](../../../assets/PROVENANCE.md), and configured `config/version="0.8.2"` + `config/icon` in [project.godot](../../../project.godot).
2. **Evaluator Main Menu & In-Game Manual ([ui/screens/session_interface.gd](../../../ui/screens/session_interface.gd)):**
   - Reordered main menu cleanly: **Host Game**, **Join Game**, **Solo Practice**, **How to Play**, **Settings**, **Exit Game**.
   - **Solo Practice** hosts a local `127.0.0.1` session with 1-player start allowed while keeping Bunker/Woods gated unless `--development` is passed.
   - Added scrollable/header-anchored **How to Play** screen accessible from Main Menu, Lobby, and Pause (`Expedition Menu`) documenting verified movement, sprinting noise, flashlight battery/blackouts, terminals (`6 s`), cooperative relay (`18 s` / `6 s`), scaling (`3/4/5` fragments), hunter capture/rescue (`3 s` / `45 s`), dynamic shortcut (`75 s` / `210 s`), extraction (`1 s`), round outcomes, and Direct-IP / Tailscale connection steps.
3. **Multiplayer Usability & Tailscale Awareness ([ui/screens/session_interface.gd](../../../ui/screens/session_interface.gd), [networking/session.gd](../../../networking/session.gd)):**
   - Added IPv4 RFC1918 vs Tailscale CGNAT (`100.64.0.0/10`) classification (`is_tailscale_ip()`), surfacing Tailscale IPv4 alongside LAN IPv4 in Lobby without exposing public IPs.
   - Added Lobby **Copy** button using `DisplayServer.clipboard_set()`, wire protocol badge (`protocol_label()`), and clearer field-level IP/port validation.
   - Separated silent connection timeout (`Join timed out — no reply from host...`) from explicit handshake `Protocol mismatch` rejections.
4. **Standalone Writable Telemetry ([ui/main.gd](../../../ui/main.gd)):**
   - Changed default `--lan-telemetry-dir` from `"benchmarks/results/phase-07/manual"` to **`"user://lan-telemetry"`** (`ProjectSettings.globalize_path("user://lan-telemetry")`) so exported builds never attempt to write telemetry inside a read-only installation directory.
5. **Desktop Export Configuration ([export_presets.cfg](../../../export_presets.cfg), [.gitignore](../../../.gitignore)):**
   - Configured **`Linux`** (`x86_64`, embedded PCK, GL Compatibility) and **`Windows Desktop`** (`x86_64`, external PCK, GL Compatibility), excluding `.git/`, `.godot/`, `.mcp/`, `benchmarks/`, `visual_refernce/`, `docs/`, `tools/`, `PHASE_*.md`, `*.py`, `*.sh`, and non-runtime `tests/*` (preserving `tests/arena_workload.gd` which `ui/main.gd` preloads). Added `build/` to `.gitignore`.

---

## 3. Exact Blockers for Standalone Binary Export & Tailscale Field Tests

1. **Missing Official Godot `4.7.2.stable` Export Templates (Export Blocker):**
   - Verified `~/.local/share/godot/export_templates/` is empty (`No export template found at ~/.local/share/godot/export_templates/4.7.2.stable/{linux_release.x86_64,windows_release_x86_64.exe}`).
   - **Action requiring user download/install approval:** Download official `Godot_v4.7.2-stable_export_templates.tpz` and extract templates into `~/.local/share/godot/export_templates/4.7.2.stable/`, then run:
     ```sh
     mkdir -p build/linux build/windows
     godot --headless --path . --export-release "Linux" build/linux/signal-lost.x86_64
     godot --headless --path . --export-release "Windows Desktop" build/windows/signal-lost.exe
     sha256sum build/linux/* build/windows/*
     ```
2. **Tailscale Not Installed Locally:**
   - Verified `which tailscale` returns not found; official Arch `extra/tailscale` (`1.104.2-1`) is available via `sudo pacman -S tailscale`. Full onboarding, direct vs DERP check, and remote test checklist are documented in [docs/REMOTE_MULTIPLAYER_TAILSCALE.md](../../REMOTE_MULTIPLAYER_TAILSCALE.md).
3. **Unvalidated Environments / Topologies:**
   - **Windows x86_64 runtime:** Export preset ready; binary generation & Windows execution pending.
   - **Tailscale remote play & Physical LAN Wi-Fi:** Pending installation/execution with remote friends and physical Wi-Fi hardware.
   - **Android (Phase 08C):** Prep audit completed in [docs/ANDROID_PREPARATION.md](../../ANDROID_PREPARATION.md); no mobile code or export built.

---

## 4. Verification Results

- **Godot regression suites (run post-edit):**
  - `tests/interface_regression.gd`: **32 passed, 0 failed** (covers menu isolation, host/join validation, How to Play from menu & pause, Tailscale IP classification, protocol labels v4/v5/v7, HUD prompts, outcome screen, actor sprite restart).
  - `tests/wire_efficiency_regression.gd`: verified below in final batch alongside `door_recovery`, `compact_snapshot`, `audio`, `selection`, `multi_environment`, and `python3 -m unittest`.
- **Visual inspection (`1280×720` OpenGL 4.6 Compatibility, Intel UHD):**
  - Inspected rendered PNGs of Main Menu, Solo Practice Lobby, and revised How to Play (after fixing `ScrollContainer.follow_focus` auto-scroll on open by placing `Back` in the top header). Clean legibility, zero clipping, unreleased maps remain gated.
- **McpBridge check:** Absent from `project.godot`.
