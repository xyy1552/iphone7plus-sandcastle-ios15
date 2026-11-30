#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# iPhone 7 Plus (iPhone9,4 / D111AP) - Android 10 (Sandcastle) Tethered Booter
# Tested ONLY on iPhone 7 Plus (iPhone9,4) running iOS 15.8.8.
# Support / Telegram: https://t.me/xyy155
# ==============================================================================

DOWNLOAD_ENABLED=0
RELEASE_BASE_URL=""

URL_ANDROID_IMAGE_XZ=""
URL_DTBPACK=""
URL_PALERA1N=""
URL_PONGO_261=""
URL_PONGO_BOOTR=""
URL_PONGO_LINUX=""

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASSETS_DIR="${SCRIPT_DIR}/assets"
LOCAL_RELEASE_DIR="${SCRIPT_DIR}/release"
UD_CONF="${ASSETS_DIR}/userdata.conf"
CURRENT_STEP="Initialization"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
info() { echo -e "${CYAN}[INFO]${NC} $*"; }
ok()   { echo -e "${GREEN}[OK]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }

fail_help() {
    echo -e "\n${RED}${BOLD}[ERROR] Step '${CURRENT_STEP}' failed:${NC} $1"
    echo -e "${YELLOW}${BOLD}How to fix:${NC}\n$2"
    echo -e "\n${CYAN}Need help? Telegram: https://t.me/xyy155${NC}"
    exit 1
}

[[ "${EUID}" -eq 0 ]] || fail_help "Must run as root." "  Run: sudo ./boot_android.sh"
for c in lsusb xz; do
    command -v "$c" >/dev/null 2>&1 || fail_help "Missing tool: $c" "  Run sudo ./install_android.sh first."
done
mkdir -p "${ASSETS_DIR}"

ensure_file() {
    local name="$1" override="$2" is_xz="${3:-0}"
    local dest="${ASSETS_DIR}/${name}" src="${name}"
    [[ "${is_xz}" == "1" ]] && src="${name}.xz"
    [[ -s "${dest}" ]] && return 0
    if [[ -s "${LOCAL_RELEASE_DIR}/${src}" ]]; then
        [[ "${is_xz}" == "1" ]] && xz -dc "${LOCAL_RELEASE_DIR}/${src}" > "${dest}" || cp -f "${LOCAL_RELEASE_DIR}/${src}" "${dest}"
        return 0
    fi
    if [[ "${DOWNLOAD_ENABLED}" == "1" ]]; then
        local url="${override}"
        [[ -n "${url}" ]] || [[ -z "${RELEASE_BASE_URL}" ]] || url="${RELEASE_BASE_URL%/}/${src}"
        if [[ -n "${url}" ]]; then
            info "Downloading ${src} from your repo..."
            if [[ "${is_xz}" == "1" ]]; then
                curl -fL --retry 3 "${url}" -o "${dest}.xz" && xz -dc "${dest}.xz" > "${dest}" && rm -f "${dest}.xz"
            else
                curl -fL --retry 3 "${url}" -o "${dest}"
            fi
            return 0
        fi
    fi
    fail_help "Missing boot file: ${dest}" "  Run sudo ./install_android.sh first (or enable DOWNLOAD_ENABLED=1 & RELEASE_BASE_URL)."
}

CURRENT_STEP="Checking boot assets"
ensure_file "Android.Image"   "${URL_ANDROID_IMAGE_XZ}" 1
ensure_file "dtbpack.built"   "${URL_DTBPACK}"          0
ensure_file "palera1n"        "${URL_PALERA1N}"         0
ensure_file "Pongo-2.6.1.bin" "${URL_PONGO_261}"        0
ensure_file "pongo-bootr"     "${URL_PONGO_BOOTR}"      0
ensure_file "pongo-linux"     "${URL_PONGO_LINUX}"      0
chmod 0755 "${ASSETS_DIR}/palera1n" "${ASSETS_DIR}/pongo-bootr" "${ASSETS_DIR}/pongo-linux"

UD_NONCE=""; UD_HDR=""; UD_GB=""
[[ -f "${UD_CONF}" ]] && source "${UD_CONF}"
CMDLINE="earlycon=hx_uart,0x20a0c0000 console=tty0 console=ttyHX0 selinux=1 enforcing=0 androidboot.selinux=permissive printk.devkmsg=on androidboot.hardware=ranchu"
[[ -n "${UD_NONCE}" ]] && CMDLINE="${CMDLINE} androidboot.sc_userdata=${UD_NONCE}${UD_HDR:+:${UD_HDR}}"

CURRENT_STEP="Booting palera1n -> PongoOS"
info "[1/5] Stopping fwupd & booting PongoOS..."
command -v systemctl >/dev/null 2>&1 && { systemctl stop fwupd >/dev/null 2>&1 || true; systemctl start usbmuxd >/dev/null 2>&1 || true; }
"${ASSETS_DIR}/palera1n" -p -S -v || fail_help "palera1n failed to enter PongoOS." \
    "  Use a USB-A to Lightning cable and follow the DFU timing. Hold Side + Vol Down 10s to exit Recovery."

CURRENT_STEP="Waiting for PongoOS USB"
info "[2/5] Waiting for PongoOS USB (05ac:4141)..."
ok_p=0; for _ in $(seq 1 30); do lsusb -d 05ac:4141 >/dev/null 2>&1 && { ok_p=1; break; }; sleep 1; done
[[ "${ok_p}" == "1" ]] || fail_help "PongoOS USB not found." "  Hold Side + Vol Down 10s to reboot to iOS and retry."

CURRENT_STEP="Chainloading Pongo-2.6.1"
info "[3/5] Chainloading Pongo-2.6.1.bin..."
"${ASSETS_DIR}/pongo-bootr" "${ASSETS_DIR}/Pongo-2.6.1.bin" || true
sleep 3
ok_p=0; for _ in $(seq 1 25); do lsusb -d 05ac:4141 >/dev/null 2>&1 && { ok_p=1; break; }; sleep 1; done
[[ "${ok_p}" == "1" ]] || fail_help "PongoOS 2.6.1 did not reconnect." "  Hold Side + Vol Down 10s and retry."

CURRENT_STEP="Uploading Android kernel"
info "[4/5] Booting Android.Image + D111AP dtbpack..."
[[ -n "${UD_NONCE}" && -z "${UD_HDR}" ]] && warn "First persistent boot: scanning storage once (~2-4 min). Do NOT unplug while 'scan X%' is on screen!"
"${ASSETS_DIR}/pongo-linux" "${ASSETS_DIR}/Android.Image" "${ASSETS_DIR}/dtbpack.built" "${CMDLINE}" \
    || fail_help "pongo-linux failed." "  Hold Side + Vol Down 10s, try another USB-A port, and retry."

CURRENT_STEP="Waiting for ADB status"
info "[5/5] Waiting for Android boot verification..."
if command -v adb >/dev/null 2>&1; then
    adb start-server >/dev/null 2>&1 || true
    conn=0; lim=90; [[ -n "${UD_NONCE}" && -z "${UD_HDR}" ]] && lim=300
    for _ in $(seq 1 "${lim}"); do
        adb devices | awk 'NR>1 && $2=="device"{ok=1} END{exit !ok}' && { conn=1; break; }
        sleep 2
    done
    if [[ "${conn}" == "1" ]]; then
        for _ in $(seq 1 60); do [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break; sleep 1; done
        if [[ -n "${UD_NONCE}" ]]; then
            hdr="$(adb shell getprop sc.userdata.hdr 2>/dev/null | tr -d '\r')"
            mnt="$(adb shell getprop sc.userdata.mounted 2>/dev/null | tr -d '\r')"
            if [[ -n "${hdr}" && "${hdr}" != "${UD_HDR}" ]]; then
                printf 'UD_NONCE=%s\nUD_HDR=%s\nUD_GB=%s\n' "${UD_NONCE}" "${hdr}" "${UD_GB}" > "${UD_CONF}"
                ok "Cached header block (${hdr}) — future boots skip scanning."
            fi
            [[ "${mnt}" == "1" ]] && ok "Persistent storage active." || warn "Persistent storage fell back to tmpfs (check: adb shell 'dmesg | grep sc-userdata')."
        fi
        adb shell 'echo "Touch   : $(ps -A | grep hx-touchd | head -n1)"; echo "Wi-Fi   : $(ip -o link show wlan0 2>/dev/null || echo missing)"; echo "Storage : $(df -h /data | tail -n1)"'
        ok "Android 10 is ready!"
    else
        warn "ADB check timed out (Android may still be booting normally on screen)."
    fi
fi
