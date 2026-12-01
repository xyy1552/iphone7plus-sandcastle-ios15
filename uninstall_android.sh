#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# iPhone 7 Plus (iPhone9,4 / D111AP) - Android 10 (Sandcastle) Uninstaller
# Repository : [https://github.com/xyy1552/iphone7plus-sandcastle-ios15](https://github.com/xyy1552/iphone7plus-sandcastle-ios15)
# Tested ONLY on iPhone 7 Plus (iPhone9,4) running iOS 15.8.8.
# Contact    : @Xyy155 ([https://t.me/Xyy155](https://t.me/Xyy155))
# ==============================================================================

BIN_DIR="/bin"
DATA_DIR="/opt/iphone7plus-sandcastle-ios15"
TMP_DIR=""
IPROXY_PID=""
SSH_SOCK=""
SSH_PORT_LOCAL=2222
SSH_PORT_PHONE=22
CURRENT_STEP="Initialization"
REMOVE_IPHONE=0
REMOVE_PC=0

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
info() { echo -e "${CYAN}[INFO]${NC} $*"; }
ok()   { echo -e "${GREEN}[OK]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }

fail_help() {
    echo -e "\n${RED}${BOLD}[ERROR] Step '${CURRENT_STEP}' failed:${NC} $1"
    echo -e "${YELLOW}${BOLD}How to fix:${NC}\n$2"
    echo -e "\n${CYAN}Need help? Contact @Xyy155 on Telegram: [https://t.me/Xyy155$](https://t.me/Xyy155$){NC}"
    exit 1
}

trap 'fail_help "Unexpected failure at line ${LINENO}: ${BASH_COMMAND}" "  1. Keep your iPhone unlocked and connected via a USB-A to Lightning cable.\n  2. Re-run: sudo ./uninstall_android.sh"' ERR

cleanup() {
    set +e
    [[ -n "${SSH_SOCK}" && -S "${SSH_SOCK}" ]] && ssh -S "${SSH_SOCK}" -O exit -p "${SSH_PORT_LOCAL}" root@127.0.0.1 >/dev/null 2>&1 || true
    [[ -n "${IPROXY_PID}" ]] && kill "${IPROXY_PID}" >/dev/null 2>&1 || true
    [[ -n "${TMP_DIR}" && -d "${TMP_DIR}" ]] && rm -rf "${TMP_DIR}" >/dev/null 2>&1 || true
    [[ -n "${SSH_SOCK}" ]] && rm -f "${SSH_SOCK}" >/dev/null 2>&1 || true
}
trap cleanup EXIT

[[ "${EUID}" -eq 0 ]] || fail_help "This uninstaller must be run as root." "  Run: sudo ./uninstall_android.sh"

echo -e "\n${BOLD}========================================================================${NC}"
echo -e "${BOLD}  iPhone 7 Plus (iPhone9,4 / iOS 15.8.8) - Android 10 Uninstaller${NC}"
echo -e "${BOLD}========================================================================${NC}"
echo -e "${YELLOW}Safely removes the 'Android' APFS volume from your iPhone (without${NC}"
echo -e "${YELLOW}touching iOS) and/or cleans installed files from this Linux PC.${NC}\n"

ans=""
while true; do
    read -r -p "Remove Android from your iPhone (deletes Android APFS volume & frees storage)? [y/n]: " ans
    case "$ans" in
        [Yy]|[Yy][Ee][Ss]) REMOVE_IPHONE=1; break ;;
        [Nn]|[Nn][Oo])     REMOVE_IPHONE=0; break ;;
        *) echo "Please answer y (yes) or n (no)." ;;
    esac
done

while true; do
    read -r -p "Remove installed executables and boot files from this Linux PC? [y/n]: " ans
    case "$ans" in
        [Yy]|[Yy][Ee][Ss]) REMOVE_PC=1; break ;;
        [Nn]|[Nn][Oo])     REMOVE_PC=0; break ;;
        *) echo "Please answer y (yes) or n (no)." ;;
    esac
done

if [[ "${REMOVE_IPHONE}" == "0" && "${REMOVE_PC}" == "0" ]]; then
    info "Nothing selected. Exiting without changes."
    exit 0
