#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# iPhone 7 Plus (iPhone9,4 / D111AP) - Android 10 (Sandcastle) Installer
# Tested ONLY on iPhone 7 Plus (iPhone9,4) running iOS 15.8.8.
# Support / Telegram: https://t.me/xyy155
# ==============================================================================

# ------------------------------------------------------------------------------
# DOWNLOAD SETTINGS (YOUR GITHUB REPO ONLY)
# 1) Upload all files from ./release/ to a GitHub Release on your repository.
# 2) Set RELEASE_BASE_URL below (no trailing slash), e.g.:
#    RELEASE_BASE_URL="https://github.com/xyy1552/YOUR-REPO/releases/download/v1.0"
# 3) Change DOWNLOAD_ENABLED=0 to DOWNLOAD_ENABLED=1.
#
# External downloads are STRICTLY limited to:
#   - Linux system packages via your distro's package manager (apt/dnf/pacman/zypper/apk)
#   - Official palera1n ONLY when the iPhone is NOT Dopamine jailbroken
# ------------------------------------------------------------------------------
DOWNLOAD_ENABLED=0
RELEASE_BASE_URL=""

URL_NAND_XZ=""
URL_ANDROID_IMAGE_XZ=""
URL_DTBPACK=""
URL_PALERA1N=""
URL_PONGO_261=""
URL_PONGO_BOOTR=""
URL_PONGO_LINUX=""
URL_SCDATA=""
URL_SHA256SUMS=""

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASSETS_DIR="${SCRIPT_DIR}/assets"
LOCAL_RELEASE_DIR="${SCRIPT_DIR}/release"
UD_CONF="${ASSETS_DIR}/userdata.conf"
TMP_DIR=""
V_LOOP=""
V_MNT=""
IPROXY_PID=""
SSH_SOCK=""
SSH_PORT_LOCAL=2222
SSH_PORT_PHONE=22
CURRENT_STEP="Initialization"
USE_PERSISTENT=0
USERDATA_GB=0
TARGET_EXT4_BLOCKS=0
HAS_DOPAMINE=1
IOS_DEV=""
IOS_MNT=""
WE_MOUNTED=0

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

trap 'fail_help "Unexpected command failure at line ${LINENO}: ${BASH_COMMAND}" "  1. Use a direct USB-A to Lightning cable (avoid USB hubs).\n  2. Unlock your iPhone and tap Trust This Computer.\n  3. Re-run: sudo ./install_android.sh"' ERR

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

[[ "${EUID}" -eq 0 ]] || fail_help "Must run as root." "  Run: sudo ./install_android.sh"

install_pkgs() {
    CURRENT_STEP="Installing Linux system packages"
    info "Installing required system packages for your Linux distro..."
    if command -v apt-get >/dev/null 2>&1; then
        apt-get update -y >/dev/null 2>&1 || true
        for p in curl ca-certificates openssh-client usbmuxd libusbmuxd-tools libimobiledevice-utils adb android-tools-adb e2fsprogs xz-utils python3 openssl usbutils gcc util-linux; do
            DEBIAN_FRONTEND=noninteractive apt-get install -y "$p" >/dev/null 2>&1 || true
        done
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y --skip-broken curl ca-certificates openssh-clients usbmuxd libimobiledevice-utils android-tools e2fsprogs xz python3 openssl usbutils gcc util-linux >/dev/null 2>&1 || true
    elif command -v pacman >/dev/null 2>&1; then
        pacman -Sy --noconfirm --needed curl ca-certificates openssh usbmuxd libimobiledevice android-tools e2fsprogs xz python openssl usbutils gcc util-linux >/dev/null 2>&1 || true
    elif command -v zypper >/dev/null 2>&1; then
        zypper --non-interactive install --no-recommends curl ca-certificates openssh usbmuxd libimobiledevice-tools android-tools e2fsprogs xz python3 openssl usbutils gcc util-linux >/dev/null 2>&1 || true
    elif command -v apk >/dev/null 2>&1; then
        apk add --no-cache bash curl ca-certificates openssh-client usbmuxd libimobiledevice-progs android-tools e2fsprogs e2fsprogs-extra xz python3 openssl usbutils gcc musl-dev util-linux >/dev/null 2>&1 || true
    else
        warn "Unknown package manager; verifying preinstalled tools..."
    fi
    command -v systemctl >/dev/null 2>&1 && systemctl start usbmuxd >/dev/null 2>&1 || true

    local missing=()
    for c in curl ssh iproxy adb e2fsck debugfs xz python3 openssl lsusb losetup; do
        command -v "$c" >/dev/null 2>&1 || missing+=("$c")
    done
    [[ "${#missing[@]}" -eq 0 ]] || fail_help "Missing required Linux tools: ${missing[*]}" \
        "  Install them with your distro package manager (curl, openssh, usbmuxd/libusbmuxd-tools, adb, e2fsprogs, xz, python3, openssl, usbutils, gcc, util-linux)."
    ok "Linux dependencies ready."
}

