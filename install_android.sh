#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# iPhone 7 Plus (iPhone9,4 / D111AP) - Android 10 (Sandcastle) Installer
# Repository : [https://github.com/xyy1552/iphone7plus-sandcastle-ios15](https://github.com/xyy1552/iphone7plus-sandcastle-ios15)
# Release    : [https://github.com/xyy1552/iphone7plus-sandcastle-ios15/releases/download/images/images.zip](https://github.com/xyy1552/iphone7plus-sandcastle-ios15/releases/download/images/images.zip)
# Tested ONLY on iPhone 7 Plus (iPhone9,4) running iOS 15.8.8.
# Contact    : @Xyy155 ([https://t.me/Xyy155](https://t.me/Xyy155))
# ==============================================================================

REPO_URL="[https://github.com/xyy1552/iphone7plus-sandcastle-ios15](https://github.com/xyy1552/iphone7plus-sandcastle-ios15)"
IMAGES_ZIP_URL="[https://github.com/xyy1552/iphone7plus-sandcastle-ios15/releases/download/images/images.zip](https://github.com/xyy1552/iphone7plus-sandcastle-ios15/releases/download/images/images.zip)"
BOOT_SCRIPT_RAW_URL="[https://raw.githubusercontent.com/xyy1552/iphone7plus-sandcastle-ios15/main/boot_android.sh](https://raw.githubusercontent.com/xyy1552/iphone7plus-sandcastle-ios15/main/boot_android.sh)"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="/opt/iphone7plus-sandcastle-ios15"
UD_CONF="${DATA_DIR}/userdata.conf"
BIN_DIR="/bin"

TMP_DIR=""
V_LOOP=""
V_MNT=""
IPROXY_PID=""
SSH_SOCK=""
SSH_PORT_LOCAL=2222
SSH_PORT_PHONE=22
CURRENT_STEP="Initialization"

HAS_DOPAMINE=1
USE_PERSISTENT=0
USERDATA_GB=0
TARGET_EXT4_BLOCKS=0
IOS_DEV=""
IOS_MNT=""
WE_MOUNTED=0
IOS_EFFECTIVE_FREE_GB=0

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

trap 'fail_help "Unexpected failure at line ${LINENO}: ${BASH_COMMAND}" "  1. Connect your iPhone 7 Plus directly via a USB-A to Lightning cable (avoid USB hubs).\n  2. Unlock your iPhone and tap Trust This Computer.\n  3. Re-run: sudo ./install_android.sh"' ERR

cleanup() {
    set +e
    [[ -n "${SSH_SOCK}" && -S "${SSH_SOCK}" ]] && ssh -S "${SSH_SOCK}" -O exit -p "${SSH_PORT_LOCAL}" root@127.0.0.1 >/dev/null 2>&1 || true
    [[ -n "${IPROXY_PID}" ]] && kill "${IPROXY_PID}" >/dev/null 2>&1 || true
    [[ -n "${V_MNT}" ]] && mountpoint -q "${V_MNT}" 2>/dev/null && { sync; umount "${V_MNT}" >/dev/null 2>&1 || true; }
    [[ -n "${V_LOOP}" ]] && losetup -d "${V_LOOP}" >/dev/null 2>&1 || true
    [[ -n "${TMP_DIR}" && -d "${TMP_DIR}" ]] && rm -rf "${TMP_DIR}" >/dev/null 2>&1 || true
    [[ -n "${SSH_SOCK}" ]] && rm -f "${SSH_SOCK}" >/dev/null 2>&1 || true
}
trap cleanup EXIT

[[ "${EUID}" -eq 0 ]] || fail_help "This installer must be run as root." "  Run: sudo ./install_android.sh"

install_system_packages() {
    CURRENT_STEP="Installing Linux system packages"
    info "Detecting Linux distribution and installing required packages..."
    if command -v apt-get >/dev/null 2>&1; then
        apt-get update -y >/dev/null 2>&1 || true
        for p in curl ca-certificates unzip openssh-client usbmuxd libusbmuxd-tools libimobiledevice-utils e2fsprogs xz-utils python3 openssl usbutils gcc util-linux; do
            DEBIAN_FRONTEND=noninteractive apt-get install -y "$p" >/dev/null 2>&1 || true
        done
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y --skip-broken curl ca-certificates unzip openssh-clients usbmuxd libusbmuxd-utils libimobiledevice-utils e2fsprogs xz python3 openssl usbutils gcc util-linux >/dev/null 2>&1 || true
    elif command -v pacman >/dev/null 2>&1; then
        pacman -Sy --noconfirm --needed curl ca-certificates unzip openssh usbmuxd libusbmuxd libimobiledevice e2fsprogs xz python openssl usbutils gcc util-linux >/dev/null 2>&1 || true
    elif command -v zypper >/dev/null 2>&1; then
        zypper --non-interactive install --no-recommends curl ca-certificates unzip openssh usbmuxd libusbmuxd-tools libimobiledevice-tools e2fsprogs xz python3 openssl usbutils gcc util-linux >/dev/null 2>&1 || true
    elif command -v apk >/dev/null 2>&1; then
        apk add --no-cache bash curl ca-certificates unzip openssh-client usbmuxd libusbmuxd libimobiledevice-progs e2fsprogs e2fsprogs-extra xz python3 openssl usbutils gcc musl-dev util-linux >/dev/null 2>&1 || true
    else
        warn "Unknown package manager; checking preinstalled tools..."
    fi
    if command -v systemctl >/dev/null 2>&1; then
        systemctl start usbmuxd >/dev/null 2>&1 || true
    fi

    local missing=()
    for c in curl unzip ssh iproxy e2fsck debugfs xz python3 openssl lsusb losetup; do
        command -v "$c" >/dev/null 2>&1 || missing+=("$c")
    done
    [[ "${#missing[@]}" -eq 0 ]] || fail_help "Missing required Linux tools: ${missing[*]}" \
        "  Install them using your package manager:\n    Ubuntu/Debian : sudo apt install curl unzip openssh-client usbmuxd libusbmuxd-tools e2fsprogs xz-utils python3 openssl usbutils gcc\n    Fedora        : sudo dnf install curl unzip openssh-clients usbmuxd libusbmuxd-utils libimobiledevice-utils e2fsprogs xz python3 openssl usbutils gcc\n    Arch Linux    : sudo pacman -S curl unzip openssh usbmuxd libusbmuxd libimobiledevice e2fsprogs xz python openssl usbutils gcc\n    openSUSE      : sudo zypper install curl unzip openssh usbmuxd libusbmuxd-tools libimobiledevice-tools e2fsprogs xz python3 openssl usbutils gcc"
    ok "All required Linux system packages are ready."
}

