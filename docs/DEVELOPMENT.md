# SIGNAL LOST — Developer Workflow & Packaging

## Environment
- **Engine:** Godot `4.7.2.stable.arch_linux.ed1daf0bf` (GL Compatibility renderer)
- **OS:** Arch Linux / Omarchy
- **Python:** 3.14+ (benchmark harness, asset generators, and summary scripts use Python stdlib only)

## Running Tests & Verification Suites

```sh
# All Godot unit & regression suites
for s in tests/*_regression.gd; do godot --headless --path . --script "$s"; done

# Python benchmark / invariant unit tests
python3 -m unittest discover -s tests -v

# Staged 4-peer 3-environment run (requires loopback UDP outside sandbox)
godot --path . --script tools/environment_rounds.gd -- --development --compact-snapshots --force-recovery --no-screenshots --skip-interface
```

Always confirm `grep -n McpBridge project.godot` returns nothing before running official benchmarks or release exports. Never run Godot MCP gameplay sessions concurrently with network benchmarks.

## Exporting Standalone Releases

Requires official Godot `4.7.2.stable` export templates extracted to `~/.local/share/godot/export_templates/4.7.2.stable/`:

```sh
mkdir -p build/linux build/windows
godot --headless --path . --export-release "Linux" build/linux/signal-lost.x86_64
godot --headless --path . --export-release "Windows Desktop" build/windows/signal-lost.exe
```

Production exports use [export_presets.cfg](../export_presets.cfg), excluding `.git/`, `.godot/`, `.mcp/`, `benchmarks/`, `visual_refernce/`, `.local-evidence/`, `.markdown-collab/`, `build/`, `docs/`, `tools/`, Python scripts, and unit regression files. Notice `tests/arena_workload.gd` is retained so `res://ui/main.gd` resolves cleanly at runtime.