ask_choices() {
    CURRENT_STEP="User configuration"
    echo -e "\n${BOLD}=== iPhone 7 Plus (iPhone9,4 / iOS 15.8.8) Android 10 Installer ===${NC}"
    echo -e "${YELLOW}WARNING: Tested ONLY on iPhone 7 Plus (iPhone9,4) on iOS 15.8.8.${NC}\n"

    local ans=""
    while true; do
        read -r -p "Enable persistent Android storage on your iPhone? [y/n]: " ans
        case "$ans" in [Yy]*) USE_PERSISTENT=1; break ;; [Nn]*) USE_PERSISTENT=0; break ;; esac
    done

    if [[ "${USE_PERSISTENT}" == "1" ]]; then
        while true; do
            read -r -p "How many GB for Android persistent storage? (4-200, recommended 16 or 32) [32]: " ans
            ans="${ans:-32}"
            if [[ "$ans" =~ ^[0-9]+$ ]] && [[ "$ans" -ge 4 ]] && [[ "$ans" -le 200 ]]; then
                USERDATA_GB="$ans"; break
            fi
            echo "Enter a whole number between 4 and 200."
        done
        TARGET_EXT4_BLOCKS="$(python3 -c 'import sys; g=int(sys.argv[1]); b=min(g*262144-4096,(g*1000000000-1500000000)//4096); print(max((b//1024)*1024,262144))' "${USERDATA_GB}")"
        ok "Persistent storage: ${USERDATA_GB} GB (ext4 target: ${TARGET_EXT4_BLOCKS} 4K blocks)."
    else
        ok "Live Boot (RAM / tmpfs) selected."
    fi

    while true; do
        read -r -p "Is your iPhone ALREADY jailbroken with Dopamine (with OpenSSH installed)? [y/n]: " ans
        case "$ans" in [Yy]*) HAS_DOPAMINE=1; break ;; [Nn]*) HAS_DOPAMINE=0; break ;; esac
    done
}

check_pc_space() {
    CURRENT_STEP="Checking PC disk space"
    mkdir -p "${ASSETS_DIR}"
    local free_gb=$(( $(df -Pk "${SCRIPT_DIR}" | awk 'NR==2 {print $4}') / 1048576 ))
    info "PC free disk space: ${free_gb} GB (need >= 8 GB)."
    [[ "${free_gb}" -ge 8 ]] || fail_help "Only ${free_gb} GB free on PC (need at least 8 GB)." \
        "  Free up at least 8 GB on the drive containing ${SCRIPT_DIR} and re-run."
    TMP_DIR="$(mktemp -d "${SCRIPT_DIR}/tmp_install.XXXXXX")"
    ok "Created temporary workspace: ${TMP_DIR}"
}

get_repo_url() {
    if [[ -n "$2" ]]; then echo "$2"
    elif [[ -n "${RELEASE_BASE_URL}" ]]; then echo "${RELEASE_BASE_URL%/}/$1"
    else echo ""; fi
}

fetch_repo_asset() {
    local name="$1" override="$2" dest="$3"
    if [[ -s "${LOCAL_RELEASE_DIR}/${name}" ]]; then
        info "Using local file: ${LOCAL_RELEASE_DIR}/${name}"
        cp -f "${LOCAL_RELEASE_DIR}/${name}" "${dest}"
        return 0
    fi
    [[ "${DOWNLOAD_ENABLED}" == "1" ]] || fail_help "Downloads are disabled (DOWNLOAD_ENABLED=0) and '${name}' is not in ./release/." \
        "  1. Upload ./release/* to your GitHub Release.\n  2. Set RELEASE_BASE_URL and DOWNLOAD_ENABLED=1 in install_android.sh & boot_android.sh.\n  3. Or keep the files inside ./release/ to install offline."
    local url; url="$(get_repo_url "${name}" "${override}")"
    [[ -n "${url}" ]] || fail_help "No download URL set for '${name}'." "  Set RELEASE_BASE_URL at the top of install_android.sh."
    info "Downloading ${name} from your repo..."
    curl -fL --retry 3 --retry-delay 2 --progress-bar "${url}" -o "${dest}.part" \
        || { rm -f "${dest}.part"; fail_help "Failed to download ${name} from ${url}" "  1. Check internet connection.\n  2. Verify '${name}' is uploaded to your public GitHub Release.\n  3. Check RELEASE_BASE_URL in install_android.sh."; }
    mv -f "${dest}.part" "${dest}"
}