check_pc_space_and_tmp() {
    CURRENT_STEP="Checking PC disk space"
    mkdir -p "${DATA_DIR}"
    local free_gb=$(( $(df -Pk "${SCRIPT_DIR}" | awk 'NR==2 {print $4}') / 1048576 ))
    info "Available space on PC (${SCRIPT_DIR}): ${free_gb} GB (minimum 8 GB required)."
    [[ "${free_gb}" -ge 8 ]] || fail_help "Not enough free disk space on your PC (${free_gb} GB free, need at least 8 GB)." \
        "  Free up at least 8 GB on the partition containing ${SCRIPT_DIR}, or move this folder to a drive with more space."
    TMP_DIR="$(mktemp -d "${SCRIPT_DIR}/tmp_install.XXXXXX")"
    ok "Created temporary workspace: ${TMP_DIR}"
}

ask_jailbreak_and_prepare() {
    CURRENT_STEP="Jailbreak & OpenSSH setup"
    echo -e "\n${BOLD}========================================================================${NC}"
    echo -e "${BOLD}  iPhone 7 Plus (iPhone9,4 / iOS 15.8.8) - Android 10 Installer${NC}"
    echo -e "${BOLD}========================================================================${NC}"
    echo -e "${YELLOW}WARNING: Tested ONLY on iPhone 7 Plus (iPhone9,4) running iOS 15.8.8.${NC}"
    echo -e "${YELLOW}         It may not work on other devices or iOS versions.${NC}\n"

    local ans=""
    while true; do
        read -r -p "Is your iPhone 7 Plus ALREADY jailbroken with Dopamine (with OpenSSH Server installed)? [y/n]: " ans
        case "$ans" in
            [Yy]|[Yy][Ee][Ss]) HAS_DOPAMINE=1; break ;;
            [Nn]|[Nn][Oo])     HAS_DOPAMINE=0; break ;;
            *) echo "Please answer y (yes) or n (no)." ;;
        esac
    done

    if [[ "${HAS_DOPAMINE}" == "0" ]]; then
        local arch; arch="$(uname -m)"
        local p_url="[https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-x86_64](https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-x86_64)"
        [[ "${arch}" == "aarch64" ]] && p_url="[https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-arm64](https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-arm64)"
        local jb_bin="${TMP_DIR}/palera1n_jb"
        info "Downloading official palera1n (${arch}) to jailbreak your iPhone..."
        curl -fL --retry 3 --retry-delay 2 --progress-bar "${p_url}" -o "${jb_bin}" \
            || fail_help "Failed to download official palera1n from ${p_url}." \
                "  Check your internet connection or download palera1n manually from [https://palera.in](https://palera.in)"
        chmod 0755 "${jb_bin}"

        echo -e "\n${BOLD}--- Step: Jailbreak iPhone 7 Plus with palera1n (Rootless) ---${NC}"
        echo "  1. Plug your iPhone 7 Plus directly into a USB-A port and unlock it."
        echo "  2. Tap 'Trust' on your iPhone if prompted."
        echo "  3. palera1n will enter Recovery Mode and guide you into DFU mode."
        read -r -p "Press Enter when ready to start palera1n..."

        if command -v systemctl >/dev/null 2>&1; then
            systemctl stop fwupd >/dev/null 2>&1 || true
        fi
        "${jb_bin}" -l || fail_help "palera1n jailbreak did not complete." \
            "  1. Use a direct USB-A to Lightning cable (USB-C cables often fail checkm8 DFU).\n  2. If stuck in Recovery Mode, exit with: sudo ${jb_bin} -n (or hold Side + Volume Down for 10s).\n  3. Re-run sudo ./install_android.sh."

        echo -e "\n${BOLD}--- Step: Install OpenSSH Server on your iPhone ---${NC}"
        echo "  Wait for your iPhone to boot back into iOS, unlock it, then:"
        echo "  1. Open the 'palera1n' loader app on your Home Screen (wait ~30s if not visible yet)."
        echo "  2. Tap 'Sileo' and set your jailbreak passcode/password when prompted."
        echo "  3. Open Sileo -> Search -> install 'OpenSSH Server' (openssh-server)."
        echo "  4. Keep your iPhone unlocked and plugged into this PC."
        read -r -p "Press Enter once OpenSSH Server is installed and your iPhone is unlocked..."
    else
        echo -e "\n${BOLD}--- Dopamine Jailbreak Checklist ---${NC}"
        echo "  1. Make sure Dopamine jailbreak is currently ACTIVE."
        echo "  2. Make sure 'OpenSSH Server' is installed via Sileo or Zebra."
        echo "  3. Plug your iPhone 7 Plus into this PC, unlock it, and tap 'Trust' if prompted."
        read -r -p "Press Enter when ready to connect to your iPhone over USB SSH..."
    fi
}

