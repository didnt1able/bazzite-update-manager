#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$(realpath -m "${1:-$ROOT/build/packages}")"
VERSION="$(awk '/^version:/ {split($2, v, "+"); print v[1]}' "$ROOT/pubspec.yaml")"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
APPDIR="$ROOT/build/AppImage/BazziteUpdateManager.AppDir"
UPDATE_INFO="gh-releases-zsync|didnt1able|bazzite-update-manager|latest|Bazzite_Update_Manager-*-x86_64.AppImage.zsync"

test -x "$BUNDLE/bazzite-ostree-manager" || {
  echo "Build the app first: flutter build linux --release" >&2
  exit 1
}
mkdir -p "$OUT"
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/lib/bazzite-update-manager" \
  "$APPDIR/usr/bin" \
  "$APPDIR/usr/share/applications" \
  "$APPDIR/usr/share/icons/hicolor/256x256/apps" \
  "$APPDIR/usr/share/icons/hicolor/scalable/apps" \
  "$APPDIR/usr/share/metainfo" \
  "$APPDIR/usr/share/licenses/bazzite-ostree-manager"

cp -a "$BUNDLE/." "$APPDIR/usr/lib/bazzite-update-manager/"
chmod +x "$APPDIR/usr/lib/bazzite-update-manager/bazzite-ostree-manager"
ln -s ../lib/bazzite-update-manager/bazzite-ostree-manager "$APPDIR/usr/bin/bazzite-ostree-manager"
install -m755 "$ROOT/packaging/appimage/AppRun" "$APPDIR/AppRun"
sed "s/^X-AppImage-Version=.*/X-AppImage-Version=$VERSION/" \
  "$ROOT/packaging/appimage/bazzite-ostree-manager.desktop" > "$APPDIR/bazzite-ostree-manager.desktop"
cp "$APPDIR/bazzite-ostree-manager.desktop" "$APPDIR/usr/share/applications/"
cp "$ROOT/packaging/bazzite-ostree-manager.png" "$APPDIR/bazzite-ostree-manager.png"
cp "$ROOT/packaging/bazzite-ostree-manager.png" "$APPDIR/usr/share/icons/hicolor/256x256/apps/"
cp "$ROOT/packaging/bazzite-ostree-manager.svg" "$APPDIR/usr/share/icons/hicolor/scalable/apps/"
ln -s bazzite-ostree-manager.png "$APPDIR/.DirIcon"
cp "$ROOT/packaging/io.github.didnt1able.BazziteUpdateManager.metainfo.xml" "$APPDIR/usr/share/metainfo/"
cp "$ROOT/LICENSE" "$APPDIR/usr/share/licenses/bazzite-ostree-manager/"
cp "$ROOT"/assets/fonts/*-OFL.txt "$APPDIR/usr/share/licenses/bazzite-ostree-manager/"

TOOL="${APPIMAGETOOL:-}"
if [[ -z "$TOOL" ]]; then
  if command -v appimagetool >/dev/null 2>&1; then
    TOOL="$(command -v appimagetool)"
  else
    CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/bazzite-update-manager"
    TOOL="$CACHE/appimagetool-x86_64.AppImage"
    if [[ ! -x "$TOOL" ]]; then
      mkdir -p "$CACHE"
      curl -fL --retry 3 -o "$TOOL.part" \
        https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage
      chmod +x "$TOOL.part"
      mv "$TOOL.part" "$TOOL"
    fi
  fi
fi

export APPIMAGE_EXTRACT_AND_RUN=1
export ARCH=x86_64
export VERSION

APPIMAGE_PATH="$OUT/Bazzite_Update_Manager-$VERSION-x86_64.AppImage"
ZSYNC_PATH="$APPIMAGE_PATH.zsync"
rm -f "$APPIMAGE_PATH" "$ZSYNC_PATH"

TOOL_ARGS=(--no-appstream -u "$UPDATE_INFO")
if "$TOOL" --help 2>&1 | grep -q -- '--comp'; then
  TOOL_ARGS+=(--comp zstd)
fi

(
  cd "$OUT"
  "$TOOL" "${TOOL_ARGS[@]}" "$APPDIR" "$APPIMAGE_PATH"
)
chmod +x "$APPIMAGE_PATH"

if [[ ! -f "$ZSYNC_PATH" ]] && command -v zsyncmake >/dev/null 2>&1; then
  (
    cd "$OUT"
    zsyncmake -u "Bazzite_Update_Manager-$VERSION-x86_64.AppImage" \
      "Bazzite_Update_Manager-$VERSION-x86_64.AppImage"
  )
fi