fi

ensure_jailbreak_for_uninstall() {
    CURRENT_STEP="Jailbreak check"
    echo -e "\n${BOLD}--- iPhone Jailbreak Check ---${NC}"
    echo "  Boot your iPhone 7 Plus into normal iOS 15.8.8 first (hold Side + Volume Down 10s if still in Android)."

    local jb_ans=""
    while true; do
        read -r -p "Is your iPhone CURRENTLY jailbroken with SSH active (Dopamine or active palera1n)? [y/n]: " jb_ans
        case "$jb_ans" in
            [Yy]|[Yy][Ee][Ss])
                echo "  Make sure your iPhone is unlocked, plugged in via USB-A, and you tapped 'Trust'."
                read -r -p "Press Enter when ready to connect via SSH..."
                return 0
                ;;
            [Nn]|[Nn][Oo])
                break
                ;;
            *) echo "Please answer y (yes) or n (no)." ;;
        esac
    done

    CURRENT_STEP="Jailbreaking with palera1n"
    local p_bin=""
    local arch; arch="$(uname -m)"
    local p_url="[https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-x86_64](https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-x86_64)"
    [[ "${arch}" == "aarch64" ]] && p_url="[https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-arm64](https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-arm64)"

    # Prefer official latest palera1n for -l jailbreak (matching install_android.sh); fall back to /bin/palera1n if offline
    if command -v curl >/dev/null 2>&1; then
        p_bin="${TMP_DIR}/palera1n"
        info "Downloading official palera1n (${arch})..."
        if curl -fL --retry 3 --retry-delay 2 --progress-bar "${p_url}" -o "${p_bin}"; then
            chmod 0755 "${p_bin}"
        else
            p_bin=""
        fi
    fi

    if [[ -z "${p_bin}" ]]; then
        if [[ -x "${BIN_DIR}/palera1n" ]]; then
            p_bin="${BIN_DIR}/palera1n"
            warn "Offline fallback: using installed ${p_bin}."
        else
            fail_help "Could not download official palera1n and ${BIN_DIR}/palera1n was not found." \
                "  Check your internet connection or download palera1n manually from [https://palera.in](https://palera.in)"
        fi
    fi

    echo -e "\n${BOLD}--- Running palera1n (Rootless) ---${NC}"
    echo "  1. Plug your iPhone 7 Plus directly into a USB-A port and unlock it."
    echo "  2. palera1n will enter Recovery Mode and guide you into DFU mode."
    read -r -p "Press Enter when ready to start palera1n..."

    if command -v systemctl >/dev/null 2>&1; then
        systemctl stop fwupd >/dev/null 2>&1 || true
    fi
    "${p_bin}" -l || fail_help "palera1n jailbreak did not complete." \
        "  1. Use a direct USB-A to Lightning cable (avoid USB-C adapters/hubs).\n  2. If stuck in Recovery Mode, exit with: sudo ${p_bin} -n (or hold Side + Volume Down 10s).\n  3. Re-run sudo ./uninstall_android.sh."

    echo -e "\n${BOLD}--- Waiting for iOS to Finish Booting ---${NC}"
    echo "  Wait for your iPhone to boot back into iOS, unlock it, and tap 'Trust' if prompted."
    echo "  (palera1n automatically starts SSH on port 44, or OpenSSH on port 22 if installed.)"
    read -r -p "Press Enter once your iPhone is unlocked on the Home Screen..."
}

