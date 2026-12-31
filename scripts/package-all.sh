#!/usr/bin/env bash
# Build the tarball and AppImage (with .zsync) from a Flutter release build.
# Usage: scripts/package-all.sh [--skip-build] [output-directory]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SKIP_BUILD=0
if [[ "${1:-}" == "--skip-build" ]]; then
  SKIP_BUILD=1
  shift
fi
if [[ $# -gt 1 ]]; then
  echo "Usage: $0 [--skip-build] [output-directory]" >&2
  exit 2
fi

OUT="$(realpath -m "${1:-$ROOT/build/packages}")"
VERSION="$(awk '/^version:/ {split($2, v, "+"); print v[1]}' pubspec.yaml)"
BUNDLE="$ROOT/build/linux/x64/release/bundle"

command -v tar >/dev/null || { echo "Missing required tool: tar" >&2; exit 1; }
command -v gzip >/dev/null || { echo "Missing required tool: gzip" >&2; exit 1; }

if [[ "$SKIP_BUILD" == 0 ]]; then
  FLUTTER="${FLUTTER:-flutter}"
  "$FLUTTER" pub get
  "$FLUTTER" build linux --release --split-debug-info="$ROOT/build/debug-symbols"
fi
test -x "$BUNDLE/bazzite-ostree-manager"

if command -v strip >/dev/null 2>&1; then
  strip --strip-unneeded "$BUNDLE/bazzite-ostree-manager" 2>/dev/null || true
fi

mkdir -p "$OUT"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

echo "==> Building reproducible tarball (gzip -9n)"
mkdir -p "$STAGE/bazzite-ostree-manager/bundle"
cp -a "$BUNDLE/." "$STAGE/bazzite-ostree-manager/bundle/"
cp packaging/install.sh "$STAGE/bazzite-ostree-manager/install.sh"
chmod +x "$STAGE/bazzite-ostree-manager/install.sh"
install -m 0644 packaging/bazzite-ostree-manager.desktop packaging/bazzite-ostree-manager.svg \
  "$STAGE/bazzite-ostree-manager/"
install -m 0644 LICENSE "$STAGE/bazzite-ostree-manager/"

SOURCE_EPOCH="${SOURCE_DATE_EPOCH:-$(git log -1 --format=%ct 2>/dev/null || echo 0)}"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@${SOURCE_EPOCH}" \
  -cf - -C "$STAGE" bazzite-ostree-manager | gzip -9n > "$OUT/bazzite-ostree-manager-linux-x64.tar.gz"

echo "==> Building AppImage"
bash packaging/appimage/build-appimage.sh "$OUT"

(
  cd "$OUT"
  SUM_FILES=(
    "bazzite-ostree-manager-linux-x64.tar.gz"
    "Bazzite_Update_Manager-$VERSION-x86_64.AppImage"
  )
  if [[ -f "Bazzite_Update_Manager-$VERSION-x86_64.AppImage.zsync" ]]; then
    SUM_FILES+=("Bazzite_Update_Manager-$VERSION-x86_64.AppImage.zsync")
  fi
  sha256sum "${SUM_FILES[@]}" > SHA256SUMS
  cat SHA256SUMS
)
echo "Packages written to $OUT"
