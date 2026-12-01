#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# iPhone 7 Plus (iPhone9,4 / D111AP) - Android 10 (Sandcastle) Tethered Booter
# Repository : https://github.com/xyy1552/iphone7plus-sandcastle-ios15
# Tested ONLY on iPhone 7 Plus (iPhone9,4) running iOS 15.8.8.
# Contact    : @Xyy155 (https://t.me/Xyy155)
# ==============================================================================

BIN_DIR="/bin"
DATA_DIR="/opt/iphone7plus-sandcastle-ios15"
UD_CONF="${DATA_DIR}/userdata.conf"
CURRENT_STEP="Initialization"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
info() { echo -e "${CYAN}[INFO]${NC} $*"; }
ok()   { echo -e "${GREEN}[OK]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }

fail_help() {
    echo -e "\n${RED}${BOLD}[ERROR] Step '${CURRENT_STEP}' failed:${NC} $1"
    echo -e "${YELLOW}${BOLD}How to fix:${NC}\n$2"
    echo -e "\n${CYAN}Need help? Contact @Xyy155 on Telegram: https://t.me/Xyy155${NC}"
    exit 1
}

[[ "${EUID}" -eq 0 ]] || fail_help "boot_android must be run as root." "  Run: sudo boot_android  (or sudo ./boot_android.sh)"

CURRENT_STEP="Checking executables in /bin"
MISSING_BINS=()
for exe in palera1n pongo-bootr pongo-linux; do
    [[ -x "${BIN_DIR}/${exe}" ]] || MISSING_BINS+=("${BIN_DIR}/${exe}")
done
if [[ "${#MISSING_BINS[@]}" -gt 0 ]]; then
    fail_help "Required executables were not found in /bin: ${MISSING_BINS[*]}" \
        "  You need to run the installer first:\n    sudo ./install_android.sh"
fi

CURRENT_STEP="Checking boot files in ${DATA_DIR}"
MISSING_DATA=()
for df in Android.Image dtbpack.built Pongo-2.6.1.bin; do
    [[ -s "${DATA_DIR}/${df}" ]] || MISSING_DATA+=("${DATA_DIR}/${df}")
done
if [[ "${#MISSING_DATA[@]}" -gt 0 ]]; then
    fail_help "Required boot files are missing: ${MISSING_DATA[*]}" \
        "  You need to run the installer first:\n    sudo ./install_android.sh"
fi

command -v lsusb >/dev/null 2>&1 || fail_help "Missing 'lsusb'." "  You need to run the installer first: sudo ./install_android.sh"

UD_NONCE=""; UD_HDR=""; UD_GB=""
[[ -f "${UD_CONF}" ]] && source "${UD_CONF}"

CMDLINE="earlycon=hx_uart,0x20a0c0000 console=tty0 console=ttyHX0 selinux=1 enforcing=0 androidboot.selinux=permissive printk.devkmsg=on androidboot.hardware=ranchu"
[[ -n "${UD_NONCE}" ]] && CMDLINE="${CMDLINE} androidboot.sc_userdata=${UD_NONCE}${UD_HDR:+:${UD_HDR}}"

CURRENT_STEP="Booting palera1n -> PongoOS"
info "[1/5] Stopping fwupd & booting PongoOS..."
command -v systemctl >/dev/null 2>&1 && { systemctl stop fwupd >/dev/null 2>&1 || true; systemctl start usbmuxd >/dev/null 2>&1 || true; }
"${BIN_DIR}/palera1n" -p -S -v || fail_help "palera1n failed to enter PongoOS." \
    "  Use a direct USB-A to Lightning cable and follow the DFU timing.\n  If stuck in Recovery Mode, hold Side + Volume Down for 10s to return to iOS, then retry."

CURRENT_STEP="Waiting for PongoOS USB"
info "[2/5] Waiting for PongoOS USB (05ac:4141)..."
ok_p=0; for _ in $(seq 1 30); do lsusb -d 05ac:4141 >/dev/null 2>&1 && { ok_p=1; break; }; sleep 1; done
[[ "${ok_p}" == "1" ]] || fail_help "PongoOS USB device (05ac:4141) not found." \
    "  Hold Side + Volume Down for 10s to reboot to iOS, then retry."

CURRENT_STEP="Chainloading PongoOS 2.6.1"
info "[3/5] Chainloading Pongo-2.6.1.bin..."
"${BIN_DIR}/pongo-bootr" "${DATA_DIR}/Pongo-2.6.1.bin" || true
sleep 3
ok_p=0; for _ in $(seq 1 25); do lsusb -d 05ac:4141 >/dev/null 2>&1 && { ok_p=1; break; }; sleep 1; done
[[ "${ok_p}" == "1" ]] || fail_help "PongoOS 2.6.1 did not reconnect over USB." \
    "  Hold Side + Volume Down for 10s to reboot to iOS, then retry."

CURRENT_STEP="Booting Android Linux kernel"
info "[4/5] Booting Android.Image + D111AP dtbpack..."
[[ -n "${UD_NONCE}" && -z "${UD_HDR}" ]] && warn "First persistent boot: scanning storage once (~2-4 min). Do NOT unplug while 'scan X%' is on screen!"
"${BIN_DIR}/pongo-linux" "${DATA_DIR}/Android.Image" "${DATA_DIR}/dtbpack.built" "${CMDLINE}" \
    || fail_help "pongo-linux failed to upload the kernel." \
        "  Hold Side + Volume Down for 10s, try another USB-A port, and retry."

CURRENT_STEP="Waiting for Android ADB verification"
info "[5/5] Waiting for Android boot status..."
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
                ok "Cached header block (${hdr}) — future boots will skip scanning."
            fi
            [[ "${mnt}" == "1" ]] && ok "Persistent ${UD_GB} GB storage is active." || warn "Persistent storage fell back to RAM tmpfs (check: adb shell 'dmesg | grep sc-userdata')."
        fi
        echo ""
        echo "=== ANDROID STATUS ==="
        adb shell '
          echo "Touch   : $(ps -A | grep hx-touchd | head -n1)"
          echo "Wi-Fi   : $(ip -o link show wlan0 2>/dev/null || echo missing)"
          echo "Storage : $(df -h /data | tail -n1)"
        '
        ok "Android 10 is ready!"
    else
        warn "ADB check timed out (Android may already be booting normally on screen)."
    fi
fi
