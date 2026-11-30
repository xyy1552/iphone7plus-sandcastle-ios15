# Android 10 (Sandcastle) for iPhone 7 Plus (`iPhone9,4`) on iOS 15.8.8

Automated Linux installer and tethered booter for running **Android 10 (Project Sandcastle)** alongside **iOS 15.8.8** on an **iPhone 7 Plus (`iPhone9,4` / `D111AP` / Apple A10 `T8010`)**, with native **Touch**, native **Wi-Fi**, and optional **custom-size persistent `/data` storage** (or **Live Boot** in RAM).

> **Compatibility Warning**
> Tested **ONLY on iPhone 7 Plus (`iPhone9,4`) running iOS 15.8.8**. It may **not** work on other devices or iOS versions. Back up your iPhone before starting.

---

## What Works & What Does Not

| Feature | Status | Notes |
| :--- | :--- | :--- |
| **Display** | Working | Software rendering (`SwiftShader`) |
| **Touchscreen** | Working | Native at boot (pre-patched in `nand`) |
| **Wi-Fi (`BCM4355/10`)** | Working | Native at boot using your iPhone's iOS 15.8.8 firmware |
| **Persistent `/data` Storage** | Working (Optional) | Custom GB size via `scdata` + `dm-linear` (zero APFS writes) |
| **Live Boot (RAM / `tmpfs`)** | Working (Optional) | No `userdata.img`; resets on reboot |
| **USB ADB (`adb root`)** | Working | Available once Android boots |
| **iOS 15.8.8 Dual-Boot** | Working | Hold **Side + Volume Down for 10s** to return to iOS anytime |
| **GPU / Audio / Camera / Bluetooth / Cellular / Home Button** | Not supported | No Linux/Android drivers in Sandcastle kernel (use Android on-screen navigation) |

---

## Requirements

* **Device:** iPhone 7 Plus (`iPhone9,4`) on **iOS 15.8.8**
* **PC:** Linux (`x86_64`) — auto-installs system packages on Ubuntu/Debian, Fedora, Arch, openSUSE, and Alpine
* **Cable:** Direct **USB-A to Lightning** cable (avoid USB-C adapters and USB hubs)
* **PC Free Space:** At least **8 GB** free
* **iPhone Free Space:** **8 GB+** for Live Boot, or **`USERDATA_GB + 8 GB`** for Persistent Storage (e.g. **40 GB** free for 32 GB persistent storage)
* **Jailbreak:** Already jailbroken with **Dopamine** (+ OpenSSH Server), **or** unjailbroken (installer downloads/runs **palera1n** and guides you to install OpenSSH Server)

---

## Quick Setup (1 Command)

Replace `YOUR-REPO` with your GitHub repository name:

```bash
mkdir -p ~/iphone7plus-sandcastle-ios15 && cd ~/iphone7plus-sandcastle-ios15 && curl -fsSL https://raw.githubusercontent.com/xyy1552/YOUR-REPO/main/install_android.sh -o install_android.sh && curl -fsSL https://raw.githubusercontent.com/xyy1552/YOUR-REPO/main/boot_android.sh -o boot_android.sh && chmod +x install_android.sh boot_android.sh
```

---

## How to Install & Boot

1. Plug your unlocked iPhone 7 Plus into your Linux PC and run:
```bash
sudo ./install_android.sh
```
2. Follow the prompts (Persistent Storage GB or Live Boot, Dopamine or palera1n, iPhone root password). The installer does **not** boot Android automatically when finished.
3. Whenever you want to boot Android, run:
```bash
sudo ./boot_android.sh
```
   * **First persistent boot only:** Wait **2–4 minutes** while `scdata` scans storage (`scan 0% ... 99%`). Do **not** unplug during the scan; all future boots skip scanning automatically.
   * **Return to iOS 15.8.8:** Hold **Side (Power) + Volume Down for 10 seconds**.

---

## Release Files (Hosted Only on This Repo)

All Android/Sandcastle/PongoOS/scdata assets are downloaded strictly from this repository's GitHub Releases. The only external downloads are Linux system packages (`apt`/`dnf`/`pacman`/`zypper`/`apk`) and official `palera1n` if your iPhone is not Dopamine jailbroken.

* `nand-touch-wifi.raw.xz` — Android 10 `nand` patched for Touch & Wi-Fi only (persistent storage is patched locally on the user's PC if chosen)
* `Android.Image.xz` — Sandcastle Linux `5.4.14-crlm` ARM64 kernel
* `dtbpack.built` — iPhone 7 Plus (`D111AP`) device tree pack
* `Pongo-2.6.1.bin`, `pongo-bootr`, `pongo-linux`, `palera1n` — checkm8/PongoOS boot chain
* `scdata` — ARM64 block-verified persistent `/data` extent mapper
* `SHA256SUMS.txt` — Checksums for download verification

---

## Credits

* **Project Sandcastle (Corellium)** — Android 10 port, Linux 5.4 kernel, and base `nand` image.
* **iDroidik (`Aisamo-fi`)** — `scdata` persistent `/data` mapper, `pongo-bootr`, and `pongo-linux`.
* **PongoOS, checkra1n, and palera1n Teams** — checkm8 exploit, PongoOS, and rootless iOS 15 jailbreak.

---

## Contact & Support

Having issues or need help? Contact me on Telegram: **https://t.me/xyy155**