connect_ios_ssh() {
    CURRENT_STEP="Connecting to iPhone over USB SSH"
    pkill -x iproxy >/dev/null 2>&1 || true
    SSH_SOCK="${TMP_DIR}/ssh.sock"; rm -f "${SSH_SOCK}"

    iproxy "${SSH_PORT_LOCAL}" 22 >/dev/null 2>&1 & IPROXY_PID=$!; sleep 2
    if ! python3 -c "import socket; s=socket.create_connection(('127.0.0.1',${SSH_PORT_LOCAL}),2); s.close()" 2>/dev/null; then
        kill "${IPROXY_PID}" >/dev/null 2>&1 || true
        iproxy "${SSH_PORT_LOCAL}" 44 >/dev/null 2>&1 & IPROXY_PID=$!; sleep 2
        if python3 -c "import socket; s=socket.create_connection(('127.0.0.1',${SSH_PORT_LOCAL}),2); s.close()" 2>/dev/null; then
            SSH_PORT_PHONE=44
            info "Detected palera1n SSH on port 44."
        else
            fail_help "Could not reach SSH on your iPhone (ports 22 and 44 did not respond over USB)." \
                "  1. Unlock your iPhone and tap 'Trust This Computer'.\n  2. Run: sudo systemctl restart usbmuxd\n  3. Verify your jailbreak (Dopamine or palera1n) is active and 'OpenSSH Server' is installed.\n  4. Re-run sudo ./install_android.sh."
        fi
    fi

    SSH_BASE=(ssh -C -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15 -o ControlMaster=auto -o "ControlPath=${SSH_SOCK}" -o ControlPersist=30m -p "${SSH_PORT_LOCAL}" root@127.0.0.1)
    info "Connecting to iPhone via SSH (enter your iPhone root password once when prompted)..."
    "${SSH_BASE[@]}" 'echo SSH_OK' 2>/dev/null | grep -q "SSH_OK" \
        || fail_help "SSH authentication failed." \
            "  Check your iPhone root password (default is often 'alpine' or the password you set in Dopamine/palera1n) and re-run."
    ok "Connected to iPhone over USB SSH (phone port ${SSH_PORT_PHONE})."
}

