# Android 10 (Sandcastle) for iPhone 7 Plus (`iPhone9,4`) on iOS 15.8.8

Automated Linux installer and tethered booter for running **Android 10 (Project Sandcastle)** alongside **iOS 15.8.8** on an **iPhone 7 Plus (`iPhone9,4` / `D111AP` / Apple A10 `T8010`)**, with native **Touch**, native **Wi-Fi**, and optional **persistent `/data` storage (4 GB / 8 GB / 16 GB / 32 GB / 64 GB)** or **Live Boot** in RAM.

> **Compatibility Warning & Disclaimer**
> * Tested **ONLY on iPhone 7 Plus (`iPhone9,4`) running iOS 15.8.8**. It may **not** work on other iPhone models, iPads, or other iOS versions.
> * **Linux only — there is no support for Windows for now.**
> * **Use entirely at your own risk.** I am **not responsible** for any damage, broken or bricked devices, CPU/hardware damage, data loss, or anything else that happens to your iPhone or PC. Always back up your iPhone before starting.

---

## Disclaimer

This project is provided **"as is"** without warranty of any kind. By downloading, running, or modifying these scripts or release files, you agree that **you are solely responsible** for any outcome. I (`@Xyy155`) am **not responsible or liable** for:

* Bricked, bootlooped, or permanently broken devices
* Hardware or **CPU / overheating / battery / NAND damage**
* Data loss, corrupted iOS partitions, or forced iTunes/Finder restores
* Any damage to your Linux PC or connected hardware
* Voided warranties or any other direct or indirect issues

---

## What Works & What Does Not

| Feature | Status | Notes |
| :--- | :--- | :--- |
| **Display & Framebuffer** | Working | Software rendering (`SwiftShader`) |
| **Touchscreen** | Working | Native at boot (pre-patched in `nand`) |
| **Wi-Fi (`BCM4355/10`)** | Working | Native at boot using your iPhone's iOS 15.8.8 firmware |
| **Persistent `/data` Storage** | Working (Optional) | Choose from `4 GB`, `8 GB`, `16 GB`, `32 GB`, or `64 GB` based on your iPhone's free space |
| **Live Boot (RAM / `tmpfs`)** | Working (Optional) | No `userdata.img` created; resets on reboot |
| **USB ADB (`adb root`)** | Working | Available once Android boots |
| **iOS 15.8.8 Dual-Boot** | Working | Hold **Side + Volume Down for 10s** to return to iOS anytime |
| **GPU / 3D Acceleration** | Not supported | No Linux/Android driver for Apple A10 PowerVR GPU |
| **Audio / Camera / Bluetooth / Cellular** | Not supported | No Linux/Android drivers in Sandcastle kernel |
| **Physical Home Button** | Not supported | Use Android's on-screen 3-button bar or gesture navigation |

---

## Requirements

