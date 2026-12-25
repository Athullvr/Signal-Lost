#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="0.8.2"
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

rm -rf build/android
mkdir -p build/android

APK="build/android/signal-lost-v${VERSION}-debug.apk"
echo "[1/3] Exporting Android APK (debug-signed, ARM64)..."
godot --headless --path . --export-debug "Android" "$APK"

echo "[2/3] Verifying APK signature and contents..."
"$APKSIGNER" verify --verbose --print-certs "$APK"
sha256sum "$APK" > build/android/SHA256SUMS.txt
ls -lh "$APK"
cat build/android/SHA256SUMS.txt

echo "[3/3] Checking packaged APK assets..."
unzip -l "$APK" | head -n 45
cat > build/android/VERSION.txt <<EOF
SIGNAL LOST v$VERSION (Android ARM64 Debug-Signed APK)
Godot Engine: $GODOT_VER
Package ID: org.signallost.game
Default Protocol: Lossless v5 (desktop-compatible ENet UDP port 31853)
Experimental Candidate: Compact v7 (dev testing toggle only)
EOF