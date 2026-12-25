# SIGNAL LOST — Phase 08B.2 Closure Report
## Desktop Release Closure, Documentation Consolidation & Distribution

**Date:** 2026-12-26  
**Project Version:** `0.8.2`  
**Godot Engine:** `4.7.2.stable.arch_linux.ed1daf0bf` (GL Compatibility, Mesa Intel UHD Graphics ADL-S GT0.5)  
**Branch / Git Base:** `phase-05e-environments` at `0e5c21e9` (no commits or pushes made in this session)

---

## 1. Executive Summary

Phase 08B.2 closed standalone desktop packaging, exported Linux runtime validation, Phase 08A repository documentation consolidation, neutral virtual-LAN/Tailscale UI readiness checks, and Phase 08C Android prerequisite auditing while preserving all gameplay rules, network protocol defaults (**Lossless v5** default; **Compact v7** lab-validated candidate), and map gates (**Facility** released; **Bunker** / **Woods** gated behind `--development`).

---

## 2. Export Templates & Desktop Release Packages

Official export templates (`Godot_v4.7.2-stable_export_templates.tpz`) were installed and extracted to `~/.local/share/godot/export_templates/4.7.2.stable/` (`version.txt` = `4.7.2.stable`, providing `linux_*.x86_64`, `windows_*.exe`, `android_debug.apk`, `android_release.apk`, and `android_source.zip`).

Release archives were generated with [tools/build_desktop_releases.sh](../../../tools/build_desktop_releases.sh) from [export_presets.cfg](../../../export_presets.cfg) (`build/` gitignored):

| Artifact / File | Compressed Size | Uncompressed Size | SHA-256 |
| --- | ---: | ---: | --- |
| `build/dist/Signal-Lost-v0.8.2-Linux-x86_64.zip` | 29,824,758 B | 75,135,451 B (5 files) | `adc9bbb805cad8970490eb0b05cec8132e61e956fa196afe6ce6e5042662b3cc` |
| `signal-lost.x86_64` (embedded PCK) | — | 75,122,440 B | `aeba6e44c68f2845bd49cd85c798a6c6c219c9a0b165ee2c644df3049267a66a` |
| `build/dist/Signal-Lost-v0.8.2-Windows-x86_64.zip` | 39,383,913 B | 110,776,981 B (6 files) | `dc4b1b8d85efffc4c9786d636b3394f21051969b3b59d5e2f0873ce8d927dcb4` |
| `signal-lost.exe` | — | 109,160,960 B | `150a7c72833f5bcaca5eba12cc79d330458b8b83a047328783e997645a2d97ed` |
| `signal-lost.pck` | — | 1,603,016 B | `e52fe0f3c95f86f9fc53d76209cbfa2e954b7f693eb7380c1883bd15a86b6d08` |

Both ZIP archives include `QUICKSTART.txt`, `TAILSCALE_GUIDE.md`, `ASSETS_PROVENANCE.md`, and `VERSION.txt`. PCK export logs confirmed zero excluded development assets (`Zero forbidden dev files stored in PCK`: `.git/*`, `.mcp/*`, `benchmarks/*`, `visual_refernce/*`, `docs/*`, `tools/*`, `PHASE_*.md`, `*.py`, `*.sh`, and non-runtime regression scripts excluded; `tests/arena_workload.gd` retained as required by `ui/main.gd`).

---

## 3. Standalone Runtime Verification

### Linux `x86_64` Exported Executable
Verified against extracted `Signal-Lost-v0.8.2-Linux-x86_64.zip`:
- **Headless & graphical boot:** Exits cleanly (`signal-lost.x86_64 --headless --quit-after 5` -> exit 0; `--quit-after 30 -- --development --compact-snapshots --lan-telemetry` -> exit 0 on `OpenGL 4.6 Compatibility - Mesa Intel(R) UHD Graphics (ADL-S GT0.5)`).
- **Interactive UI & rendered captures:** Verified Main Menu, How to Play, Settings, Solo Practice Lobby, and Active Solo Round via Wayland capture (`docs/screenshots/phase-08b2-standalone/01..05`).
- **Writable telemetry path:** Running Solo Practice with `-- --lan-telemetry` wrote telemetry JSON (`11,214 B`) to `~/.local/share/godot/app_userdata/SIGNAL LOST/lan-telemetry/lan-guest-0-r1-w5-1798213484.json` (`user://lan-telemetry`).
- **Exported multi-instance localhost verification (4 peers: rendered host + 3 headless guests):**
  - **Lossless v5 (default):** exit codes `[0, 0, 0, 0]`, `errors=[]`, `fragments=3`, `exit_unlocked=true`, round completion + return-to-lobby + round-2 restart + clean disconnect; Guest 1 ENet combined rate `2,548.6 B/s` (`5.9 s`).
  - **Compact v7 (`compact_snapshots=true`):** exit codes `[0, 0, 0, 0]`, `errors=[]`, `fragments=3`, `exit_unlocked=true`, round completion + return-to-lobby + round-2 restart + clean disconnect; Guest 1 ENet combined rate `1,699.5 B/s` (`5.9 s`).

