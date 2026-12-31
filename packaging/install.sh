#!/usr/bin/env bash
set -euo pipefail

: "${HOME:?HOME must be set}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="${HOME}/.local/share/bazzite-ostree-manager"
BIN_DIR="${HOME}/.local/bin"
DESKTOP_DIR="${HOME}/.local/share/applications"
ICON_DIR="${HOME}/.local/share/icons/hicolor/scalable/apps"

echo "Installing Bazzite Update Manager to ${APP_DIR}..."
mkdir -p "${HOME}/.local/share" "${BIN_DIR}" "${DESKTOP_DIR}" "${ICON_DIR}"

STAGE_DIR="$(mktemp -d "${HOME}/.local/share/.bazzite-ostree-manager.XXXXXX")"
trap 'rm -rf "${STAGE_DIR}"' EXIT

cp -a "${SCRIPT_DIR}/bundle/." "${STAGE_DIR}/"
chmod 0755 "${STAGE_DIR}/bazzite-ostree-manager"

rm -rf "${APP_DIR}"
mv "${STAGE_DIR}" "${APP_DIR}"

ln -sfn "${APP_DIR}/bazzite-ostree-manager" "${BIN_DIR}/bazzite-ostree-manager"
install -m 0644 "${SCRIPT_DIR}/bazzite-ostree-manager.svg" "${ICON_DIR}/bazzite-ostree-manager.svg"

# Desktop Entry Exec quoting: escape backslash, double quote, dollar and
# backtick, then account for the desktop-file value escaping layer.
# Double percent signs so they are not treated as field codes.
EXEC_PATH="${APP_DIR}/bazzite-ostree-manager"
BS='\'
ESCAPED_EXEC=''
for (( i=0; i<${#EXEC_PATH}; i++ )); do
  ch="${EXEC_PATH:i:1}"
  if [[ "$ch" == "$BS" ]]; then
    ESCAPED_EXEC+="$BS$BS$BS$BS"
  elif [[ "$ch" == '"' || "$ch" == '$' || "$ch" == '`' ]]; then
    ESCAPED_EXEC+="$BS$BS$ch"
  elif [[ "$ch" == '%' ]]; then
    ESCAPED_EXEC+='%%'
  else
    ESCAPED_EXEC+="$ch"
  fi
done

DESKTOP_TMP="$(mktemp "${DESKTOP_DIR}/.bazzite-ostree-manager.desktop.XXXXXX")"
while IFS= read -r line || [[ -n "$line" ]]; do
  if [[ "$line" == "Exec=__INSTALL_DIR__/bazzite-ostree-manager" ]]; then
    printf 'Exec="%s"\n' "${ESCAPED_EXEC}"
  else
    printf '%s\n' "$line"
  fi
done < "${SCRIPT_DIR}/bazzite-ostree-manager.desktop" > "${DESKTOP_TMP}"
chmod 0644 "${DESKTOP_TMP}"
mv "${DESKTOP_TMP}" "${DESKTOP_DIR}/bazzite-ostree-manager.desktop"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "${DESKTOP_DIR}" >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t "${HOME}/.local/share/icons/hicolor" >/dev/null 2>&1 || true
fi

echo "Done! Launch 'Bazzite Update Manager' from your application menu or run:"
echo "  ${BIN_DIR}/bazzite-ostree-manager"