prepare_ios_volume_and_check_space() {
    CURRENT_STEP="Checking iPhone APFS volume & free storage"
    info "Preparing Android APFS volume, verifying iOS firmware, and checking free space on iPhone..."

    local ios_out
    ios_out="$("${SSH_BASE[@]}" '
export PATH=/var/jb/usr/sbin:/var/jb/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/sbin:/usr/bin:/sbin:/bin
DEV=""
for d in /dev/disk0s1s*; do
    [ -e "$d" ] || continue
    [ "$(/System/Library/Filesystems/apfs.fs/apfs.util -p "$d" 2>/dev/null)" = "Android" ] && { DEV="$d"; break; }
done
if [ -z "$DEV" ]; then
    newfs_apfs -A -v Android /dev/disk0s1 >/tmp/sc_newfs.log 2>&1 || { echo "VOL_ERR=$(cat /tmp/sc_newfs.log)"; exit 0; }
    sleep 2
    for d in /dev/disk0s1s*; do
        [ -e "$d" ] || continue
        [ "$(/System/Library/Filesystems/apfs.fs/apfs.util -p "$d" 2>/dev/null)" = "Android" ] && { DEV="$d"; break; }
    done
fi
[ -n "$DEV" ] || { echo "VOL_ERR=Android APFS volume not found after creation"; exit 0; }

MNT="$(mount | while read -r dev on mp rest; do [ "$dev" = "$DEV" ] && { echo "$mp"; break; }; done)"
WE_MOUNTED=0
if [ -z "$MNT" ]; then
    MNT="/private/var/mnt/android"; mkdir -p "$MNT"
    mount -t apfs "$DEV" "$MNT" 2>/tmp/sc_m.err || mount_apfs "$DEV" "$MNT" 2>>/tmp/sc_m.err || { echo "VOL_ERR=$(cat /tmp/sc_m.err)"; exit 0; }
    WE_MOUNTED=1
fi

if [ ! -d "$MNT/firmware/multitouch" ] || [ ! -d "$MNT/firmware/wifi" ]; then
    if [ -d /usr/share/firmware ]; then
        mkdir -p "$MNT/firmware"
        cp -a /usr/share/firmware/. "$MNT/firmware/" 2>/dev/null || cp -R /usr/share/firmware/* "$MNT/firmware/"
        sync
    else
        echo "VOL_ERR=/usr/share/firmware not found on iOS."
        exit 0
    fi
fi

rm -f "$MNT/nand.new" "$MNT/userdata.img.part"
OLD_BYTES=0
if [ -f "$MNT/nand" ]; then
    n_sz="$(ls -ln "$MNT/nand" | while read -r a b c d sz rest; do echo "$sz"; done)"
    OLD_BYTES=$((OLD_BYTES + ${n_sz:-0}))
fi
if [ -f "$MNT/userdata.img" ]; then
    u_sz="$(ls -ln "$MNT/userdata.img" | while read -r a b c d sz rest; do echo "$sz"; done)"
    OLD_BYTES=$((OLD_BYTES + ${u_sz:-0}))
fi
echo "DEV=$DEV"
echo "MNT=$MNT"
echo "WE_MOUNTED=$WE_MOUNTED"
echo "OLD_BYTES=$OLD_BYTES"
echo "DF_LINE=$(df -Pk "$MNT" 2>/dev/null | tail -n 1 || df -k "$MNT" | tail -n 1)"
')"
    grep -q "^VOL_ERR=" <<< "${ios_out}" && fail_help "iPhone APFS setup failed: $(sed -n 's/^VOL_ERR=//p' <<< "${ios_out}")" \
        "  1. Ensure your device is an iPhone 7 Plus (iPhone9,4) on iOS 15.8.8.\n  2. Confirm SSH logged in as root.\n  3. Reboot iPhone, re-jailbreak, and re-run sudo ./install_android.sh."

    IOS_DEV="$(awk -F= '/^DEV=/{print $2}' <<< "${ios_out}")"
    IOS_MNT="$(awk -F= '/^MNT=/{print $2}' <<< "${ios_out}")"
    WE_MOUNTED="$(awk -F= '/^WE_MOUNTED=/{print $2}' <<< "${ios_out}")"

    local free_kb old_bytes free_gb reclaim_gb
    free_kb="$(sed -n 's/^DF_LINE=//p' <<< "${ios_out}" | awk '{print $4}')"
    old_bytes="$(awk -F= '/^OLD_BYTES=/{print $2}' <<< "${ios_out}")"
    free_gb=$((free_kb / 1048576))
    reclaim_gb=$(( ${old_bytes:-0} / 1073741824 ))
    IOS_EFFECTIVE_FREE_GB=$((free_gb + reclaim_gb))

    ok "Android APFS volume ${IOS_DEV} mounted at ${IOS_MNT} (Touch & Wi-Fi firmware ready)."
    info "Note: iOS 15.8.8 system footprint (~7 GB) is already excluded from the free space below."
    if [[ "${reclaim_gb}" -gt 0 ]]; then
        info "iPhone storage available: ${free_gb} GB currently free + ${reclaim_gb} GB from previous Android files = ${IOS_EFFECTIVE_FREE_GB} GB usable."
    else
        info "iPhone storage available: ${IOS_EFFECTIVE_FREE_GB} GB free."
    fi

    if [[ "${IOS_EFFECTIVE_FREE_GB}" -lt 8 ]]; then
        fail_help "Not enough free space on your iPhone (${IOS_EFFECTIVE_FREE_GB} GB available; minimum 8 GB needed even for Live Boot)." \
            "  Free up at least $((8 - IOS_EFFECTIVE_FREE_GB)) GB in iOS Settings -> General -> iPhone Storage, then re-run sudo ./install_android.sh."
    fi
}

choose_storage_mode() {
    CURRENT_STEP="Choosing Android storage mode"
    echo ""
    local ans=""
    while true; do
        read -r -p "Do you want persistent Android storage saved on your iPhone? [y/n]: " ans
        case "$ans" in
            [Yy]|[Yy][Ee][Ss]) USE_PERSISTENT=1; break ;;
            [Nn]|[Nn][Oo])     USE_PERSISTENT=0; break ;;
            *) echo "Please answer y (yes) or n (no)." ;;
        esac
    done

    if [[ "${USE_PERSISTENT}" == "1" ]]; then
        local max_gb=$((IOS_EFFECTIVE_FREE_GB - 8))
        [[ "${max_gb}" -gt 64 ]] && max_gb=64

        if [[ "${max_gb}" -lt 4 ]]; then
            warn "Your iPhone has ${IOS_EFFECTIVE_FREE_GB} GB available, which is less than the 12 GB needed for the minimum 4 GB persistent storage (4 GB data + 4 GB nand + 4 GB iOS buffer)."
            while true; do
                read -r -p "Switch to Live Boot (RAM / tmpfs) instead? [y/n]: " ans
                case "$ans" in
                    [Yy]|[Yy][Ee][Ss]) USE_PERSISTENT=0; ok "Switched to Live Boot (RAM / tmpfs)."; return 0 ;;
                    [Nn]|[Nn][Oo])
                        fail_help "Not enough iPhone free space for persistent storage (4 GB minimum)." \
                            "  Free up at least $((12 - IOS_EFFECTIVE_FREE_GB)) GB more space on iOS and re-run sudo ./install_android.sh."
                        ;;
                esac
            done
        fi

        local pick=""
        while true; do
            read -r -p "Enter persistent storage size in GB (4 GB - ${max_gb} GB): " pick
            pick="${pick//GB/}"; pick="${pick//gb/}"; pick="${pick// /}"
            if [[ "${pick}" =~ ^[0-9]+$ ]]; then
                pick="$((10#${pick}))"
                if [[ "${pick}" -ge 4 && "${pick}" -le "${max_gb}" ]]; then
                    USERDATA_GB="${pick}"
                    break
                fi
            fi
            echo "Invalid size. Enter a whole number between 4 and ${max_gb}."
        done

        # For power-of-2 sizes (4, 8, 16, 32, 64), keep ext4 size <= (g*1e9 - 1.5e9) so Android 10's
        # FileUtils.roundStorageSize() reports the exact chosen capacity instead of doubling it.
        # For non-power-of-2 sizes, use the full allocated GiB.
        TARGET_EXT4_BLOCKS="$(python3 -c 'import sys; g=int(sys.argv[1]); b=min(g*262144-4096,(g*1000000000-1500000000)//4096) if g in (4,8,16,32,64) else (g*262144-4096); print(max((b//1024)*1024,262144))' "${USERDATA_GB}")"
        ok "Selected persistent storage: ${USERDATA_GB} GB (ext4 blocks: ${TARGET_EXT4_BLOCKS})."
    else
        ok "Selected Live Boot (RAM / tmpfs — resets on reboot, uses ~3.3 GB on iPhone)."
    fi
}

download_and_install_release_files() {
    CURRENT_STEP="Downloading & installing release files from GitHub"
    local zip_path="${TMP_DIR}/images.zip"
    local rel_dir="${TMP_DIR}/release"
    mkdir -p "${rel_dir}"

    info "Downloading images.zip from ${IMAGES_ZIP_URL}..."
    curl -fL --retry 3 --retry-delay 2 --progress-bar "${IMAGES_ZIP_URL}" -o "${zip_path}" \
        || fail_help "Failed to download images.zip from ${IMAGES_ZIP_URL}." \
            "  1. Check your internet connection.\n  2. Verify the release URL is reachable: ${IMAGES_ZIP_URL}"

    info "Unzipping images.zip..."
    unzip -o -q "${zip_path}" -d "${rel_dir}" \
        || fail_help "Failed to unzip images.zip." \
            "  The download may be incomplete. Re-run sudo ./install_android.sh."

    local req
    for req in nand-touch-wifi.raw.xz Android.Image.xz dtbpack.built palera1n Pongo-2.6.1.bin pongo-bootr pongo-linux scdata SHA256SUMS.txt; do
        [[ -s "${rel_dir}/${req}" ]] || fail_help "Missing '${req}' inside images.zip." \
            "  Verify images.zip contains all 9 files directly at root (no subfolder)."
    done

    info "Verifying SHA256SUMS.txt checksums..."
    (cd "${rel_dir}" && sha256sum -c SHA256SUMS.txt >/dev/null) \
        || fail_help "SHA256 checksum verification failed for files inside images.zip." \
            "  Re-run sudo ./install_android.sh to re-download images.zip cleanly."
    ok "All 9 release files verified."

    info "Installing executables (palera1n, pongo-bootr, pongo-linux) into ${BIN_DIR}/..."
    install -m 0755 "${rel_dir}/palera1n"    "${BIN_DIR}/palera1n"
    install -m 0755 "${rel_dir}/pongo-bootr" "${BIN_DIR}/pongo-bootr"
    install -m 0755 "${rel_dir}/pongo-linux" "${BIN_DIR}/pongo-linux"
    ok "Executables installed to ${BIN_DIR}/."

    info "Installing boot images into ${DATA_DIR}/..."
    xz -dc "${rel_dir}/Android.Image.xz" > "${DATA_DIR}/Android.Image"
    cp -f "${rel_dir}/dtbpack.built"   "${DATA_DIR}/dtbpack.built"
    cp -f "${rel_dir}/Pongo-2.6.1.bin" "${DATA_DIR}/Pongo-2.6.1.bin"

    if [[ "${USE_PERSISTENT}" == "1" ]]; then
        cp -f "${rel_dir}/scdata" "${TMP_DIR}/scdata"
        chmod 0755 "${TMP_DIR}/scdata"
    fi

    info "Extracting nand-touch-wifi.raw.xz into temp workspace (~15-30s)..."
    xz -dc "${rel_dir}/nand-touch-wifi.raw.xz" > "${TMP_DIR}/nand.work.raw"
    ok "Boot files installed and nand extracted."
}

patch_nand_persistent() {
    [[ "${USE_PERSISTENT}" == "1" ]] || return 0
    CURRENT_STEP="Patching nand for ${USERDATA_GB} GB persistent storage"
    info "Patching vendor partition inside temp nand for ${USERDATA_GB} GB persistent /data..."

    read -r V_OFF V_SZ < <(python3 - "${TMP_DIR}/nand.work.raw" <<'PY_FINDV_EOF'
import struct, sys
with open(sys.argv[1], "rb") as f:
    sec_sz = next((s for s in (4096, 512) if (f.seek(s) or True) and f.read(8) == b"EFI PART"), None)
    assert sec_sz is not None
    f.seek(sec_sz)
    part_lba, num_parts, entry_sz = struct.unpack_from("<QII", f.read(92), 72)
    f.seek(part_lba * sec_sz)
    table = f.read(num_parts * entry_sz)
    super_off = super_sz = None
    for i in range(num_parts):
        ent = table[i * entry_sz : (i + 1) * entry_sz]
        fl, ll = struct.unpack_from("<QQ", ent, 32)
        if ent[56:128].decode("utf-16le", "ignore").rstrip("\x00") == "super":
            super_off, super_sz = fl * sec_sz, (ll - fl + 1) * sec_sz; break
    assert super_off is not None
    f.seek(super_off)
    head = f.read(min(super_sz, 1024 * 1024))
    hpos = head.find(struct.pack("<I", 0x414C5030), 4096)
    _, _, _, hsz = struct.unpack_from("<IHHI", head, hpos)
    p_off, p_cnt, p_esz = struct.unpack_from("<III", head, hpos + 80)
    e_off, e_cnt, e_esz = struct.unpack_from("<III", head, hpos + 92)
    tb = hpos + hsz
    for i in range(p_cnt):
        pname, _, fext, nexts, _ = struct.unpack_from("<36sIIII", head, tb + p_off + i * p_esz)
        if pname.split(b"\x00", 1)[0].decode("ascii", "ignore") == "vendor":
            nsec, ttype, ssec, _ = struct.unpack_from("<QIQI", head, tb + e_off + fext * e_esz)
            print(super_off + ssec * 512, nsec * 512); sys.exit(0)
sys.exit(1)
PY_FINDV_EOF
) || fail_help "Could not locate vendor partition in nand image." "  Confirm nand-touch-wifi.raw.xz inside images.zip is intact."

    V_LOOP="$(losetup --find --show -o "${V_OFF}" --sizelimit "${V_SZ}" "${TMP_DIR}/nand.work.raw")"
    V_MNT="${TMP_DIR}/mnt_vendor"; mkdir -p "${V_MNT}"
    mount -t ext4 -o rw "${V_LOOP}" "${V_MNT}"

    cp -f "${TMP_DIR}/scdata" "${V_MNT}/bin/scdata"
    chmod 0755 "${V_MNT}/bin/scdata"; chown 0:2000 "${V_MNT}/bin/scdata"

    cat <<'SC_UD_SH' > "${V_MNT}/bin/sc-userdata.sh"
#!/vendor/bin/sh
export PATH=/system/bin:/vendor/bin
log() { echo "sc-userdata: $*" > /dev/kmsg; }
TARGET_BLOCKS=__TARGET_BLOCKS__
v=$(getprop ro.boot.sc_userdata)
[ -n "$v" ] || exit 0
nonce=${v%%:*}; hdr=; case "$v" in *:*) hdr=${v#*:} ;; esac
[ -f /apfs/userdata.img ] || { log "/apfs/userdata.img missing"; exit 0; }
if [ -z "$hdr" ]; then
    blocks=$(( $(cat /sys/class/block/nvme0n1p1/size) / 8 ))
    log "scanning $blocks blocks..."
    hdr=$(/vendor/bin/scdata scan "$nonce" "$blocks" 2>/dev/kmsg) || { log "scan failed"; exit 0; }
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true
fi
setprop sc.userdata.hdr "$hdr"
loopdev=""
for cand in /dev/block/loop2 /dev/block/loop3 /dev/block/loop4 /dev/block/loop5 /dev/block/loop6 /dev/block/loop7; do
    [ -b "$cand" ] || continue
    losetup "$cand" /dev/block/nvme0n1p1 2>/dev/null && { loopdev="$cand"; break; }
done
[ -n "$loopdev" ] || { log "no free loop device"; exit 0; }
table=$(SCDATA_FILE=/apfs/userdata.img SCDATA_DEV="$loopdev" /vendor/bin/scdata attach "$nonce" "$hdr" 2>/dev/kmsg) || { losetup -d "$loopdev" 2>/dev/null; exit 0; }
dmctl create sc_userdata $table >/dev/null 2>/dev/kmsg || { losetup -d "$loopdev" 2>/dev/null; exit 0; }
dev=$(dmctl getpath sc_userdata); dmname=${dev##*/}
i=0; while [ ! -b "$dev" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
if [ ! -b "$dev" ] && [ -r "/sys/block/$dmname/dev" ]; then
    mm=$(cat "/sys/block/$dmname/dev"); mknod "$dev" b "${mm%%:*}" "${mm#*:}" 2>/dev/null || true
fi
[ -b "$dev" ] || { log "dm node missing ($dev)"; exit 0; }
dm_blocks=$(( $(blockdev --getsz "$dev") / 8 ))
[ "$TARGET_BLOCKS" -gt "$dm_blocks" ] && TARGET_BLOCKS="$dm_blocks"
magic=$(dd if="$dev" bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1 | tr -d ' \n')
if [ "$magic" != "53ef" ]; then
    log "formatting new ext4 ($TARGET_BLOCKS blocks, 0% reserved) on $dev"
    mke2fs -F -t ext4 -m 0 -I 256 -L sc_userdata -q "$dev" "$TARGET_BLOCKS" 2>/dev/kmsg || exit 0
    setprop sc.userdata.fresh 1
else
    e2fsck -p "$dev" > /dev/kmsg 2>&1 || true
    if command -v resize2fs >/dev/null 2>&1; then
        cur_blocks=$(dd if="$dev" bs=1 skip=1028 count=4 2>/dev/null | od -An -tu4 2>/dev/null | tr -d ' \n')
        case "$cur_blocks" in ''|*[!0-9]*) cur_blocks="" ;; esac
        if [ -n "$cur_blocks" ] && [ "$cur_blocks" -lt "$TARGET_BLOCKS" ]; then
            log "expanding ext4 from $cur_blocks to $TARGET_BLOCKS blocks on $dev"
            e2fsck -pf "$dev" > /dev/kmsg 2>&1 || true
            resize2fs "$dev" "$TARGET_BLOCKS" > /dev/kmsg 2>&1 || true
        fi
    fi
