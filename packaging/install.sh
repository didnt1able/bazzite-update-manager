#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="${HOME}/.local/share/bazzite-ostree-manager"
BIN_DIR="${HOME}/.local/bin"
DESKTOP_DIR="${HOME}/.local/share/applications"
ICON_DIR="${HOME}/.local/share/icons/hicolor/scalable/apps"

echo "Installing Bazzite Update Manager to ${APP_DIR}..."
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}" "${BIN_DIR}" "${DESKTOP_DIR}" "${ICON_DIR}"

cp -a "${SCRIPT_DIR}/bundle/." "${APP_DIR}/"
chmod +x "${APP_DIR}/bazzite-ostree-manager"

ln -sf "${APP_DIR}/bazzite-ostree-manager" "${BIN_DIR}/bazzite-ostree-manager"
cp "${SCRIPT_DIR}/bazzite-ostree-manager.svg" "${ICON_DIR}/bazzite-ostree-manager.svg"

sed "s|__INSTALL_DIR__|${APP_DIR}|g" "${SCRIPT_DIR}/bazzite-ostree-manager.desktop" > "${DESKTOP_DIR}/bazzite-ostree-manager.desktop"
chmod +x "${DESKTOP_DIR}/bazzite-ostree-manager.desktop"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "${DESKTOP_DIR}" >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t "${HOME}/.local/share/icons/hicolor" >/dev/null 2>&1 || true
fi

echo "Done! Launch 'Bazzite Update Manager' from your application menu or run:"
echo "  ${BIN_DIR}/bazzite-ostree-manager"
