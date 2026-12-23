# TWRP 3.7.0_11-0 for Huawei MatePad 11 (DBY-W09)

Device tree, source patches, ramdisk overlay, and repacking script to build a fully functional **TWRP 3.7.0_11-0** recovery for the **Huawei MatePad 11 (2021, `dby_w09`)** — Qualcomm SM8250 (`kona`), `1600×2560` 120Hz Video Mode panel.

> **Tested on:** **HarmonyOS 4.2 (China / CN variant)**, unlocked bootloader, custom kernel from [`Faxcon/dby-w09-4.0`](https://github.com/Faxcon/dby-w09-4.0) (built from the `recovery-permissive` branch for `recovery`, and the clean `harmonyos-stock` branch for `boot`).
>
> **Important:** Stock HarmonyOS 4 uses Android 11 (SDK 30, `RP1A.200720.011`) as its base. This repository is structured so both human developers and AI coding agents can reproduce a working build end-to-end.

---

## Verified Feature Matrix (`v29` + kernel `v9`)

| Feature | Status | Notes |
| :--- | :---: | :--- |
| Full-screen `1600×2560` GUI | Working | The kernel splits the screen over two planes (see below) |
| Backlight brightness control | Working | `/sys/class/backlight/panel0-backlight/brightness` (max hardware `3932`, default `2000`/`2500`) |
| Touch input | Working | `aptouch_daemon` + auto-restart watchdog in `dby_twrp_usb.sh` (active across all USB modes) |
| ADB (`recovery`) | Working | Managed by `init` (PID 1) with `0x18` property fix + cable replug watchdog |
| Simultaneous MTP + ADB | Working | `18d1:4ee2` (`ffs.mtp` + `ffs.adb`), Enable/Disable MTP toggle verified |
| `adb sideload` | Working | Clean `minadbd` handoff (`adb devices` reports `sideload`) |
| USB-OTG | Working | `auto /dev/block/sdg1 /dev/block/sdg` (FAT32 & exFAT 1.3.0; NTFS disabled in kernel) |
| Backup / Restore listing | Working | Verified backing up partitions to USB-OTG and listing backups in Restore |
| Dynamic `super` partitions | Working | `system`, `vendor`, `odm`, `hw_product`, `cust` mounted as `erofs` |
| `Reboot → System` & `adb reboot` | Working | Requires the `kona.c` Clang UB fix in [`Faxcon/dby-w09-4.0`](https://github.com/Faxcon/dby-w09-4.0) |
| `Reboot → Recovery` & `adb reboot recovery` | Working | Requires AOSP v2 `/etc/recovery.fstab` + TWRP v2 `/etc/twrp.fstab` split |
| `Reboot → Fastboot` & `adb reboot fastboot` | Working | True **FastbootD** (`18d1:4ee0`, `is-userspace: yes`, all 5 logical partitions visible) |
| `Reboot → Bootloader` & `Power off` | Working | Verified |
| `pstore` / `ramoops` logs | Working | `/sys/fs/pstore/console-ramoops-0` & `pmsg-ramoops-0` (`ramoops@b0500000`, 2 MB) |

### Known Limitations
- **Stock HarmonyOS `/data` decryption is NOT supported.** Internal storage appears encrypted while stock HarmonyOS 4 is installed. Use USB-OTG (or MicroSD) for backups/flashing.
- **Physical MicroSD (`/external_sd`):** Configured in `twrp.fstab` as `/dev/block/mmcblk1p1`, not yet verified with a physical card inserted.
- **Restore write test:** Backups list properly in Restore; a full partition write-back test is optional/pending.
- **SELinux:** Recovery runs permissive (`recovery-permissive` branch of the kernel fork + `CheckMacPerms` bypass in `init`).
- **FastbootD UI:** TWRP renders its own `"Entered Fastboot mode..."` screen instead of the stock orange/red FastbootD screen.

---

## Huawei Split Recovery Architecture (Critical!)

Unlike standard Android devices where kernel, DTB, and ramdisk share a single `recovery` image, the MatePad 11 splits recovery into **4 separate partitions**:

| Partition | Block Device | Size | Boot Header | Contents |
| :--- | :--- | ---: | :--- | :--- |
| `recovery` | `sda19` | 96 MB | `v2` (`pagesize=4096`) | Kernel (`Image.gz`) + `recovery_dtbo` (24 MB) + `ramoops`-patched DTB + 508 KB stub ramdisk |
| `recovery_ramdisk` | `sda20` | **32 MB** | **`v0` (`pagesize=2048`, `kernel_size=0`)** | **Actual TWRP rootfs** (`/system/bin/recovery`, `init`, `twres`, `adbd`, `fastbootd`, scripts) |
| `recovery_vendor` | `sda21` | 24 MB | Vendor image | `/vendor/bin/aptouch_daemon`, `/vendor/etc/init/init.recovery.huawei.rc`, etc. |
| `recovery_vbmeta` | `sda24` | 1 MB | AVB metadata | Verification metadata |

> **Why `mka recoveryimage` fails to flash:**
> A normal TWRP `recovery.img` (~57 MB, kernel + DTB + ramdisk combined) exceeds the 32 MB `recovery_ramdisk` partition (`Error flashing partition : Volume Full`). You must repack **only the ramdisk** as header `v0` with a 0-byte `--kernel` using [`scripts/repack_recovery_ramdisk.sh`](scripts/repack_recovery_ramdisk.sh).

---

## Repository Structure

```text
twrp_device_huawei_dby_w09/
├── AndroidProducts.mk
├── BoardConfig.mk
├── device.mk
├── twrp_dby_w09.mk
├── recovery.fstab                          # AOSP v2 format (used by init, libbootloader_message, fastbootd)
├── twrp.fstab                              # TWRP v2 format (used by TWRP GUI/PartitionManager)
├── patches/
│   ├── bootable_recovery/
│   │   ├── 0002-fscrypt-refuse-key-upgrade-overwrite.patch
│   │   └── 0003-fscrypt-leave-rom-keys-and-storage-alone.patch
│   ├── system_core/
│   │   ├── 0001-init-checkmacperms-bypass.patch
│   │   └── 0002-init-reboot-normalize-shell.patch
│   └── system_hwservicemanager/
│       └── 0001-allow-all-in-recovery.patch
├── ramdisk_overlay/
│   ├── init.recovery.qcom.rc
│   ├── init.recovery.service.rc
│   ├── init.recovery.usb.rc
│   ├── prop_additions.txt
│   ├── sbin/dby_twrp_usb.sh
│   └── system/etc/
│       ├── init/hw/init.rc
│       ├── recovery.fstab
│       └── twrp.fstab
└── scripts/
    └── repack_recovery_ramdisk.sh
```

No proprietary dumps, stock images, or prebuilt binaries are tracked in this repository.

---

## What Every Patch Fixes (and Why It Is Required)

### 1. Screen: fixed in the kernel, no TWRP patch
- **Symptom with an older kernel:** Only the top ~100–150 rows of TWRP render; the rest of the screen stays solid dark navy blue.
- **Root cause:** The `1600×2560` 120Hz Video Mode panel requires a **584.8 MHz** pixel clock, while one SDE plane can do at most **460 MHz**.
- **Fix:** The recovery kernel (`recovery-permissive-split` branch, `drm/msm/sde: split the screen for legacy clients`) shows the frame of a legacy KMS client on two planes, 800 px each. The former `minuitwrp` patch is gone, so this TWRP needs that kernel.

### 2. `patches/system_core/0001-init-checkmacperms-bypass.patch`
- **Symptom without patch:** Property writes fail with `PROP_ERROR_PERMISSION_DENIED (0x18)` (`ro.twrp.boot`, `ro.twrp.version`, `sys.powerctl`, etc.).
- **Fix:** Bypasses `selinux_check_access()` inside `CheckMacPerms()` in `system/core/init/property_service.cpp` for recovery `init`.

### 3. `patches/system_core/0002-init-reboot-normalize-shell.patch`
- **Fix:** Normalizes `reboot,shell` (sent by bare `adb reboot`) and `reboot,system` to `reboot_target = ""` in `system/core/init/reboot.cpp`, ensuring `adb reboot`, `adb reboot system`, and GUI `Reboot → System` all follow the exact same `PON_POWER_OFF_HARD_RESET` path in `msm-poweroff.c`.

### 4. Kernel Fixes (in [`Faxcon/dby-w09-4.0`](https://github.com/Faxcon/dby-w09-4.0))
- **`harmonyos-stock` branch (for HarmonyOS `boot`):**
  - `Kconfig` CRLF → LF conversion
  - Python 3 `gcc-wrapper.py`, `dtbs` rule without `lcd_kit`, `qcacld`/`cam_utils` absolute include paths, `kona-qrd.dtsi` duplicate label fix
  - `ramoops@b0500000` (2 MB) reserved-memory node in `kona.dtsi`
  - **Critical `techpack/audio/asoc/kona.c` (`msm_aux_codec_init`) fix:** Moves `pdata = snd_soc_card_get_drvdata(component->card);` before `if (pdata->wcd_disabled)`. Without this, Clang 21.1.8 treats the uninitialized dereference as UB and optimizes the entire function down to a single `ret` instruction — returning a random 32-bit heap pointer fragment (e.g. `0xb968eb40` / `-1184309184`) which causes `wcd938x-codec` / `snd_soc_register_card` failure, 4× `audioserver` crashes, and a HarmonyOS boot freeze on reboot from TWRP.
- **`recovery-permissive` branch (for TWRP `recovery` kernel only):**
  - The fixes above + 1 commit (`security/selinux/avc.c`: temporary permissive return in `avc_denied()`).

### 5. `/data` decryption: does not work, and TWRP cannot fix it
Keymaster runs in this TWRP and has the right versions, but rejects the ROM's keys (`INVALID_KEY_BLOB`, -33). Keys are bound to the root of trust, which the bootloader sends to the TEE: the hash of the key that signed the vbmeta partition of this boot. Huawei uses different keys for `vbmeta` (Android) and `recovery_vbmeta` (recovery). A key attestation made in recovery shows the one of `recovery_vbmeta`. So in recovery mode the TEE does not open keys made by Android, whatever the recovery is.

What this branch has solved, should another way to boot TWRP turn up:
- `sbin/dby_prepdecrypt.sh` gives keymaster the ROM's Android version and patch levels. Nothing maps `super` before TWRP starts, and TWRP waits for keymaster, so the script maps `system` and `vendor` with `lptools_static` and unmaps them again.
- `patches/system_hwservicemanager/0001`: Huawei's recovery policy does not let anyone register keymaster 4.0. `hwservicemanager` makes that check itself, so a permissive kernel does not help.
- `patches/bootable_recovery/0002` and `0003`: TWRP only reads the ROM's keys. It never upgrades, creates, renames or deletes one, and does not change modes or SELinux labels in the user storage.
- The recovery images carry the same OS version and patch level as the ROM's `boot` image (`12.1.0`, `2022-09`).
- `scripts/stage_crypto_blobs.sh` copies the closed files from an extracted stock `vendor`. They are not part of this repository.

### 6. Ramdisk Overlay (`ramdisk_overlay/`)
- **`system/etc/recovery.fstab` vs `system/etc/twrp.fstab` split:**
  - `libbootloader_message` (`init` and `recovery`) and `fastbootd` call `ReadDefaultFstab()`, which reads `/etc/recovery.fstab` in **AOSP v2 format**. Keeping TWRP v2 format there broke `/misc` BCB writes (`reboot recovery`, `reboot fastboot`) and prevented `fastbootd` from seeing logical partitions.
  - Moving TWRP's format to `/etc/twrp.fstab` lets TWRP load it first (`twrp.cpp`), while `init` and `fastbootd` get a valid AOSP v2 `/etc/recovery.fstab`.
  - `/usb_otg` uses `auto /dev/block/sdg1 /dev/block/sdg` (fixing Huawei's stale `/dev/block/sdd1`, which is actually internal UFS partition `ALIGN_TO_128K_1`).
- **`sbin/dby_twrp_usb.sh`:**
  - Preserves `--fastboot`, `--sideload`, `--wipe_data`, `--wipe_cache`, `--update_package`, and `--nandroid` in `/dev/block/by-name/misc`; only clears bare `boot-recovery`.
  - Starts `/system/bin/recovery`, waits `4s` for DRM panel wake, restarts `/vendor/bin/aptouch_daemon </dev/null`.
  - Uses `init`-managed `adbd` (`ctl.start adbd` / `ctl.stop adbd`) so `adb sideload` (`minadbd`) and `fastbootd` can cleanly claim USB FunctionFS endpoints.
  - Watchdog loop (every 5s): restarts `aptouch_daemon` with a 15s SPI-init cooldown across **all** USB modes (fixing intermittent boot exit races), and rebinds `ffs.adb` on unplug/replug when not in `fastboot`, `sideload`, `mtp`, or `mtp,adb` mode.
- **`system/etc/init/hw/init.rc` & `init.recovery.qcom.rc`:**
  - Sets up `/config/usb_gadget/g1/functions/ffs.mtp` and mounts `/dev/usb-ffs/mtp` (`uid=1024,gid=1024,no_disconnect=1`).
  - Adds clean `UDC "none"` + `rm f1/f2` transitions for `none`, `adb`, `sideload`, `fastboot` (`0x18D1:0x4EE0`), `mtp,adb` (`0x18D1:0x4EE2`), and `mtp` (`0x18D1:0x4EE1`).
  - Scopes `init.recovery.qcom.rc`'s `on property:sys.usb.ffs.ready=1` trigger with `&& property:sys.usb.config=adb` so `fastbootd` is never overwritten by `ffs.adb`.
- **`prop_additions.txt`:** Adds `ro.fastbootd.available=true` (required so `adb reboot fastboot` enters FastbootD instead of falling back to bootloader), `ro.minui.pixel_format=RGBA_8888`, and `ro.adb.secure=0`.

---

## Step-by-Step Build Instructions

### Prerequisites
- Linux x86_64 host with Android build dependencies, `mkbootimg`, `cpio`, `gzip`, `clang`, `aarch64-linux-gnu-ld` (GNU binutils), and `repo`.
- ~50–60 GB free disk space for the minimal `twrp-11` tree + `out/`.
- Extracted stock images from **your own** MatePad 11 (`DBY-W09`):
  - `recovery.img` (to extract stock `recovery_dtbo`, `dtb`, and 508 KB stub `ramdisk`)
  - `boot.img` (if also rebuilding your HarmonyOS `boot` kernel)

### 1. Sync Minimal TWRP 11 Source
```bash
mkdir -p ~/twrp && cd ~/twrp
repo init --depth=1 -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-11
repo sync -c -j$(nproc) --no-clone-bundle --no-tags
```

Exact upstream commits verified for this port:
- `bootable/recovery` (`TeamWin/android_bootable_recovery`, `twrp-11`): `8bd4820`
- `system/core` (`TeamWin/android_system_core`, `android-11`): `f1ad940`

### 2. Clone This Device Tree & Apply Source Patches
```bash
git clone https://github.com/Faxcon/twrp_device_huawei_dby_w09.git device/huawei/dby_w09

git -C bootable/recovery apply "$PWD"/device/huawei/dby_w09/patches/bootable_recovery/*.patch
git -C system/hwservicemanager apply "$PWD/device/huawei/dby_w09/patches/system_hwservicemanager/0001-allow-all-in-recovery.patch"
git -C system/core apply "$PWD/device/huawei/dby_w09/patches/system_core/0001-init-checkmacperms-bypass.patch"
git -C system/core apply "$PWD/device/huawei/dby_w09/patches/system_core/0002-init-reboot-normalize-shell.patch"
```

### 3. Build the Recovery Kernel (`recovery` partition, `sda19`)
Clone the kernel fork on the **`recovery-permissive-split`** branch (use **`harmonyos-stock`** if building a normal HarmonyOS `boot` kernel without the temporary `avc.c` bypass):

```bash
git clone -b recovery-permissive-split https://github.com/Faxcon/dby-w09-4.0.git ~/dby-w09-4.0
cd ~/dby-w09-4.0

export ARCH=arm64
export LLVM=1
export CROSS_COMPILE=aarch64-linux-gnu-
export HOSTCC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export HOSTCFLAGS=-fcommon
export KCFLAGS="-Wno-error -fno-builtin-wcslen"

# Place your working .config at out/.config (enable CONFIG_PSTORE_PMSG=y,
# CONFIG_EROFS_FS=y, CONFIG_USB_CONFIGFS_F_MTP=y; keep CONFIG_FRAMEBUFFER_CONSOLE
# and CONFIG_VT_HW_CONSOLE_BINDING DISABLED to avoid console_sem/thp_bus_lock deadlocks)
make LD="aarch64-linux-gnu-ld --noinhibit-exec" -j$(nproc) O=out CC=clang Image dtbs
gzip -9 -c out/arch/arm64/boot/Image > ~/dby_Image_rec.gz
```

Repack `recovery` (`sda19`) as header **v2** using your device's stock `ramdisk`, `recovery_dtbo`, and `ramoops`-patched combined DTB (adding `ramoops@b0500000` reserved-memory node):
```bash
mkbootimg \
    --kernel ~/dby_Image_rec.gz \
    --ramdisk /path/to/stock_recovery/ramdisk \
    --recovery_dtbo /path/to/stock_recovery/recovery_dtbo \
    --dtb /path/to/rec_combined_ramoops.dtb \
    --base 0x00000000 --kernel_offset 0x00008000 --ramdisk_offset 0x02000000 \
    --tags_offset 0x00000100 --dtb_offset 0x01f00000 \
    --pagesize 4096 --header_version 2 \
    --os_version 11.0.0 --os_patch_level 2020-11 \
    --cmdline "earlycon=msm_geni_serial,0xa90000 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 androidboot.usbcontroller=a600000.dwc3 swiotlb=2048 loop.max_part=7 cgroup.memory=nokmem,nosocket reboot=panic_warm unmovable_isolate1=2:256M,3:312M,4:348M buildvariant=user" \
    -o dby_custom_rec_kernel.img
```

> **Note:** Provide `Image.gz` and `dtb.img` / `dtb.dtb` in `device/huawei/dby_w09/prebuilt/` before running the TWRP build (required by `BoardConfig.mk`).

### 4. Build TWRP Components
```bash
cd ~/twrp
export ALLOW_MISSING_DEPENDENCIES=true
source build/envsetup.sh
lunch twrp_dby_w09-eng
mka -j$(nproc) recoveryimage init_second_stage.recovery libminuitwrp libtwrpfscrypt hwservicemanager lptools_static
```

### 5. Stage, Apply Overlay & Repack `recovery_ramdisk` (`sda20`)
```bash
cp -a out/target/product/dby_w09/recovery/root ~/twrp_rd_stage

# CRITICAL: mka libminuitwrp outputs to system/lib64/, NOT recovery/root/system/lib64/
cp out/target/product/dby_w09/system/lib64/{libminuitwrp,libtwrpfscrypt}.so ~/twrp_rd_stage/system/lib64/
cp out/target/product/dby_w09/system/bin/{hwservicemanager,lptools_static} ~/twrp_rd_stage/system/bin/
cp out/target/product/dby_w09/recovery/root/system/bin/init ~/twrp_rd_stage/system/bin/init

# Apply ramdisk overlay
cp -a device/huawei/dby_w09/ramdisk_overlay/* ~/twrp_rd_stage/
rm -f ~/twrp_rd_stage/prop_additions.txt
chmod 755 ~/twrp_rd_stage/sbin/dby_*.sh
rm -f ~/twrp_rd_stage/Image.gz ~/twrp_rd_stage/adb_keys   # unused kernel copy, personal adb key

# Closed files for /data decryption, from your own extracted stock vendor partition
bash device/huawei/dby_w09/scripts/stage_crypto_blobs.sh <extracted vendor> ~/twrp_rd_stage

# Ensure required properties exist in prop.default and default.prop
for f in ~/twrp_rd_stage/prop.default ~/twrp_rd_stage/default.prop; do
    sed -i 's/^ro.minui.pixel_format=.*/ro.minui.pixel_format=RGBA_8888/' "$f"
    grep -q '^ro.fastbootd.available=' "$f" || echo 'ro.fastbootd.available=true' >> "$f"
    grep -q '^ro.adb.secure=' "$f" || echo 'ro.adb.secure=0' >> "$f"
done

# Repack as header v0 (must stay <= 32 MB)
export PATH="$PWD/out/host/linux-x86/bin:$PATH"   # mkbootfs, mkbootimg
bash device/huawei/dby_w09/scripts/repack_recovery_ramdisk.sh ~/twrp_rd_stage dby_twrp_recovery_ramdisk.img

# Wrong modes or a missing program only show on the tablet, as a kernel panic or a black screen
python3 device/huawei/dby_w09/scripts/check_ramdisk.py dby_twrp_recovery_ramdisk.img
```

### 6. Flash to Device
> Always back up your stock `boot`, `recovery`, `recovery_ramdisk`, `recovery_vendor`, and `recovery_vbmeta` before flashing. `fastboot boot` is **not** supported by the DBY-W09 bootloader.

```bash
fastboot flash recovery dby_custom_rec_kernel.img
fastboot flash recovery_ramdisk dby_twrp_recovery_ramdisk.img
fastboot reboot recovery
```

If you also run a custom HarmonyOS 4.2 kernel on `boot`, make sure it is built from the **`harmonyos-stock`** branch of [`Faxcon/dby-w09-4.0`](https://github.com/Faxcon/dby-w09-4.0) (with the `kona.c` fix); otherwise `Reboot → System` and `adb reboot` can randomly freeze at the HarmonyOS logo.

---

## Agent / Automation Checklist (Common Pitfalls)
1. **Never** flash the raw `mka recoveryimage` output (~57 MB) to `recovery_ramdisk` (32 MB) — always repack via `scripts/repack_recovery_ramdisk.sh`.
2. **Always** copy `out/target/product/dby_w09/system/lib64/libminuitwrp.so` manually after building `libminuitwrp`.
3. **Never** replace `/system/etc/recovery.fstab` (AOSP v2) with TWRP v2 syntax — keep TWRP syntax in `/system/etc/twrp.fstab`.
4. **Never** merge the `recovery-permissive` branch's `security/selinux/avc.c` commit into a HarmonyOS / ROM `boot` kernel.
5. **Always** verify `msm_aux_codec_init` disassembly is not reduced to a single `ret` instruction when building the `4.19.157` kernel with modern Clang (`llvm-objdump -d vmlinux`).
6. Keep `init.recovery.qcom.rc`'s `on property:sys.usb.ffs.ready=1` trigger scoped to `sys.usb.config=adb` so FastbootD (`18d1:4ee0`) works cleanly.
7. Never wipe `/dev/block/by-name/misc` unconditionally on boot when `--fastboot` or `--sideload` is present.
8. **Do not** leave `CONFIG_FRAMEBUFFER_CONSOLE=y`, `CONFIG_VT_HW_CONSOLE_BINDING=y`, `console=tty0`, `loglevel=7`, or `fastboot oem uart enable` active for daily use — they can deadlock `aptouch_daemon` (`thp_bus_lock`) and `suspend@1.0-service` (`pm_prepare_console` → `console_lock`) on `console_sem`, causing screen freezes, power-button lag, and `khungtaskd` panics. Keep `CONFIG_PSTORE_PMSG=y` and `ramoops@b0500000` for zero-overhead crash logs instead.