fi
mount -t ext4 -o noatime,nosuid,nodev "$dev" /data || exit 0
chmod 0771 /data; chown system:system /data
setprop sc.userdata.mounted 1
log "persistent /data mounted from $dev (hdr=$hdr, blocks=$TARGET_BLOCKS)"
SC_UD_SH

    sed -i "s|__TARGET_BLOCKS__|${TARGET_EXT4_BLOCKS}|g" "${V_MNT}/bin/sc-userdata.sh"
    chmod 0755 "${V_MNT}/bin/sc-userdata.sh"; chown 0:2000 "${V_MNT}/bin/sc-userdata.sh"

    cat <<'SC_UD_RC' > "${V_MNT}/etc/init/sc-userdata.rc"
on post-fs
    exec u:r:su:s0 root root -- /vendor/bin/sh /vendor/bin/sc-userdata.sh
SC_UD_RC
    chmod 0644 "${V_MNT}/etc/init/sc-userdata.rc"; chown 0:0 "${V_MNT}/etc/init/sc-userdata.rc"

    sync; umount "${V_MNT}"
    printf 'u:object_r:vendor_file:s0\0' > "${TMP_DIR}/c_bin"
    printf 'u:object_r:vendor_configs_file:s0\0' > "${TMP_DIR}/c_rc"
    debugfs -w -R "ea_set -f ${TMP_DIR}/c_bin /bin/scdata security.selinux" "${V_LOOP}" >/dev/null 2>&1
    debugfs -w -R "ea_set -f ${TMP_DIR}/c_bin /bin/sc-userdata.sh security.selinux" "${V_LOOP}" >/dev/null 2>&1
    debugfs -w -R "ea_set -f ${TMP_DIR}/c_rc /etc/init/sc-userdata.rc security.selinux" "${V_LOOP}" >/dev/null 2>&1
    e2fsck -fn "${V_LOOP}" >/dev/null
    losetup -d "${V_LOOP}"; V_LOOP=""
    ok "Patched nand locally for ${USERDATA_GB} GB persistent storage."
}

