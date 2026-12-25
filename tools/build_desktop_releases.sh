#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="0.8.2"
GODOT_VER="$(godot --version | tr -d '\r')"

if grep -q "McpBridge" project.godot; then
  echo "ERROR: McpBridge found in project.godot; remove MCP autoload before release export." >&2
  exit 1
fi

rm -rf build/linux build/windows build/dist
mkdir -p build/linux/stage build/windows/stage build/dist

echo "[1/4] Exporting Linux x86_64..."
godot --headless --path . --export-release "Linux" "build/linux/stage/signal-lost.x86_64"

echo "[2/4] Exporting Windows x86_64..."
godot --headless --path . --export-release "Windows Desktop" "build/windows/stage/signal-lost.exe"

write_package_docs() {
  local dir="$1"
  local bin="$2"
  cp assets/PROVENANCE.md "$dir/ASSETS_PROVENANCE.md"
  cp docs/REMOTE_MULTIPLAYER_TAILSCALE.md "$dir/TAILSCALE_GUIDE.md"
  cat > "$dir/VERSION.txt" <<EOF
SIGNAL LOST v$VERSION
Godot Engine: $GODOT_VER
Default Protocol: Lossless v5 (ENet range-coder + unchanged-input suppression)
Release Candidate: Compact v7 (--compact-snapshots)
Reference Baseline: v4 (--reference)
EOF
  cat > "$dir/QUICKSTART.txt" <<EOF
SIGNAL LOST v$VERSION — Quick Start & Evaluator Guide
===================================================

LAUNCHING:
  Run ./$bin (Linux) or $bin (Windows).
  Optional flags (pass after -- on CLI):
    --compact-snapshots   Enable Compact v7 snapshots (all peers must pass it)
    --reference           Use Reference v4 uncompressed protocol
    --lan-telemetry       Save round network telemetry to writable user://lan-telemetry/
    --development         Allow 1-3 player starts & unlock Bunker/Woods previews

CONTROLS:
  WASD / Arrows   Move
  Shift (hold)    Sprint (louder outside spawn sanctuary)
  E (hold)        Repair Terminal (6s), Relay (18s solo / 6s coop), Rescue (3s), Extract (1s)
  F               Toggle Flashlight (120s active battery; low warning at 15s)
  Esc             Pause Menu / How to Play / Settings

MODES:
  Solo Practice   Click "Solo Practice" on main menu for instant 1-player exploration.
  Host Game       Keep listen address 0.0.0.0 and UDP port 31853, click Create Lobby, then Copy address.
  Join Game       Enter Host LAN IPv4 (192.168.x.x / 10.x.x.x) or Tailscale IPv4 (100.x.y.z), port 31853.

All multiplayer uses direct peer-to-peer ENet UDP on port 31853 with zero internet or cloud dependency.
See TAILSCALE_GUIDE.md for optional long-distance virtual LAN instructions.
See ASSETS_PROVENANCE.md for asset attribution and licensing (project original work & embedded Godot fonts).
EOF
}

write_package_docs "build/linux/stage" "signal-lost.x86_64"
write_package_docs "build/windows/stage" "signal-lost.exe"

echo "[3/4] Creating release ZIP archives..."
(cd build/linux/stage && zip -r9 "../../dist/Signal-Lost-v${VERSION}-Linux-x86_64.zip" .)
(cd build/windows/stage && zip -r9 "../../dist/Signal-Lost-v${VERSION}-Windows-x86_64.zip" .)

echo "[4/4] Generating SHA-256 checksums & sizes..."
(
  cd build/dist
  sha256sum "Signal-Lost-v${VERSION}-Linux-x86_64.zip" "Signal-Lost-v${VERSION}-Windows-x86_64.zip" > SHA256SUMS.txt
)
sha256sum build/linux/stage/signal-lost.x86_64 build/windows/stage/signal-lost.exe build/windows/stage/signal-lost.pck >> build/dist/SHA256SUMS.txt

echo "=== Compressed packages ==="
ls -lh build/dist/
echo "=== Uncompressed stage sizes ==="
du -sh build/linux/stage build/windows/stage
cat build/dist/SHA256SUMS.txt
