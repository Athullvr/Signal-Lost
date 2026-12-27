#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
dist="$root/build/dist"
config="$root/tools/packaging"

FORCE=0
if [[ "${1:-}" == "--force" ]]; then
  FORCE=1
fi

version="$(sed -n 's/^config\/version="\([^"]*\)"/\1/p' "$root/project.godot" | head -n 1)"
if [[ -z "$version" ]]; then
  echo "ERROR: Could not read config/version from project.godot." >&2
  exit 1
fi

name="Signal-Lost-v${version}"
appimage="$name-Linux-x86_64.AppImage"
setup="$name-Windows-x86_64-Setup.exe"
checksums="SHA256SUMS-v${version}-native-installers.txt"
unified="SHA256SUMS-v${version}.txt"

tools_tmp="$(find /tmp -maxdepth 1 -type d -name 'signal-native-tools.*' 2>/dev/null | head -n 1 || true)"
appimagetool="${APPIMAGETOOL:-$(command -v appimagetool || true)}"
if [[ -z "$appimagetool" && -n "$tools_tmp" && -x "$tools_tmp/appimagetool" ]]; then
  appimagetool="$tools_tmp/appimagetool"
fi
makensis="${MAKENSIS:-$(command -v makensis || true)}"
if [[ -z "$makensis" && -n "$tools_tmp" && -x "$tools_tmp/usr/bin/makensis" ]]; then
  makensis="$tools_tmp/usr/bin/makensis"
  export NSISCONFDIR="${NSISCONFDIR:-$tools_tmp/etc}"
  export NSISDIR="${NSISDIR:-$tools_tmp/usr/share/nsis}"
fi
APPIMAGETOOL_RUNTIME_FILE="${APPIMAGETOOL_RUNTIME_FILE:-${tools_tmp:+$tools_tmp/runtime-x86_64}}"

[[ -n "$appimagetool" && -x "$appimagetool" ]] || { echo "ERROR: appimagetool missing" >&2; exit 1; }
[[ -n "$makensis" && -x "$makensis" ]] || { echo "ERROR: makensis missing" >&2; exit 1; }
[[ -n "${APPIMAGETOOL_RUNTIME_FILE:-}" && -s "$APPIMAGETOOL_RUNTIME_FILE" ]] || {
  echo "ERROR: Set APPIMAGETOOL_RUNTIME_FILE to the upstream x86_64 runtime" >&2
  exit 1
}

for output in "$appimage" "$setup" "$checksums"; do
  if [[ -e "$dist/$output" ]] && [[ "$FORCE" -ne 1 ]]; then
    printf 'Refusing to overwrite %s (bump config/version or pass --force)\n' "$dist/$output" >&2
    exit 1
  fi
done
(
  cd "$dist"
  grep -F "  ${name}-" "$unified" | sha256sum -c
)

stage="$(mktemp -d "$root/build/native-stage.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/linux" "$stage/windows" "$stage/SignalLost.AppDir/usr/bin"
unzip -q "$dist/$name-Linux-x86_64.zip" -d "$stage/linux"
unzip -q "$dist/$name-Windows-x86_64.zip" -d "$stage/windows"

appdir="$stage/SignalLost.AppDir"
install -m755 "$stage/linux/signal-lost.x86_64" "$appdir/usr/bin/signal-lost"
install -m755 "$config/AppRun" "$appdir/AppRun"
install -m644 "$config/org.signallost.game.desktop" "$appdir/"
install -m644 "$root/assets/ui/app_icon.png" "$appdir/org.signallost.game.png"
ln -s org.signallost.game.png "$appdir/.DirIcon"
install -Dm644 "$appdir/org.signallost.game.png" "$appdir/usr/share/icons/hicolor/256x256/apps/org.signallost.game.png"
install -Dm644 "$appdir/org.signallost.game.desktop" "$appdir/usr/share/applications/org.signallost.game.desktop"
mkdir -p "$appdir/usr/share/doc/signal-lost"
install -m644 "$stage/linux/"*.md "$stage/linux/"*.txt "$appdir/usr/share/doc/signal-lost/"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 APPIMAGETOOL_RUNTIME_FILE="$APPIMAGETOOL_RUNTIME_FILE" \
  "$appimagetool" "$appdir" "$stage/$appimage"

magick "$root/assets/ui/app_icon.png" -define icon:auto-resize=256,128,64,48,32,16 "$stage/windows/Signal Lost.ico"
"$makensis" -WX "-DVERSION=$version" "-DOUTPUT_EXE=$stage/$setup" "-DSTAGE_DIR=$stage/windows" "$config/windows.nsi"
(
  cd "$stage"
  sha256sum "$appimage" "$setup" > "$checksums"
)
for output in "$appimage" "$setup" "$checksums"; do
  if [[ "$FORCE" -eq 1 ]]; then
    mv -f -- "$stage/$output" "$dist/$output"
  else
    mv -n -- "$stage/$output" "$dist/$output"
  fi
done
(
  cd "$dist"
  cat "$checksums" >> "$unified"
)
echo "=== Built v${version} installers ==="
ls -lh "$dist/$appimage" "$dist/$setup"
cat "$dist/$unified"
