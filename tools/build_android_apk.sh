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
  echo "ERROR: McpBridge found in project.godot; remove MCP autoload before Android export." >&2
  exit 1
fi

export JAVA_HOME="${JAVA_HOME:-$HOME/Android/jdk-17}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"

if ! command -v java >/dev/null || ! command -v keytool >/dev/null; then
  echo "ERROR: OpenJDK 17 missing (expected at $JAVA_HOME)." >&2
  exit 1
fi

APKSIGNER="$(find "$ANDROID_HOME/build-tools" -name apksigner 2>/dev/null | sort -V | tail -n 1 || true)"
if [ -z "$APKSIGNER" ]; then
  echo "ERROR: Android build-tools apksigner missing under $ANDROID_HOME/build-tools." >&2
  exit 1
fi

APK_NAME="Signal-Lost-v${VERSION}-Android-arm64-debug.apk"
STAGE_DIR="build/android/v${VERSION}"
DIST_APK="build/dist/$APK_NAME"
SUMS="build/dist/SHA256SUMS-v${VERSION}.txt"

if [ -e "$DIST_APK" ] && [ "$FORCE" -ne 1 ]; then
  echo "ERROR: Refusing to overwrite existing APK: $DIST_APK (bump config/version or pass --force)." >&2
  exit 1
fi

rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR" build/dist

echo "[1/3] Exporting Android APK (debug-signed, ARM64, v$VERSION)..."
godot --headless --path . --export-debug "Android" "$STAGE_DIR/$APK_NAME"
cp -f "$STAGE_DIR/$APK_NAME" "$DIST_APK"

echo "[2/3] Verifying APK signature and updating checksums..."
"$APKSIGNER" verify --verbose --print-certs "$DIST_APK"
(
  cd build/dist
  sha256sum "$APK_NAME" >> "SHA256SUMS-v${VERSION}.txt"
)
ls -lh "$DIST_APK"
tail -n 2 "$SUMS"

echo "[3/3] Checking packaged APK exclusions..."
if unzip -l "$DIST_APK" | grep -qE "benchmarks/|visual_refernce/|PHASE_|\.mcp/|tools/|tests/.*regression"; then
  echo "ERROR: Forbidden development files found inside $DIST_APK" >&2
  exit 1
fi
echo "ZERO_FORBIDDEN_IN_APK"
cat > "$STAGE_DIR/VERSION.txt" <<EOF
SIGNAL LOST v$VERSION (Android ARM64 Debug-Signed APK)
Godot Engine: $GODOT_VER
Package ID: org.signallost.game
Default Wire Protocol: Lossless v5 (desktop-compatible ENet UDP port 31853)
Experimental Candidate: Compact v7 (dev testing toggle only)
EOF