### Windows `x86_64` Status
- Export generation, PE executable + external `signal-lost.pck`, support docs, and SHA-256 verification succeeded.
- **Windows runtime validation is explicitly PENDING** (no Windows host test machine available in this session).

---

## 4. Tailscale & Virtual-LAN Audit

- **Host installation check:** `/usr/bin/tailscale` installed, `systemctl is-active tailscaled` reports `active`, `tailscale0` virtual network interface present. Host lobby listen bind defaults to `0.0.0.0:31853`.
- **Neutral address labeling:** Updated virtual-network classification in [ui/screens/session_interface.gd](../../../ui/screens/session_interface.gd) to label `100.64.0.0/10` addresses neutrally (`Virtual LAN / CGNAT: %s:%d`) rather than assuming `100.64.0.0/10` is exclusive to Tailscale.
- **Scope boundary:** No firewall rules, ACLs, or account settings were altered; no private IPv4 addresses or user identifiers were written to repository files; **remote multi-device Tailscale play remains pending** until tested with external peers.

---

## 5. Phase 08A Documentation Consolidation

- **Repository root:** Restricted to `AGENTS.md`, `README.md`, `project.godot`, and `export_presets.cfg`.
- **Consolidated documentation (`docs/`):** [TECHNICAL_REPORT.md](../../TECHNICAL_REPORT.md), [GAMEPLAY_GUIDE.md](../../GAMEPLAY_GUIDE.md), [ARCHITECTURE.md](../../ARCHITECTURE.md), [NETWORKING.md](../../NETWORKING.md), [BENCHMARK_RESULTS.md](../../BENCHMARK_RESULTS.md), [BENCHMARK_SPEC.md](../../BENCHMARK_SPEC.md), [LAN_TEST_GUIDE.md](../../LAN_TEST_GUIDE.md), [REMOTE_MULTIPLAYER_TAILSCALE.md](../../REMOTE_MULTIPLAYER_TAILSCALE.md), [ANDROID_PREPARATION.md](../../ANDROID_PREPARATION.md), [DEVELOPMENT.md](../../DEVELOPMENT.md), [GAME_DESIGN.md](../../GAME_DESIGN.md), [IMPLEMENTATION_PLAN.md](../../IMPLEMENTATION_PLAN.md), [PROGRESS.md](../../PROGRESS.md), historical reports under `docs/reports/phase-04/` through `docs/reports/phase-08/`, and screenshots under `docs/screenshots/`.
- Cross-file markdown link verification passes with **0 broken links**.

---

## 6. Android Readiness Audit (Phase 08C Input)

- **Godot templates:** `android_debug.apk` (`127,260,725 B`), `android_release.apk` (`104,803,333 B`), and `android_source.zip` (`214,418,211 B`) are installed inside `~/.local/share/godot/export_templates/4.7.2.stable/`.
- **Host toolchain missing:** `java`, `javac`, `adb`, `sdkmanager`, `apksigner`, `keytool`, and local Android SDK directories are not installed yet on the development machine. See [docs/ANDROID_PREPARATION.md](../../ANDROID_PREPARATION.md) for touch-input scope and Phase 08C setup prerequisites.

---

## 7. Verification Summary & Retained Invariants

- Key regression suites (`tests/interface_regression.gd`, `tests/wire_efficiency_regression.gd`, `tests/door_recovery_regression.gd`, `tests/compact_snapshot_regression.gd`, and Python `unittest`) re-executed after final documentation edits — see latest terminal outputs recorded in Phase 08B.2 verification.
- `McpBridge` autoload confirmed absent from [project.godot](../../../project.godot).
- **Retained invariants:** Lossless v5 default, Compact v7 Phase 07 release candidate, Bunker/Woods development-gated, physical LAN Wi-Fi / remote Tailscale / Windows runtime validations explicitly marked pending, zero unauthorized git commits or pushes.
