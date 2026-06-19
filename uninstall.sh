#!/usr/bin/env bash
# uninstall.sh — remove o tema e restaura o padrão do sistema
set -euo pipefail

THEME_NAME="custom-theme"
THEME_DST="/usr/share/plymouth/themes/${THEME_NAME}"

[[ $EUID -ne 0 ]] && { echo "Execute como root:  sudo ./uninstall.sh"; exit 1; }

echo "Removendo ${THEME_DST}..."
rm -rf "${THEME_DST}"

echo "Restaurando tema padrão..."
plymouth-set-default-theme -R bgrt 2>/dev/null || \
    plymouth-set-default-theme -R spinner 2>/dev/null || \
    true

echo "Reconstruindo initrd..."
if command -v dracut &>/dev/null; then
    dracut --force
elif command -v update-initramfs &>/dev/null; then
    update-initramfs -u
elif command -v mkinitcpio &>/dev/null; then
    mkinitcpio -P
fi

echo "✓ Tema removido."
