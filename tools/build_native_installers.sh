#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
dist="$root/build/dist"
config="$root/tools/packaging"
name=Signal-Lost-v0.9.0
appimage="$name-Linux-x86_64.AppImage"
setup="$name-Windows-x86_64-Setup.exe"
checksums=SHA256SUMS-v0.9.0-native-installers.txt
appimagetool="${APPIMAGETOOL:-appimagetool}"
makensis="${MAKENSIS:-makensis}"
: "${APPIMAGETOOL_RUNTIME_FILE:?Set APPIMAGETOOL_RUNTIME_FILE to the upstream x86_64 runtime}"
[[ -s "$APPIMAGETOOL_RUNTIME_FILE" ]]

for output in "$appimage" "$setup" "$checksums"; do
  if [[ -e "$dist/$output" ]]; then
    printf 'Refusing to overwrite %s\n' "$dist/$output" >&2
    exit 1
  fi
done
(
  cd "$dist"
  grep -F '  Signal-Lost-v0.9.0-' SHA256SUMS-v0.9.0.txt | sha256sum -c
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
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$appimagetool" "$appdir" "$stage/$appimage"

magick "$root/assets/ui/app_icon.png" -define icon:auto-resize=256,128,64,48,32,16 "$stage/windows/Signal Lost.ico"
"$makensis" -WX "-DOUTPUT_EXE=$stage/$setup" "-DSTAGE_DIR=$stage/windows" "$config/windows.nsi"
(
  cd "$stage"
  sha256sum "$appimage" "$setup" > "$checksums"
)
for output in "$appimage" "$setup" "$checksums"; do
  mv -n -- "$stage/$output" "$dist/$output"
done
