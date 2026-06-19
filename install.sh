#!/usr/bin/env bash
# install.sh — instala o tema custom-theme no Plymouth do sistema
# Uso: sudo ./install.sh [--ring | --bar]
set -euo pipefail

THEME_NAME="custom-theme"
THEME_SRC="$(cd "$(dirname "$0")/theme" && pwd)"
THEME_DST="/usr/share/plymouth/themes/${THEME_NAME}"
ASSETS_SRC="$(cd "$(dirname "$0")/assets" && pwd)"

# ─── Root check ───────────────────────────────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
    echo "Execute como root:  sudo ./install.sh [--ring | --bar]"
    exit 1
fi

# ─── Seleciona estilo do loader ───────────────────────────────────────────────
LOADER_STYLE=""

case "${1:-}" in
    --ring) LOADER_STYLE="ring" ;;
    --bar)  LOADER_STYLE="bar"  ;;
    "")
        echo ""
        echo "Escolha o estilo do loader:"
        echo "  1) Anel giratório"
        echo "  2) Barra de progresso"
        echo ""
        read -rp "Opção [1/2]: " choice
        case "$choice" in
            1) LOADER_STYLE="ring" ;;
            2) LOADER_STYLE="bar"  ;;
            *) echo "Opção inválida. Use 1 ou 2."; exit 1 ;;
        esac
        ;;
    *)
        echo "Uso: sudo ./install.sh [--ring | --bar]"
        exit 1
        ;;
esac

echo "Estilo selecionado: ${LOADER_STYLE}"

# ─── Asset validation ─────────────────────────────────────────────────────────
echo ""
echo "[1/5] Verificando assets..."

if [[ ! -f "${ASSETS_SRC}/wallpaper.png" ]]; then
    echo "ERRO: ${ASSETS_SRC}/wallpaper.png não encontrado."
    exit 1
fi

if [[ "$LOADER_STYLE" == "ring" ]] && ! ls "${ASSETS_SRC}"/ring-*.png &>/dev/null; then
    echo "ERRO: frames do anel não encontrados em assets/ring-*.png"
    echo "      Rode: python3 gen_ring.py"
    exit 1
fi

# ─── Create theme directory ───────────────────────────────────────────────────
echo "[2/5] Criando ${THEME_DST}..."
mkdir -p "${THEME_DST}"

# ─── Copy files ───────────────────────────────────────────────────────────────
echo "[3/5] Copiando arquivos do tema..."
cp "${THEME_SRC}/${THEME_NAME}.plymouth" "${THEME_DST}/"
cp "${ASSETS_SRC}/wallpaper.png"         "${THEME_DST}/"

# Substitui LOADER_STYLE no script antes de copiar
sed "s/^LOADER_STYLE = .*/LOADER_STYLE = \"${LOADER_STYLE}\";/" \
    "${THEME_SRC}/${THEME_NAME}.script" > "${THEME_DST}/${THEME_NAME}.script"

# Copia PNGs do anel apenas se necessário
if [[ "$LOADER_STYLE" == "ring" ]]; then
    cp "${ASSETS_SRC}"/ring-*.png "${THEME_DST}/"
fi

# Optional assets (silent if absent)
for opt in logo.png; do
    [[ -f "${ASSETS_SRC}/${opt}" ]] && cp "${ASSETS_SRC}/${opt}" "${THEME_DST}/" && echo "  + ${opt}"
done

# ─── Set as default theme ─────────────────────────────────────────────────────
echo "[4/5] Definindo ${THEME_NAME} como tema padrão..."
plymouth-set-default-theme -R "${THEME_NAME}" 2>/dev/null || \
    update-alternatives --set default.plymouth "${THEME_DST}/${THEME_NAME}.plymouth" 2>/dev/null || \
    true

# ─── Rebuild initrd ───────────────────────────────────────────────────────────
echo "[5/5] Reconstruindo initrd..."
if command -v dracut &>/dev/null; then
    dracut --force
elif command -v update-initramfs &>/dev/null; then
    update-initramfs -u
elif command -v mkinitcpio &>/dev/null; then
    mkinitcpio -P
else
    echo "AVISO: nenhuma ferramenta de initrd detectada. Reconstrua manualmente."
fi

echo ""
echo "✓ Tema '${THEME_NAME}' instalado com estilo '${LOADER_STYLE}'!"
echo "  Reinicie para visualizar."