upload_to_iphone() {
    local rpath="export PATH=/var/jb/usr/sbin:/var/jb/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/sbin:/usr/bin:/sbin:/bin"

    "${SSH_BASE[@]}" "${rpath}; rm -f \"${IOS_MNT}/userdata.img\" \"${IOS_MNT}/userdata.img.part\" \"${IOS_MNT}/nand.new\" && sync" >/dev/null 2>&1 || true

    CURRENT_STEP="Uploading nand image to iPhone"
    info "Streaming nand image to iPhone (~45-90s, keep phone unlocked & plugged in)..."
    local lsha lsz rchk rsz rsha
    local dd_args=(if="${TMP_DIR}/nand.work.raw" bs=4M)
    if dd --help 2>&1 | grep -q 'status='; then
        dd_args+=(status=progress)
    fi
    lsha="$(sha256sum "${TMP_DIR}/nand.work.raw" | awk '{print $1}')"
    lsz="$(stat -c %s "${TMP_DIR}/nand.work.raw")"
    dd "${dd_args[@]}" | "${SSH_BASE[@]}" "${rpath}; cat > \"${IOS_MNT}/nand.new\" && sync"

    info "Verifying nand integrity on iPhone..."
    rchk="$("${SSH_BASE[@]}" "${rpath}; f=\"${IOS_MNT}/nand.new\"; echo \"LS=\$(ls -ln \"\$f\")\"; command -v sha256sum >/dev/null && echo \"SHA=\$(sha256sum \"\$f\")\" || { command -v shasum >/dev/null && echo \"SHA=\$(shasum -a 256 \"\$f\")\"; } || true")"
    rsz="$(sed -n 's/^LS=//p' <<< "${rchk}" | awk '{print $5}')"
    rsha="$(sed -n 's/^SHA=//p' <<< "${rchk}" | awk '{print $1}')"
    [[ "${lsz}" == "${rsz}" ]] || fail_help "Uploaded nand byte size mismatch (${lsz} vs ${rsz})." "  Use a reliable USB-A cable and re-run sudo ./install_android.sh."
    if [[ -n "${rsha}" && "${lsha}" != "${rsha}" ]]; then
        fail_help "Uploaded nand SHA256 mismatch." "  USB transfer corruption occurred. Try another USB-A port and re-run."
    fi
    "${SSH_BASE[@]}" "${rpath}; mv -f \"${IOS_MNT}/nand.new\" \"${IOS_MNT}/nand\" && sync"
    ok "nand verified and installed on iPhone."

    if [[ "${USE_PERSISTENT}" == "1" ]]; then
        CURRENT_STEP="Creating ${USERDATA_GB} GB userdata.img on iPhone"
        local nonce exp_b ud_sz
        nonce="$(openssl rand -hex 8)"
        exp_b=$((USERDATA_GB * 1073741824))
        cat <<'GEN_C' > "${TMP_DIR}/gen.c"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int main(int argc,char**argv){
  (void)argc;
  uint64_t nonce=strtoull(argv[1],NULL,16),total=strtoull(argv[2],NULL,10)*262144ULL;
  uint8_t*buf=calloc(256,4096); if(!buf)return 1;
  for(uint64_t i=0;i<total;){
    size_t n=(total-i<256)?(size_t)(total-i):256;
    for(size_t j=0;j<n;j++){uint8_t*p=buf+j*4096;memcpy(p,"SCUDATA1",8);uint64_t x=i+j;memcpy(p+8,&nonce,8);memcpy(p+16,&x,8);memcpy(p+24,&total,8);}
    for(size_t off=0,b=n*4096;off<b;){ssize_t w=write(1,buf+off,b-off);if(w<=0)return 1;off+=(size_t)w;}
    i+=n; if((i%262144ULL)==0){fprintf(stderr,"\r  [userdata.img] %llu / %llu GB...",(unsigned long long)(i/262144ULL),(unsigned long long)(total/262144ULL));fflush(stderr);}
  }
  fprintf(stderr,"\n"); free(buf); return 0;
}
GEN_C
        info "Streaming ${USERDATA_GB} GB tagged userdata.img to iPhone (keep phone unlocked & plugged in)..."
        if command -v gcc >/dev/null 2>&1 && gcc -O2 "${TMP_DIR}/gen.c" -o "${TMP_DIR}/gen" 2>/dev/null; then
            "${TMP_DIR}/gen" "${nonce}" "${USERDATA_GB}" | "${SSH_BASE[@]}" "${rpath}; cat > \"${IOS_MNT}/userdata.img.part\" && sync"
        else
            python3 -c 'import struct,sys; n=int(sys.argv[1],16); t=int(sys.argv[2])*262144; o=sys.stdout.buffer; p=bytes(4064)