fetch_palera1n_for_non_dopamine() {
    local dest="$1"
    if [[ -s "${LOCAL_RELEASE_DIR}/palera1n" ]]; then
        cp -f "${LOCAL_RELEASE_DIR}/palera1n" "${dest}"; return 0
    fi
    if [[ "${DOWNLOAD_ENABLED}" == "1" && -n "$(get_repo_url "palera1n" "${URL_PALERA1N}")" ]]; then
        if curl -fL --retry 2 --progress-bar "$(get_repo_url "palera1n" "${URL_PALERA1N}")" -o "${dest}.part" 2>/dev/null; then
            mv -f "${dest}.part" "${dest}"; return 0
        fi
        rm -f "${dest}.part"
    fi
    local arch; arch="$(uname -m)"
    local p_url="https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-x86_64"
    [[ "${arch}" == "aarch64" ]] && p_url="https://github.com/palera1n/palera1n/releases/latest/download/palera1n-linux-arm64"
    info "Downloading official palera1n (${arch}) for jailbreaking..."
    curl -fL --retry 3 --progress-bar "${p_url}" -o "${dest}.part" \
        || { rm -f "${dest}.part"; fail_help "Failed to download official palera1n from ${p_url}" "  Check internet connection or install palera1n manually from https://palera.in"; }
    mv -f "${dest}.part" "${dest}"
}

prepare_assets() {
    CURRENT_STEP="Preparing release files"
    local dl="${TMP_DIR}/dl"; mkdir -p "${dl}"

    fetch_repo_asset "nand-touch-wifi.raw.xz" "${URL_NAND_XZ}"          "${dl}/nand-touch-wifi.raw.xz"
    fetch_repo_asset "Android.Image.xz"       "${URL_ANDROID_IMAGE_XZ}" "${dl}/Android.Image.xz"
    fetch_repo_asset "dtbpack.built"          "${URL_DTBPACK}"          "${dl}/dtbpack.built"
    fetch_repo_asset "Pongo-2.6.1.bin"        "${URL_PONGO_261}"        "${dl}/Pongo-2.6.1.bin"
    fetch_repo_asset "pongo-bootr"            "${URL_PONGO_BOOTR}"      "${dl}/pongo-bootr"
    fetch_repo_asset "pongo-linux"            "${URL_PONGO_LINUX}"      "${dl}/pongo-linux"
    if [[ "${HAS_DOPAMINE}" == "0" ]]; then
        fetch_palera1n_for_non_dopamine "${dl}/palera1n"
    else
        fetch_repo_asset "palera1n"           "${URL_PALERA1N}"         "${dl}/palera1n"
    fi
    [[ "${USE_PERSISTENT}" == "1" ]] && fetch_repo_asset "scdata" "${URL_SCDATA}" "${dl}/scdata"

    if [[ -s "${LOCAL_RELEASE_DIR}/SHA256SUMS.txt" ]] || [[ "${DOWNLOAD_ENABLED}" == "1" && -n "$(get_repo_url "SHA256SUMS.txt" "${URL_SHA256SUMS}")" ]]; then
        fetch_repo_asset "SHA256SUMS.txt" "${URL_SHA256SUMS}" "${dl}/SHA256SUMS.txt" || true
        if [[ -s "${dl}/SHA256SUMS.txt" ]]; then
            info "Verifying SHA256 checksums..."
            (
                cd "${dl}"
                for f in nand-touch-wifi.raw.xz Android.Image.xz dtbpack.built Pongo-2.6.1.bin pongo-bootr pongo-linux scdata; do
                    [[ -f "$f" ]] || continue
                    grep -q "  ${f}\$" SHA256SUMS.txt && { grep "  ${f}\$" SHA256SUMS.txt | sha256sum -c - >/dev/null || exit 1; }
                done
            ) || fail_help "SHA256 checksum mismatch on downloaded release files." "  Re-run sudo ./install_android.sh or verify files on your GitHub Release."
            ok "Checksums verified."
        fi
    fi

    xz -dc "${dl}/Android.Image.xz" > "${ASSETS_DIR}/Android.Image"
    cp -f "${dl}/dtbpack.built" "${dl}/palera1n" "${dl}/Pongo-2.6.1.bin" "${dl}/pongo-bootr" "${dl}/pongo-linux" "${ASSETS_DIR}/"
    chmod 0755 "${ASSETS_DIR}/palera1n" "${ASSETS_DIR}/pongo-bootr" "${ASSETS_DIR}/pongo-linux"
    [[ "${USE_PERSISTENT}" == "1" ]] && { cp -f "${dl}/scdata" "${TMP_DIR}/scdata"; chmod 0755 "${TMP_DIR}/scdata"; }

    info "Extracting nand-touch-wifi.raw.xz into temp folder (~15-30s)..."
    xz -dc "${dl}/nand-touch-wifi.raw.xz" > "${TMP_DIR}/nand.work.raw"
    ok "Release files ready."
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
) || fail_help "Could not locate vendor partition in nand image." "  Confirm nand-touch-wifi.raw.xz is intact."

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
    log "scanning $blocks blocks (one-time scan)..."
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
    log "formatting new ext4 ($TARGET_BLOCKS blocks) on $dev"
    mke2fs -F -t ext4 -I 256 -L sc_userdata -q "$dev" "$TARGET_BLOCKS" 2>/dev/kmsg || exit 0
    setprop sc.userdata.fresh 1