uninstall_from_iphone() {
    CURRENT_STEP="Checking required Linux tools"
    for c in ssh iproxy python3; do
        command -v "$c" >/dev/null 2>&1 || fail_help "Missing required tool: ${c}" \
            "  Install openssh-client, usbmuxd / libusbmuxd-tools, and python3 using your package manager."
    done
    if command -v systemctl >/dev/null 2>&1; then
        systemctl start usbmuxd >/dev/null 2>&1 || true
    fi

    TMP_DIR="$(mktemp -d /tmp/sc_uninstall.XXXXXX)"
    SSH_SOCK="${TMP_DIR}/ssh.sock"

    ensure_jailbreak_for_uninstall

    CURRENT_STEP="Connecting to jailbroken iOS over USB SSH"
    pkill -x iproxy >/dev/null 2>&1 || true

    iproxy "${SSH_PORT_LOCAL}" 22 >/dev/null 2>&1 & IPROXY_PID=$!; sleep 2
    if ! python3 -c "import socket; s=socket.create_connection(('127.0.0.1',${SSH_PORT_LOCAL}),2); s.close()" 2>/dev/null; then
        kill "${IPROXY_PID}" >/dev/null 2>&1 || true
        iproxy "${SSH_PORT_LOCAL}" 44 >/dev/null 2>&1 & IPROXY_PID=$!; sleep 2
        if python3 -c "import socket; s=socket.create_connection(('127.0.0.1',${SSH_PORT_LOCAL}),2); s.close()" 2>/dev/null; then
            SSH_PORT_PHONE=44
            info "Detected palera1n SSH on port 44."
        else
            fail_help "Could not reach SSH on your iPhone (ports 22 and 44 unreachable)." \
                "  1. Unlock your iPhone and tap 'Trust This Computer'.\n  2. Run: sudo systemctl restart usbmuxd\n  3. Verify Dopamine or palera1n is active and OpenSSH Server is installed."
        fi
    fi

    SSH_BASE=(ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15 -o ControlMaster=auto -o "ControlPath=${SSH_SOCK}" -o ControlPersist=10m -p "${SSH_PORT_LOCAL}" root@127.0.0.1)
    info "Connecting via SSH (enter your iPhone root password once when prompted; default is often 'alpine')..."
    "${SSH_BASE[@]}" 'echo SSH_OK' 2>/dev/null | grep -q "SSH_OK" \
        || fail_help "SSH login failed." "  Check your iPhone root password (default is often 'alpine' or the password you set in Dopamine/palera1n)."
    ok "Connected to iPhone (port ${SSH_PORT_PHONE})."

    CURRENT_STEP="Locating Android APFS volume on iPhone"
    local scan_out
    scan_out="$("${SSH_BASE[@]}" '
export PATH=/var/jb/usr/sbin:/var/jb/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/sbin:/usr/bin:/sbin:/bin
DEV=""
for d in /dev/disk0s1s*; do
    [ -e "$d" ] || continue
    vol="$(/System/Library/Filesystems/apfs.fs/apfs.util -p "$d" 2>/dev/null || true)"
    if [ "$vol" = "Android" ]; then
        DEV="$d"
        break
    fi
done
if [ -z "$DEV" ]; then
    echo "NO_ANDROID_VOL=1"
    exit 0
fi
echo "DEV=$DEV"
echo "VOL_NAME=$(/System/Library/Filesystems/apfs.fs/apfs.util -p "$DEV" 2>/dev/null || true)"
MNT="$(mount | while read -r dev on mp rest; do [ "$dev" = "$DEV" ] && { echo "$mp"; break; }; done)"
echo "MNT=$MNT"
')"

    if grep -q "^NO_ANDROID_VOL=1" <<< "${scan_out}"; then
        ok "No APFS volume named 'Android' found on your iPhone (already removed)."
        return 0
    fi

    local ios_dev ios_vol ios_mnt
    ios_dev="$(awk -F= '/^DEV=/{print $2}' <<< "${scan_out}")"
    ios_vol="$(awk -F= '/^VOL_NAME=/{print $2}' <<< "${scan_out}")"
    ios_mnt="$(awk -F= '/^MNT=/{print $2}' <<< "${scan_out}")"

    if [[ "${ios_vol}" != "Android" ]] || [[ "${ios_dev}" =~ ^/dev/disk0s1s[1-5]$ ]]; then
        fail_help "Safety check refused deletion of '${ios_dev}' (volume name: '${ios_vol}')." \
            "  This script only deletes an APFS volume strictly named 'Android' outside core iOS slices."
    fi

    echo ""
    warn "Found Android APFS volume on your iPhone: ${ios_dev} (name: '${ios_vol}')"
    warn "Deleting this volume permanently erases Android and all Android data, returning all space to iOS."
    local confirm=""
    read -r -p "Type DELETE to confirm removing ${ios_dev} ('Android'): " confirm
    if [[ "${confirm}" != "DELETE" ]]; then
        info "Cancelled iPhone removal. Nothing was modified on your iPhone."
        return 0
    fi

    CURRENT_STEP="Deleting Android APFS volume (${ios_dev})"
    local del_out
    del_out="$("${SSH_BASE[@]}" "
export PATH=/var/jb/usr/sbin:/var/jb/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/sbin:/usr/bin:/sbin:/bin
DEV=\"${ios_dev}\"
MNT=\"${ios_mnt}\"
if [ -n \"\$MNT\" ]; then
    umount \"\$MNT\" 2>/dev/null || umount -f \"\$MNT\" 2>/dev/null || true
    rmdir \"\$MNT\" 2>/dev/null || true
fi
if [ -x /sbin/apfs_deletefs ]; then
    /sbin/apfs_deletefs \"\$DEV\" >/tmp/sc_del.log 2>&1 && echo \"DEL_OK=1\" || echo \"DEL_ERR=\$(cat /tmp/sc_del.log)\"
elif command -v apfs_deletefs >/dev/null 2>&1; then
    apfs_deletefs \"\$DEV\" >/tmp/sc_del.log 2>&1 && echo \"DEL_OK=1\" || echo \"DEL_ERR=\$(cat /tmp/sc_del.log)\"
else
    echo \"DEL_ERR=apfs_deletefs not found on iOS\"
fi
")"

    if grep -q "^DEL_OK=1" <<< "${del_out}"; then
        ok "Deleted Android APFS volume (${ios_dev}). All storage has been returned to iOS 15.8.8."
    else
        local derr
        derr="$(sed -n 's/^DEL_ERR=//p' <<< "${del_out}")"
        warn "apfs_deletefs failed (${derr}). Removing Android files from ${ios_dev} instead..."
        "${SSH_BASE[@]}" "
export PATH=/var/jb/usr/sbin:/var/jb/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/sbin:/usr/bin:/sbin:/bin
MNT=\"/private/var/mnt/android\"
mkdir -p \"\$MNT\"
mount -t apfs \"${ios_dev}\" \"\$MNT\" 2>/dev/null || mount_apfs \"${ios_dev}\" \"\$MNT\" 2>/dev/null || true
rm -rf \"\$MNT/nand\" \"\$MNT/nand.new\" \"\$MNT/userdata.img\" \"\$MNT/userdata.img.part\" \"\$MNT/firmware\"
sync
umount \"\$MNT\" 2>/dev/null || true
rmdir \"\$MNT\" 2>/dev/null || true
" || fail_help "Could not delete ${ios_dev} or its files." \
            "  Reboot into jailbroken iOS, connect via SSH, and run: /sbin/apfs_deletefs ${ios_dev}"
        ok "Removed all Android files (nand, userdata.img, firmware) from ${ios_dev}. Storage reclaimed."
    fi
}

uninstall_from_pc() {
    CURRENT_STEP="Removing Android files from Linux PC"
    info "Removing installed executables from ${BIN_DIR}/..."
    rm -f \
        "${BIN_DIR}/palera1n" \
        "${BIN_DIR}/pongo-bootr" \
        "${BIN_DIR}/pongo-linux" \
        "${BIN_DIR}/boot_android" \
        "${BIN_DIR}/boot_android.sh" \
        "${BIN_DIR}/uninstall_android" \
        "${BIN_DIR}/uninstall_android.sh"

    info "Removing boot images and config from ${DATA_DIR}/..."
    rm -rf "${DATA_DIR}"

    ok "Removed all installed Android executables and boot images from this Linux PC."
}

if [[ "${REMOVE_IPHONE}" == "1" ]]; then
    uninstall_from_iphone
fi
if [[ "${REMOVE_PC}" == "1" ]]; then
    uninstall_from_pc
fi

echo -e "\n${GREEN}${BOLD}========================================================================${NC}"
echo -e "${GREEN}${BOLD}  UNINSTALL COMPLETE!${NC}"
echo -e "${GREEN}${BOLD}========================================================================${NC}"
echo "  You can delete this folder manually whenever you wish."
echo "  Contact / Support: @Xyy155 ([https://t.me/Xyy155](https://t.me/Xyy155))"
echo ""