for i in range(t): o.write(b"SCUDATA1"+struct.pack("<QQQ",n,i,t)+p)' "${nonce}" "${USERDATA_GB}" \
                | "${SSH_BASE[@]}" "${rpath}; cat > \"${IOS_MNT}/userdata.img.part\" && sync"
        fi
        ud_sz="$("${SSH_BASE[@]}" "${rpath}; ls -ln \"${IOS_MNT}/userdata.img.part\"" | awk '{print $5}')"
        [[ "${ud_sz}" == "${exp_b}" ]] || fail_help "userdata.img size mismatch (${ud_sz} vs ${exp_b})." "  Keep phone awake/plugged in and re-run."
        "${SSH_BASE[@]}" "${rpath}; mv -f \"${IOS_MNT}/userdata.img.part\" \"${IOS_MNT}/userdata.img\" && sync"
        printf 'UD_NONCE=%s\nUD_HDR=\nUD_GB=%s\n' "${nonce}" "${USERDATA_GB}" > "${UD_CONF}"
        ok "Persistent ${USERDATA_GB} GB userdata.img installed (UD_NONCE=${nonce})."
    else
        rm -f "${UD_CONF}"
        ok "Live Boot configured (no userdata.img created)."
    fi

    [[ "${WE_MOUNTED}" == "1" ]] && "${SSH_BASE[@]}" "${rpath}; umount \"${IOS_MNT}\" && rmdir \"${IOS_MNT}\"" >/dev/null 2>&1 || true
}