else
    e2fsck -p "$dev" > /dev/kmsg 2>&1 || true
fi
mount -t ext4 -o noatime,nosuid,nodev "$dev" /data || exit 0
chmod 0771 /data; chown system:system /data
setprop sc.userdata.mounted 1
log "persistent /data mounted from $dev (hdr=$hdr)"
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
    ok "Patched nand for ${USERDATA_GB} GB persistent storage."
}

guide_jb_and_ssh() {
    CURRENT_STEP="Jailbreak & OpenSSH setup"
    if [[ "${HAS_DOPAMINE}" == "0" ]]; then
        echo -e "\n${BOLD}--- Jailbreaking with palera1n (Rootless) ---${NC}"
        echo "  1. Plug in your iPhone 7 Plus (USB-A to Lightning) and unlock it."
        echo "  2. palera1n will put the phone in Recovery Mode and guide you into DFU."
        read -r -p "Press Enter when ready..."
        command -v systemctl >/dev/null 2>&1 && systemctl stop fwupd >/dev/null 2>&1 || true
        "${ASSETS_DIR}/palera1n" -l || fail_help "palera1n jailbreak failed." \
            "  1. Use a direct USB-A to Lightning cable.\n  2. If stuck in Recovery Mode, run: sudo ${ASSETS_DIR}/palera1n -n\n  3. Re-run sudo ./install_android.sh."

        echo -e "\n${BOLD}--- Install OpenSSH Server on iPhone ---${NC}"
        echo "  1. Wait for iOS to boot, unlock, and open the 'palera1n' loader app."
        echo "  2. Tap 'Sileo' and set your password when prompted."
        echo "  3. Open Sileo -> Search -> install 'OpenSSH Server' (openssh-server)."
        echo "  4. Keep the iPhone unlocked and plugged in."
        read -r -p "Press Enter once OpenSSH Server is installed..."
    else
        echo -e "\n${BOLD}--- Dopamine Checklist ---${NC}"
        echo "  1. Ensure Dopamine jailbreak is active and OpenSSH Server is installed."
        echo "  2. Connect iPhone via USB, unlock it, and tap Trust if prompted."
        read -r -p "Press Enter when ready..."
    fi
}

