#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FORCE=0
if [ "${1:-}" = "--force" ]; then
  FORCE=1
fi

VERSION="$(sed -n 's/^config\/version="\([^"]*\)"/\1/p' project.godot | head -n 1)"
if [ -z "$VERSION" ]; then
  echo "ERROR: Could not read config/version from project.godot." >&2
  exit 1
fi
GODOT_VER="$(godot --version | tr -d '\r')"

if grep -q "McpBridge" project.godot; then
  echo "ERROR: McpBridge found in project.godot; remove MCP autoload before release export." >&2
  exit 1
fi

LINUX_ZIP="build/dist/Signal-Lost-v${VERSION}-Linux-x86_64.zip"
WIN_ZIP="build/dist/Signal-Lost-v${VERSION}-Windows-x86_64.zip"
LINUX_STAGE="build/linux/v${VERSION}/stage"
WIN_STAGE="build/windows/v${VERSION}/stage"
SUMS="build/dist/SHA256SUMS-v${VERSION}.txt"

for target in "$LINUX_ZIP" "$WIN_ZIP"; do
  if [ -e "$target" ] && [ "$FORCE" -ne 1 ]; then
    echo "ERROR: Refusing to overwrite existing release archive: $target (bump config/version or pass --force)." >&2
    exit 1
  fi
done

rm -rf "$LINUX_STAGE" "$WIN_STAGE"
mkdir -p "$LINUX_STAGE" "$WIN_STAGE" build/dist

echo "[1/4] Exporting Linux x86_64 (v$VERSION)..."
godot --headless --path . --export-release "Linux" "$LINUX_STAGE/signal-lost.x86_64"

echo "[2/4] Exporting Windows x86_64 (v$VERSION)..."
godot --headless --path . --export-release "Windows Desktop" "$WIN_STAGE/signal-lost.exe"

write_package_docs() {
  local dir="$1"
  local bin="$2"
  cp assets/PROVENANCE.md "$dir/ASSETS_PROVENANCE.md"
  cp docs/REMOTE_MULTIPLAYER_TAILSCALE.md "$dir/TAILSCALE_GUIDE.md"
  cat > "$dir/VERSION.txt" <<EOF
SIGNAL LOST v$VERSION
Godot Engine: $GODOT_VER
Default Wire Protocol: Lossless v5 (ENet range-coder + unchanged-input suppression)
Experimental Candidate: Compact v7 (--compact-snapshots)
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
    --development         Allow host-only starts for development

CONTROLS:
  WASD / Arrows   Move
  Shift (hold)    Sprint (louder outside spawn sanctuary)
  E (hold)        Repair Terminal (6s), Relay (18s solo / 6s coop), Rescue (3s), Extract (1s)
  F               Toggle Flashlight (120s active battery; low warning at 15s)
  Esc             Pause Menu / How to Play / Settings

MODES:
  Solo Practice   Click "Solo Practice" on main menu for instant 1-player exploration.
  Host Game       Start with 2–10 total players (4–7 recommended). Keep listen address 0.0.0.0 and UDP port 31853, click Create Lobby, then Copy address.
  Join Game       Enter Host LAN IPv4 (192.168.x.x / 10.x.x.x) or Tailscale IPv4 (100.x.y.z), port 31853.

All multiplayer uses direct peer-to-peer ENet UDP on port 31853 with zero internet or cloud dependency.
See TAILSCALE_GUIDE.md for optional long-distance virtual LAN instructions.
See ASSETS_PROVENANCE.md for asset attribution and licensing (project original work & embedded Godot fonts).
EOF
}

write_package_docs "$LINUX_STAGE" "signal-lost.x86_64"
write_package_docs "$WIN_STAGE" "signal-lost.exe"

echo "[3/4] Creating release ZIP archives..."
(cd "$LINUX_STAGE" && zip -r9 "../../../dist/Signal-Lost-v${VERSION}-Linux-x86_64.zip" .)
(cd "$WIN_STAGE" && zip -r9 "../../../dist/Signal-Lost-v${VERSION}-Windows-x86_64.zip" .)

echo "[4/4] Generating SHA-256 checksums & sizes..."
(
  cd build/dist
  sha256sum "Signal-Lost-v${VERSION}-Linux-x86_64.zip" "Signal-Lost-v${VERSION}-Windows-x86_64.zip" > "SHA256SUMS-v${VERSION}.txt"
)
sha256sum "$LINUX_STAGE/signal-lost.x86_64" "$WIN_STAGE/signal-lost.exe" "$WIN_STAGE/signal-lost.pck" >> "$SUMS"

echo "=== Compressed packages ==="
ls -lh "$LINUX_ZIP" "$WIN_ZIP"
echo "=== Uncompressed stage sizes ==="
du -sh "$LINUX_STAGE" "$WIN_STAGE"
cat "$SUMS"