offer_install_boot_script() {
    CURRENT_STEP="Installing boot script to /bin"
    echo ""
    local ans=""
    local installed_global=0
    local prompt_msg="Do you want to install boot_android to /bin so you can boot Android from anywhere? [y/n]: "
    [[ -x "${BIN_DIR}/boot_android" ]] && prompt_msg="Update existing /bin/boot_android with the latest boot_android.sh? [y/n]: "
    while true; do
        read -r -p "${prompt_msg}" ans
        case "$ans" in
            [Yy]|[Yy][Ee][Ss])
                if [[ -s "${SCRIPT_DIR}/boot_android.sh" ]]; then
                    install -m 0755 "${SCRIPT_DIR}/boot_android.sh" "${BIN_DIR}/boot_android"
                else
                    info "Fetching boot_android.sh from ${BOOT_SCRIPT_RAW_URL}..."
                    curl -fL --retry 3 "${BOOT_SCRIPT_RAW_URL}" -o "${BIN_DIR}/boot_android" \
                        || fail_help "Could not fetch boot_android.sh from your repo." "  Copy boot_android.sh manually to ${BIN_DIR}/boot_android and chmod +x it."
                    chmod 0755 "${BIN_DIR}/boot_android"
                fi
                ln -sf "${BIN_DIR}/boot_android" "${BIN_DIR}/boot_android.sh"
                installed_global=1
                ok "Installed boot script to /bin/boot_android (and /bin/boot_android.sh)."
                break
                ;;
            [Nn]|[Nn][Oo])
                installed_global=0
                [[ -x "${BIN_DIR}/boot_android" ]] && warn "Note: an older /bin/boot_android still exists; use sudo ./boot_android.sh or update /bin/boot_android."
                break
                ;;
            *) echo "Please answer y (yes) or n (no)." ;;
        esac
    done

    echo -e "\n${GREEN}${BOLD}========================================================================${NC}"
    echo -e "${GREEN}${BOLD}  INSTALLATION COMPLETE!${NC}"
    echo -e "${GREEN}${BOLD}========================================================================${NC}"
    if [[ "${USE_PERSISTENT}" == "1" ]]; then
        echo "  Mode       : Persistent Storage (${USERDATA_GB} GB)"
        echo "  Boot Scan  : Persistent boot scans storage (~2-4 min) unless UD_HDR is cached in ${UD_CONF}."
    else
        echo "  Mode       : Live Boot (RAM / tmpfs - resets on reboot)"
    fi
    echo ""
    echo "  Android was NOT booted automatically."
    if [[ "${installed_global}" == "1" ]]; then
        echo -e "  To boot Android from ANY terminal window, run:"
        echo -e "    ${BOLD}sudo boot_android${NC}"
        echo -e "  (or: ${BOLD}sudo boot_android.sh${NC})"
    else
        echo -e "  To boot Android, run from this folder:"
        echo -e "    ${BOLD}sudo ./boot_android.sh${NC}"
    fi
    echo ""
    echo "  Return to iOS 15.8.8 anytime : hold Side (Power) + Volume Down for 10 seconds."
    echo "  Contact / Support            : @Xyy155 ([https://t.me/Xyy155](https://t.me/Xyy155))"
    echo ""
}

install_system_packages
check_pc_space_and_tmp
ask_jailbreak_and_prepare
connect_ios_ssh
prepare_ios_volume_and_check_space
choose_storage_mode
download_and_install_release_files
patch_nand_persistent
upload_to_iphone
offer_install_boot_script