connect_ssh() {
    CURRENT_STEP="Connecting to iPhone via USB SSH"
    pkill -x iproxy >/dev/null 2>&1 || true
    SSH_SOCK="${TMP_DIR}/ssh.sock"; rm -f "${SSH_SOCK}"
    iproxy "${SSH_PORT_LOCAL}" 22 >/dev/null 2>&1 & IPROXY_PID=$!; sleep 2
    if ! python3 -c "import socket; s=socket.create_connection(('127.0.0.1',${SSH_PORT_LOCAL}),2); s.close()" 2>/dev/null; then
        kill "${IPROXY_PID}" >/dev/null 2>&1 || true
        iproxy "${SSH_PORT_LOCAL}" 44 >/dev/null 2>&1 & IPROXY_PID=$!; sleep 2
        python3 -c "import socket; s=socket.create_connection(('127.0.0.1',${SSH_PORT_LOCAL}),2); s.close()" 2>/dev/null \
            && SSH_PORT_PHONE=44 \
            || fail_help "Could not connect to SSH on iPhone (ports 22 & 44 unreachable)." \
                "  1. Unlock iPhone and tap Trust This Computer.\n  2. Run: sudo systemctl restart usbmuxd\n  3. Confirm jailbreak & OpenSSH Server are running on the iPhone."
    fi
    SSH_BASE=(ssh -C -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15 -o ControlMaster=auto -o "ControlPath=${SSH_SOCK}" -o ControlPersist=30m -p "${SSH_PORT_LOCAL}" root@127.0.0.1)
    info "Enter your iPhone root password once when prompted:"
    "${SSH_BASE[@]}" 'echo SSH_OK' 2>/dev/null | grep -q "SSH_OK" \
        || fail_help "SSH login failed." "  Check your root password (default is often 'alpine' or the password you set in Dopamine/palera1n)."
    ok "Connected to iPhone via USB SSH (port ${SSH_PORT_PHONE})."
}

