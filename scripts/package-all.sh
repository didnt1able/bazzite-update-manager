#!/usr/bin/env bash
# Build the tarball, AppImage, and Flatpak from a Flutter release build.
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
APP_ID="io.github.didnt1able.BazziteUpdateManager"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
FLATPAK_WORK="$ROOT/build/flatpak"

for tool in flatpak flatpak-builder tar; do
  command -v "$tool" >/dev/null || { echo "Missing required tool: $tool" >&2; exit 1; }
done

if [[ "$SKIP_BUILD" == 0 ]]; then
  FLUTTER="${FLUTTER:-flutter}"
  "$FLUTTER" pub get
  "$FLUTTER" build linux --release
fi
test -x "$BUNDLE/bazzite-ostree-manager"

mkdir -p "$OUT"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

echo "==> Building tarball"
mkdir -p "$STAGE/bazzite-ostree-manager/bundle"
cp -a "$BUNDLE/." "$STAGE/bazzite-ostree-manager/bundle/"
install -m755 packaging/install.sh "$STAGE/bazzite-ostree-manager/install.sh"
cp packaging/bazzite-ostree-manager.desktop packaging/bazzite-ostree-manager.svg \
  "$STAGE/bazzite-ostree-manager/"
cp LICENSE "$STAGE/bazzite-ostree-manager/"
tar -czf "$OUT/bazzite-ostree-manager-linux-x64.tar.gz" -C "$STAGE" bazzite-ostree-manager

echo "==> Building AppImage"
bash packaging/appimage/build-appimage.sh "$OUT"

echo "==> Building Flatpak"
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
RUNTIME_VERSION="$(awk -F "'" '/^runtime-version:/ {print $2}' "packaging/flatpak/$APP_ID.yml")"
flatpak install --user -y --noninteractive flathub \
  "org.freedesktop.Platform//$RUNTIME_VERSION" \
  "org.freedesktop.Sdk//$RUNTIME_VERSION"

BUILDER_ARGS=(--user --force-clean --repo="$FLATPAK_WORK/repo" --state-dir="$FLATPAK_WORK/state")
if [[ "${FLATPAK_BUILDER_DISABLE_SANDBOX:-0}" == 1 ]]; then
  BUILDER_ARGS+=(--disable-sandbox)
fi
flatpak-builder "${BUILDER_ARGS[@]}" "$FLATPAK_WORK/build" "packaging/flatpak/$APP_ID.yml"
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
  "$FLATPAK_WORK/repo" "$OUT/bazzite-update-manager-$VERSION-x86_64.flatpak" \
  "$APP_ID" master

(
  cd "$OUT"
  sha256sum bazzite-ostree-manager-linux-x64.tar.gz \
    "Bazzite_Update_Manager-$VERSION-x86_64.AppImage" \
    "bazzite-update-manager-$VERSION-x86_64.flatpak" > SHA256SUMS
  cat SHA256SUMS
)
echo "Packages written to $OUT"
