#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$(realpath -m "${1:-$ROOT/build/packages}")"
VERSION="$(awk '/^version:/ {split($2, v, "+"); print v[1]}' "$ROOT/pubspec.yaml")"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
APPDIR="$ROOT/build/AppImage/BazziteUpdateManager.AppDir"
UPDATE_INFO="gh-releases-zsync|didnt1able|bazzite-update-manager|latest|Bazzite_Update_Manager-*-x86_64.AppImage.zsync"

APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage"
APPIMAGETOOL_SHA256="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"

RUNTIME_URL="https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64"
RUNTIME_SHA256="2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d"

verify_or_download() {
  local dest="$1"
  local url="$2"
  local expected_sha="$3"
  local executable="${4:-0}"

  mkdir -p "$(dirname "$dest")"
  if [[ -f "$dest" ]]; then
    if printf '%s  %s\n' "$expected_sha" "$dest" | sha256sum -c - >/dev/null 2>&1; then
      [[ "$executable" == "1" ]] && chmod 0755 "$dest"
      return 0
    fi
    echo "Cached file checksum mismatch for $dest; re-downloading..." >&2
    rm -f "$dest"
  fi

  local tmp="$dest.part.$$"
  curl -fL --proto '=https' --tlsv1.2 --retry 3 -o "$tmp" "$url"
  if ! printf '%s  %s\n' "$expected_sha" "$tmp" | sha256sum -c - >/dev/null 2>&1; then
    echo "ERROR: SHA-256 verification failed for $url" >&2
    rm -f "$tmp"
    exit 1
  fi
  if [[ "$executable" == "1" ]]; then
    chmod 0755 "$tmp"
  else
    chmod 0644 "$tmp"
  fi
  mv "$tmp" "$dest"
}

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
chmod 0755 "$APPDIR/usr/lib/bazzite-update-manager/bazzite-ostree-manager"
ln -s ../lib/bazzite-update-manager/bazzite-ostree-manager "$APPDIR/usr/bin/bazzite-ostree-manager"
install -m 0755 "$ROOT/packaging/appimage/AppRun" "$APPDIR/AppRun"
sed "s/^X-AppImage-Version=.*/X-AppImage-Version=$VERSION/" \
  "$ROOT/packaging/appimage/bazzite-ostree-manager.desktop" > "$APPDIR/bazzite-ostree-manager.desktop"
chmod 0644 "$APPDIR/bazzite-ostree-manager.desktop"
cp "$APPDIR/bazzite-ostree-manager.desktop" "$APPDIR/usr/share/applications/"
cp "$ROOT/packaging/bazzite-ostree-manager.png" "$APPDIR/bazzite-ostree-manager.png"
cp "$ROOT/packaging/bazzite-ostree-manager.png" "$APPDIR/usr/share/icons/hicolor/256x256/apps/"
cp "$ROOT/packaging/bazzite-ostree-manager.svg" "$APPDIR/usr/share/icons/hicolor/scalable/apps/"
ln -s bazzite-ostree-manager.png "$APPDIR/.DirIcon"
cp "$ROOT/packaging/io.github.didnt1able.BazziteUpdateManager.metainfo.xml" "$APPDIR/usr/share/metainfo/"
cp "$ROOT/LICENSE" "$APPDIR/usr/share/licenses/bazzite-ostree-manager/"
cp "$ROOT"/assets/fonts/*-OFL.txt "$APPDIR/usr/share/licenses/bazzite-ostree-manager/"

CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/bazzite-update-manager"
TOOL="$CACHE/appimagetool-1.9.1-x86_64.AppImage"
RUNTIME="$CACHE/runtime-20251108-x86_64"

verify_or_download "$TOOL" "$APPIMAGETOOL_URL" "$APPIMAGETOOL_SHA256" 1
verify_or_download "$RUNTIME" "$RUNTIME_URL" "$RUNTIME_SHA256" 0

export APPIMAGE_EXTRACT_AND_RUN=1
export ARCH=x86_64
export VERSION

APPIMAGE_PATH="$OUT/Bazzite_Update_Manager-$VERSION-x86_64.AppImage"
ZSYNC_PATH="$APPIMAGE_PATH.zsync"
rm -f "$APPIMAGE_PATH" "$ZSYNC_PATH"

TOOL_ARGS=(
  --no-appstream
  --runtime-file "$RUNTIME"
  -u "$UPDATE_INFO"
  --comp zstd
  --mksquashfs-opt -Xcompression-level
  --mksquashfs-opt 22
  --mksquashfs-opt -b
  --mksquashfs-opt 1M
)

(
  cd "$OUT"
  "$TOOL" "${TOOL_ARGS[@]}" "$APPDIR" "$APPIMAGE_PATH"
)
chmod 0755 "$APPIMAGE_PATH"

if [[ ! -f "$ZSYNC_PATH" ]] && command -v zsyncmake >/dev/null 2>&1; then
  (
    cd "$OUT"
    zsyncmake -u "Bazzite_Update_Manager-$VERSION-x86_64.AppImage" \
      "Bazzite_Update_Manager-$VERSION-x86_64.AppImage"
  )
fi