* **Device:** iPhone 7 Plus (`iPhone9,4`) on **iOS 15.8.8**
* **PC:** Linux (`x86_64`) — **no support for Windows for now**. The installer automatically installs all required packages (`curl`, `unzip`, `openssh`, `usbmuxd`, `iproxy`, `adb`, `e2fsprogs`, `xz`, `python3`, `openssl`, `usbutils`, `gcc`) on **Ubuntu/Debian**, **Fedora**, **Arch**, **openSUSE**, and **Alpine**
* **Cable:** Direct **USB-A to Lightning** cable (avoid USB-C adapters and USB hubs)
* **PC Free Space:** At least **8 GB** free
* **iPhone Free Space:**
  * **Live Boot:** At least **8 GB** free
  * **Persistent Storage:** `Size + 8 GB` free (the installer checks your iPhone's free space first and only offers sizes that fit safely: `4 GB`, `8 GB`, `16 GB`, `32 GB`, or `64 GB`)
* **Jailbreak:** Already jailbroken with **Dopamine** (+ OpenSSH Server), **or** unjailbroken (the installer downloads official **palera1n** and guides you to jailbreak and install OpenSSH Server)

---

## Quick Setup (1 Command)

Create the project folder and download both scripts directly from this repository:

```bash
mkdir -p ~/iphone7plus-sandcastle-ios15 && cd ~/iphone7plus-sandcastle-ios15 && curl -fsSL [https://raw.githubusercontent.com/xyy1552/iphone7plus-sandcastle-ios15/main/install_android.sh](https://raw.githubusercontent.com/xyy1552/iphone7plus-sandcastle-ios15/main/install_android.sh) -o install_android.sh && curl -fsSL [https://raw.githubusercontent.com/xyy1552/iphone7plus-sandcastle-ios15/main/boot_android.sh](https://raw.githubusercontent.com/xyy1552/iphone7plus-sandcastle-ios15/main/boot_android.sh) -o boot_android.sh && chmod +x install_android.sh boot_android.sh
```

---

## How to Install

1. Plug your iPhone 7 Plus into your Linux PC using a **USB-A to Lightning** cable and unlock it.
2. Run the installer:

```bash
sudo ./install_android.sh
```

3. Follow the prompts:
   * Installs all required Linux packages automatically (`curl`, `unzip`, `usbmuxd`, `iproxy`, `adb`, `e2fsprogs`, `xz`, `python3`, etc.).
   * Choose whether your iPhone is already jailbroken with **Dopamine** or needs **palera1n** + OpenSSH setup.
   * Enter your iPhone `root` SSH password once when prompted.
   * The installer checks your iPhone's free space, lets you choose **Live Boot** or **Persistent Storage** (offering only sizes from `4 / 8 / 16 / 32 / 64 GB` that fit safely), downloads [`images.zip`](https://github.com/xyy1552/iphone7plus-sandcastle-ios15/releases/download/images/images.zip), verifies `SHA256SUMS.txt`, installs executables (`palera1n`, `pongo-bootr`, `pongo-linux`) into `/bin`, patches `nand` locally if persistent storage was chosen, and uploads everything to your iPhone.
   * At the end, choose whether to also install `boot_android` into `/bin` so you can run `sudo boot_android` from any folder.

`install_android.sh` does **not** boot Android automatically when finished.

---

## How to Boot Android

If you installed the boot script to `/bin`:

```bash
sudo boot_android
```

Or from the project folder:

```bash
sudo ./boot_android.sh
```

* `boot_android.sh` verifies that `palera1n`, `pongo-bootr`, and `pongo-linux` exist in `/bin` (if not, it tells you to run `install_android.sh` first).
* **First persistent boot only:** Wait **2–4 minutes** while `scdata` scans storage (`scan 0% ... 99%`). Do **not** unplug or reboot during the scan; all future boots skip scanning automatically.
* **Return to iOS 15.8.8 anytime:** Hold **Side (Power) + Volume Down for 10 seconds**.

---

## How to Uninstall

Download and run the uninstaller in one command to remove the `Android` APFS volume from your iPhone (reclaiming all storage without touching iOS) and/or remove installed files from your Linux PC:

```bash
curl -fsSL [https://raw.githubusercontent.com/xyy1552/iphone7plus-sandcastle-ios15/main/uninstall_android.sh](https://raw.githubusercontent.com/xyy1552/iphone7plus-sandcastle-ios15/main/uninstall_android.sh) -o uninstall_android.sh && chmod +x uninstall_android.sh && sudo ./uninstall_android.sh
```

---

## Release Archive (`images.zip`)

All Android/Sandcastle/PongoOS/scdata files are downloaded exclusively from this repository's release ([`images.zip`](https://github.com/xyy1552/iphone7plus-sandcastle-ios15/releases/download/images/images.zip)). The only external downloads are Linux system packages (`apt`/`dnf`/`pacman`/`zypper`/`apk`) and official `palera1n` if your iPhone is not Dopamine jailbroken.

Contents of `images.zip`:
* `nand-touch-wifi.raw.xz` — Android 10 `nand` pre-patched for native Touch & Wi-Fi (persistent storage is patched locally on your PC if chosen)
* `Android.Image.xz` — Project Sandcastle Linux `5.4.14-crlm` ARM64 kernel
* `dtbpack.built` — iPhone 7 Plus (`D111AP`) device tree pack
* `Pongo-2.6.1.bin`, `pongo-bootr`, `pongo-linux`, `palera1n` — checkm8/PongoOS boot chain
* `scdata` — ARM64 block-verified persistent `/data` extent mapper
* `SHA256SUMS.txt` — SHA256 integrity checksums

---

## Credits

* **Project Sandcastle:** [@corellium](https://github.com/corellium) / [projectsandcastle](https://github.com/corellium/projectsandcastle) & [linux-sandcastle](https://github.com/corellium/linux-sandcastle)
* **iDroidik (`scdata`, `pongo-bootr`, `pongo-linux`):** [@Aisamo-fi](https://github.com/Aisamo-fi) / [iDroidik](https://github.com/Aisamo-fi/iDroidik)
* **PongoOS:** [@checkra1n](https://github.com/checkra1n) / [PongoOS](https://github.com/checkra1n/PongoOS)
* **palera1n:** [@palera1n](https://github.com/palera1n) / [palera1n](https://github.com/palera1n/palera1n)

---

## Contact & Support

Having issues or need help? Contact me on Telegram: [@Xyy155](https://t.me/Xyy155)
