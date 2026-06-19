#!/usr/bin/env bash
# preview.sh — preview do tema Plymouth
# Uso: sudo ./preview.sh [--password]
#
# Funciona de dentro do VS Code (Flatpak) e de terminais normais do sistema.
# Quando rodando no Flatpak, usa flatpak-spawn --host para operações no sistema.
set -euo pipefail

THEME_NAME="custom-theme"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
THEME_SRC="${SCRIPT_DIR}/theme"
ASSETS_SRC="${SCRIPT_DIR}/assets"
THEME_DST="/usr/share/plymouth/themes/${THEME_NAME}"
STAGING="${HOME}/.cache/plymouth-preview"   # acessível tanto no Flatpak quanto no host
WITH_PASSWORD=0
[[ "${1:-}" == "--password" ]] && WITH_PASSWORD=1

# ─── Detecta ambiente ─────────────────────────────────────────────────────────
IN_FLATPAK=0
[[ -f "/.flatpak-info" ]] && IN_FLATPAK=1

# Wrapper: roda no host se estiver no Flatpak, senão roda direto
host() { [[ $IN_FLATPAK -eq 1 ]] && flatpak-spawn --host "$@" || "$@"; }
# Wrapper para comandos que precisam de root no host
host_sudo() { [[ $IN_FLATPAK -eq 1 ]] && flatpak-spawn --host sudo "$@" || sudo "$@"; }

if [[ $IN_FLATPAK -eq 1 ]]; then
    echo "Ambiente: VS Code Flatpak (usando flatpak-spawn --host)"
else
    [[ $EUID -ne 0 ]] && { echo "Execute como root: sudo ./preview.sh [--password]"; exit 1; }
fi

# ─── Detecta VT da sessão Wayland via loginctl ────────────────────────────────
REAL_USER="${SUDO_USER:-$(host whoami 2>/dev/null || echo "${USER:-jr}")}"
SESSION_ID=$(host loginctl show-user "$REAL_USER" --value -p Display 2>/dev/null || echo "")
SESSION_TYPE="x11"
RETURN_VT=1
PREVIEW_VT=3

if [[ -n "$SESSION_ID" ]]; then
    SESSION_TYPE=$(host loginctl show-session "$SESSION_ID" --value -p Type  2>/dev/null || echo "x11")
    WAYLAND_VT=$( host loginctl show-session "$SESSION_ID" --value -p VTNr  2>/dev/null || echo "1")
    RETURN_VT="$WAYLAND_VT"
    PREVIEW_VT=$(( WAYLAND_VT + 1 ))
fi

echo "Sessão : ${SESSION_TYPE} (VTNr ${RETURN_VT})"
echo "Preview: TTY${PREVIEW_VT}"
echo "Staging: ${STAGING}"

# ─── Cleanup ─────────────────────────────────────────────────────────────────
cleanup() {
    echo ""
    host plymouth quit 2>/dev/null || true
    sleep 0.5
    host_sudo kill "$(host cat /tmp/plymouthd-preview.pid 2>/dev/null)" 2>/dev/null || true
    sleep 0.6
    host_sudo chvt "$RETURN_VT" 2>/dev/null || true

    PREV=$(host cat /tmp/plymouth-prev-theme 2>/dev/null || echo "spinner")
    host_sudo plymouth-set-default-theme "$PREV" 2>/dev/null || true
    host_sudo rm -rf "$THEME_DST" /tmp/plymouthd-preview.pid /tmp/plymouth-prev-theme 2>/dev/null || true
    rm -rf "$STAGING"

    echo ""
    if [[ "$SESSION_TYPE" == "wayland" ]]; then
        echo "Nota: o GNOME pode pedir senha ao retornar do TTY — isso é normal."
    fi

    if host test -f /tmp/plymouth-preview.log 2>/dev/null; then
        echo "─── Log do Plymouth ─────────────────────────────────"
        host tail -40 /tmp/plymouth-preview.log 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM

# ─── 1. Prepara staging e instala o tema no host ─────────────────────────────
echo "[1/4] Instalando tema no host..."

# Copia para staging (home dir — visível no host e no Flatpak)
rm -rf "$STAGING"
mkdir -p "$STAGING"
cp "${THEME_SRC}/${THEME_NAME}.plymouth" "$STAGING/"
cp "${THEME_SRC}/${THEME_NAME}.script"   "$STAGING/"
cp "${ASSETS_SRC}/wallpaper.png"         "$STAGING/"
cp "${ASSETS_SRC}"/ring-*.png            "$STAGING/"
[[ -f "${ASSETS_SRC}/logo.png" ]] && cp "${ASSETS_SRC}/logo.png" "$STAGING/"

# Instala do staging para o diretório real do host
host_sudo bash -c "
    mkdir -p '${THEME_DST}'
    cp '${STAGING}/'* '${THEME_DST}/'
    plymouth-set-default-theme 2>/dev/null > /tmp/plymouth-prev-theme || echo spinner > /tmp/plymouth-prev-theme
    plymouth-set-default-theme '${THEME_NAME}' 2>&1
    echo 'Tema instalado:' && ls '${THEME_DST}/'
"

# ─── 2. Muda VT para liberar DRM ─────────────────────────────────────────────
echo "[2/4] Alternando para TTY${PREVIEW_VT}..."
host_sudo chvt "$PREVIEW_VT"
sleep 0.8

# ─── 3. Inicia daemon ─────────────────────────────────────────────────────────
echo "[3/4] Iniciando plymouthd..."
host_sudo bash -c "
    setsid plymouthd \
        --no-daemon \
        --graphical-boot \
        --ignore-serial-consoles \
        --mode=boot \
        --debug \
        --debug-file=/tmp/plymouth-preview.log \
        --tty=/dev/tty${PREVIEW_VT} \
        >/tmp/plymouth-preview.log 2>&1 &
    echo \$! > /tmp/plymouthd-preview.pid
"

# Aguarda socket
for i in $(seq 1 20); do
    sleep 0.35
    host plymouth --ping 2>/dev/null && break
    if [[ $i -eq 20 ]]; then
        echo "ERRO: daemon não respondeu."
        host cat /tmp/plymouth-preview.log 2>/dev/null | tail -20
        exit 1
    fi
done

# ─── 4. Splash e simulação ────────────────────────────────────────────────────
echo "[4/4] Simulando..."
host plymouth show-splash

for i in $(seq 1 20); do
    host plymouth update --status="Iniciando serviços... (${i}/20)"
    sleep 0.25
done

if [[ $WITH_PASSWORD -eq 1 ]]; then
    host_sudo plymouth ask-for-password \
        --prompt="Senha de descriptografia (LUKS):" \
        --number-of-tries=3 \
        --command="cat > /dev/null" &
    sleep 6
fi

for i in $(seq 21 40); do
    host plymouth update --status="Carregando módulos... (${i}/40)"
    sleep 0.18
done

echo "Pronto. Ctrl+C para encerrar."
wait