prep_phone_and_upload() {
    CURRENT_STEP="Checking iPhone storage & APFS volume"
    local req_gb=$((4 + USERDATA_GB + 4))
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
[ -n "$DEV" ] || { echo "VOL_ERR=Android APFS slice not found"; exit 0; }
MNT="$(mount | while read -r dev on mp rest; do [ "$dev" = "$DEV" ] && { echo "$mp"; break; }; done)"
WE_MOUNTED=0
if [ -z "$MNT" ]; then
    MNT="/private/var/mnt/android"; mkdir -p "$MNT"
    mount -t apfs "$DEV" "$MNT" 2>/tmp/sc_m.err || mount_apfs "$DEV" "$MNT" 2>>/tmp/sc_m.err || { echo "VOL_ERR=$(cat /tmp/sc_m.err)"; exit 0; }
    WE_MOUNTED=1
fi
if [ ! -d "$MNT/firmware/multitouch" ] || [ ! -d "$MNT/firmware/wifi" ]; then
    mkdir -p "$MNT/firmware"
    cp -a /usr/share/firmware/. "$MNT/firmware/" 2>/dev/null || cp -R /usr/share/firmware/* "$MNT/firmware/"
    sync
fi
rm -f "$MNT/nand.new" "$MNT/userdata.img.part"
echo "DEV=$DEV"; echo "MNT=$MNT"; echo "WE_MOUNTED=$WE_MOUNTED"
echo "DF_LINE=$(df -k "$MNT" | tail -n 1)"
')"
    grep -q "^VOL_ERR=" <<< "${ios_out}" && fail_help "APFS setup failed: $(sed -n 's/^VOL_ERR=//p' <<< "${ios_out}")" \
        "  Make sure you are on iPhone 7 Plus iOS 15.8.8, logged in as root, and re-run."

    IOS_DEV="$(awk -F= '/^DEV=/{print $2}' <<< "${ios_out}")"
    IOS_MNT="$(awk -F= '/^MNT=/{print $2}' <<< "${ios_out}")"
    WE_MOUNTED="$(awk -F= '/^WE_MOUNTED=/{print $2}' <<< "${ios_out}")"
    local free_gb=$(( $(sed -n 's/^DF_LINE=//p' <<< "${ios_out}" | awk '{print $4}') / 1048576 ))
    info "iPhone free space: ${free_gb} GB (need >= ${req_gb} GB including 4 GB iOS safety buffer)."
    [[ "${free_gb}" -ge "${req_gb}" ]] || fail_help "Not enough free space on iPhone (${free_gb} GB free, need ${req_gb} GB)." \
        "  Free up $((req_gb - free_gb)) GB on iOS, or re-run and pick a smaller persistent size / Live Boot."

    local rpath="export PATH=/var/jb/usr/sbin:/var/jb/sbin:/var/jb/usr/bin:/var/jb/bin:/usr/sbin:/usr/bin:/sbin:/bin"
    CURRENT_STEP="Uploading nand image to iPhone"
    info "Streaming nand to iPhone (~45-90s, keep phone awake)..."
    local lsha lsz rchk rsz rsha
    lsha="$(sha256sum "${TMP_DIR}/nand.work.raw" | awk '{print $1}')"
    lsz="$(stat -c %s "${TMP_DIR}/nand.work.raw")"
    dd if="${TMP_DIR}/nand.work.raw" bs=4M status=progress | "${SSH_BASE[@]}" "${rpath}; cat > \"${IOS_MNT}/nand.new\" && sync"

    rchk="$("${SSH_BASE[@]}" "${rpath}; f=\"${IOS_MNT}/nand.new\"; echo \"LS=\$(ls -ln \"\$f\")\"; command -v sha256sum >/dev/null && echo \"SHA=\$(sha256sum \"\$f\")\" || { command -v shasum >/dev/null && echo \"SHA=\$(shasum -a 256 \"\$f\")\"; } || true")"
    rsz="$(sed -n 's/^LS=//p' <<< "${rchk}" | awk '{print $5}')"
    rsha="$(sed -n 's/^SHA=//p' <<< "${rchk}" | awk '{print $1}')"
    [[ "${lsz}" == "${rsz}" ]] || fail_help "nand size mismatch (${lsz} vs ${rsz})." "  Use a reliable USB-A cable and re-run."
    if [[ -n "${rsha}" && "${lsha}" != "${rsha}" ]]; then
        fail_help "nand SHA256 mismatch." "  USB transfer corrupted; try another USB port and re-run."
    fi
    "${SSH_BASE[@]}" "${rpath}; mv -f \"${IOS_MNT}/nand.new\" \"${IOS_MNT}/nand\" && sync"
    ok "nand verified and installed."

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
        info "Streaming ${USERDATA_GB} GB tagged userdata.img to iPhone..."
        if command -v gcc >/dev/null 2>&1 && gcc -O2 "${TMP_DIR}/gen.c" -o "${TMP_DIR}/gen" 2>/dev/null; then
            "${TMP_DIR}/gen" "${nonce}" "${USERDATA_GB}" | "${SSH_BASE[@]}" "${rpath}; cat > \"${IOS_MNT}/userdata.img.part\" && sync"
        else
            python3 -c 'import struct,sys; n=int(sys.argv[1],16); t=int(sys.argv[2])*262144; o=sys.stdout.buffer; p=bytes(4064)
for i in range(t): o.write(b"SCUDATA1"+struct.pack("<QQQ",n,i,t)+p)' "${nonce}" "${USERDATA_GB}" \
                | "${SSH_BASE[@]}" "${rpath}; cat > \"${IOS_MNT}/userdata.img.part\" && sync"
        fi
        ud_sz="$("${SSH_BASE[@]}" "${rpath}; ls -ln \"${IOS_MNT}/userdata.img.part\"" | awk '{print $5}')"
        [[ "${ud_sz}" == "${exp_b}" ]] || fail_help "userdata.img size mismatch (${ud_sz} vs ${exp_b})." "  Keep phone awake and re-run."
        "${SSH_BASE[@]}" "${rpath}; mv -f \"${IOS_MNT}/userdata.img.part\" \"${IOS_MNT}/userdata.img\" && sync"
        printf 'UD_NONCE=%s\nUD_HDR=\nUD_GB=%s\n' "${nonce}" "${USERDATA_GB}" > "${UD_CONF}"
        ok "Persistent ${USERDATA_GB} GB userdata.img ready."
    else
        "${SSH_BASE[@]}" "${rpath}; rm -f \"${IOS_MNT}/userdata.img\" && sync" >/dev/null 2>&1 || true
        rm -f "${UD_CONF}"
        ok "Live Boot configured."
    fi
    [[ "${WE_MOUNTED}" == "1" ]] && "${SSH_BASE[@]}" "${rpath}; umount \"${IOS_MNT}\" && rmdir \"${IOS_MNT}\"" >/dev/null 2>&1 || true
}

install_pkgs
ask_choices
check_pc_space
prepare_assets
patch_nand_persistent
guide_jb_and_ssh
connect_ssh
prep_phone_and_upload

echo -e "\n${GREEN}${BOLD}=== INSTALLATION COMPLETE ===${NC}"
echo "  Android was NOT booted automatically."
echo -e "  Run ${BOLD}sudo ./boot_android.sh${NC} whenever you want to boot Android."
echo "  Return to iOS 15.8.8 anytime: hold Side + Volume Down for 10 seconds."
echo "  Support / Telegram: https://t.me/xyy155"
