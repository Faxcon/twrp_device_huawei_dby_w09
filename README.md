# TWRP 3.7.0_11-0 for Huawei MatePad 11 (DBY-W09)

> **Branches** are named after the TWRP source they are for. This is `twrp-11`, for the `twrp-11` manifest.
>
> **Encrypted `/data`:** this TWRP opens the encrypted `/data` of LineageOS 19.1, as long as no PIN, pattern or password is set. It needs three things together: the patches of this repository, a recovery kernel with the right version in its header, and a `recovery_vbmeta` you [sign again yourself](#6-sign-recovery_vbmeta-again). The older, simpler version without decryption is the tag [`v29-no-decryption`](https://github.com/Faxcon/twrp_device_huawei_dby_w09/tree/v29-no-decryption).

Device tree, source patches, ramdisk overlay, and repacking script to build a fully functional **TWRP 3.7.0_11-0** recovery for the **Huawei MatePad 11 (2021, `dby_w09`)** — Qualcomm SM8250 (`kona`), `1600×2560` 120Hz Video Mode panel.

> **Tested on:** **HarmonyOS 4.2 (China / CN variant)** and **LineageOS 19.1**, unlocked bootloader, custom kernel from [`Faxcon/dby-w09-4.0`](https://github.com/Faxcon/dby-w09-4.0) (branch `lineage-19.1-4.19.157` + one patch for `recovery`; `harmonyos-stock` for a HarmonyOS `boot`).
>
> **Important:** Stock HarmonyOS 4 uses Android 11 (SDK 30, `RP1A.200720.011`) as its base. This repository is structured so both human developers and AI coding agents can reproduce a working build end-to-end.

---

## Verified Feature Matrix (`v39`)

`/data` decryption, the touch screen, ADB and MTP were checked with this version. The other rows were checked with `v29`, which has the same base.

| Feature | Status | Notes |
| :--- | :---: | :--- |
| Full-screen `1600×2560` GUI | Working | The kernel splits the screen over two planes (see below) |
| Backlight brightness control | Working | `/sys/class/backlight/panel0-backlight/brightness` (max hardware `3932`, default `2000`/`2500`) |
| Touch input | Working | `aptouch_daemon` + auto-restart watchdog in `dby_twrp_usb.sh` (active across all USB modes) |
| ADB (`recovery`) | Working | Managed by `init` (PID 1) with `0x18` property fix + cable replug watchdog |
| `/data` decryption, LineageOS 19.1 | Working | Without a screen lock only. App data and internal storage; Android starts normally afterwards |
| Simultaneous MTP + ADB | Working | `18d1:4ee2` (`ffs.mtp` + `ffs.adb`), Enable/Disable MTP toggle verified |
| `adb sideload` | Working | Clean `minadbd` handoff (`adb devices` reports `sideload`) |
| USB-OTG | Working | `auto /dev/block/sdg1 /dev/block/sdg` (FAT32 & exFAT 1.3.0; NTFS disabled in kernel) |
| Backup / Restore listing | Working | Verified backing up partitions to USB-OTG and listing backups in Restore |
| Dynamic `super` partitions | Working | `system`, `vendor`, `odm` as `erofs` (stock) or `ext4` (LineageOS), `hw_product`, `cust` as `erofs` |
| Installing a LineageOS ZIP | Working | Full OTA of an unofficial LineageOS 19.1 build |
| `Reboot → System` & `adb reboot` | Working | Requires the `kona.c` Clang UB fix in [`Faxcon/dby-w09-4.0`](https://github.com/Faxcon/dby-w09-4.0) |
| `Reboot → Recovery` & `adb reboot recovery` | Working | Requires AOSP v2 `/etc/recovery.fstab` + TWRP v2 `/etc/twrp.fstab` split |
| `Reboot → Fastboot` & `adb reboot fastboot` | Working | True **FastbootD** (`18d1:4ee0`, `is-userspace: yes`, all 5 logical partitions visible) |
| `Reboot → Bootloader` & `Power off` | Working | Verified |
| `pstore` / `ramoops` logs | Working | `/sys/fs/pstore/console-ramoops-0` & `pmsg-ramoops-0` (`ramoops@b0500000`, 2 MB) |

### Known Limitations
- **Screen lock:** with a PIN, pattern or password `/data` stays closed. Android 12 keeps a part of that key in the keystore2 database, which TWRP 11 cannot read. That needs a TWRP 12.1 base.
- **HarmonyOS:** `v39` was only started with LineageOS 19.1 installed; `v29` was also used with HarmonyOS 4.2. Whether HarmonyOS `/data` opens is unknown.
- **Not tested with an open `/data`:** backup and restore of `/data`.
- **Physical MicroSD (`/external_sd`):** Configured in `twrp.fstab` as `/dev/block/mmcblk1p1`, not yet verified with a physical card inserted.
- **Restore write test:** Backups list properly in Restore; a full partition write-back test is optional/pending.
- **Signatures:** TWRP does not check the signature of a ZIP by default. Compare its checksum or signer yourself.
- **SELinux:** Recovery runs permissive (`patches/kernel/0001` + `CheckMacPerms` bypass in `init`).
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
│   ├── bootable_recovery/                  # /data decryption, see below
│   │   ├── 0002-fscrypt-refuse-key-upgrade-overwrite.patch
│   │   ├── 0003-fscrypt-leave-rom-keys-and-storage-alone.patch
│   │   ├── 0004-fscrypt-strip-pkmblob-from-wrapped-storage-key.patch
│   │   └── 0005-fscrypt-reload-keys-after-data-is-mounted-again.patch
│   ├── kernel/
│   │   └── 0001-selinux-permissive-for-recovery.patch
│   ├── system_core/
│   │   ├── 0001-init-checkmacperms-bypass.patch
│   │   └── 0002-init-reboot-normalize-shell.patch
│   └── system_hwservicemanager/
│       └── 0001-allow-all-in-recovery.patch
├── ramdisk_overlay/
│   ├── init.recovery.dby_decrypt.rc        # starts keymaster and gatekeeper
│   ├── init.recovery.qcom.rc
│   ├── init.recovery.service.rc
│   ├── init.recovery.usb.rc
│   ├── prop_additions.txt
│   ├── sbin/dby_prepdecrypt.sh             # gives keymaster the versions of the ROM
│   ├── sbin/dby_twrp_usb.sh
│   └── system/etc/
│       ├── init/                           # init.rc and the three service managers
│       ├── recovery.fstab
│       └── twrp.fstab
└── scripts/
    ├── build_recovery_kernel.sh            # recovery: fetch, patch, build and pack the kernel
    ├── pack_recovery_kernel.py             #   used by it
    ├── build_ramdisk.sh                    # recovery_ramdisk: assemble, pack and check
    ├── stage_crypto_blobs.sh               #   used by it
    ├── repack_recovery_ramdisk.sh          #   used by it
    ├── check_ramdisk.py                    #   used by it
    └── make_recovery_vbmeta.py             # recovery_vbmeta: sign your stock image again
```

No proprietary dumps, stock images, or prebuilt binaries are tracked in this repository.

---

## What Every Patch Fixes (and Why It Is Required)

### 1. Screen: fixed in the kernel, no TWRP patch
- **Symptom with an older kernel:** Only the top ~100–150 rows of TWRP render; the rest of the screen stays solid dark navy blue.
- **Root cause:** The `1600×2560` 120Hz Video Mode panel requires a **584.8 MHz** pixel clock, while one SDE plane can do at most **460 MHz**.
- **Fix:** The kernel commit `drm/msm/sde: split the screen for legacy clients` (branch `lineage-19.1-4.19.157`) shows the frame of a legacy KMS client on two planes, 800 px each. The former `minuitwrp` patch is gone, so this TWRP **needs a kernel with that commit**. `harmonyos-stock` and the older `recovery-permissive` branch do not have it.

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
- **`lineage-19.1-4.19.157` branch (LineageOS `boot`, base of the TWRP kernel):**
  - The fixes above + the `msm_geni_serial` NULL guard, `vendor/dby_w09_defconfig` and the screen split.
- **`patches/kernel/0001-selinux-permissive-for-recovery.patch` (this repository, TWRP `recovery` kernel only):**
  - `security/selinux/avc.c`: `avc_denied()` lets denied actions pass. TWRP runs with Huawei's recovery policy, which does not allow it.

### 5. `/data` decryption
Android 12 stores the `/data` keys as keymaster blobs. Four things stood in the way, each hidden behind the one before:

1. **Keymaster did not start.** Huawei's recovery policy does not let anyone register keymaster 4.0, and `hwservicemanager` checks that itself, so a permissive kernel does not help (`patches/system_hwservicemanager/0001`). The service managers must also start only once, after binderfs is mounted (`init.recovery.dby_decrypt.rc`).
2. **`begin failed, code -33`: the root of trust.** The bootloader tells the TEE which key signed the vbmeta of this boot, and the TEE opens only keys made under the same one. For Android on this tablet that value is empty, `sha256("")`. For recovery it is Huawei's `recovery_vbmeta` key. When that image is signed with any other key, the unlocked bootloader passes on an empty value here too, and both sides match.
3. **`export_key failed, code -33`: the `pKMblob` marker.** Android 12 puts 8 bytes in front of every blob, and its `km_compat` layer removes them before it calls the HAL. TWRP 11 did this for the key encryption key, but not for the storage key inside it (`patches/bootable_recovery/0004`).
4. **The keys were lost again.** TWRP unmounts `/data` once between the DE and the CE key. Keys belong to the mounted file system, so the kernel drops them. They are now put back from the session keyring on every mount (`patches/bootable_recovery/0005`).

**TWRP only reads the ROM's keys.** `patches/bootable_recovery/0002` and `0003` make sure that it never upgrades, creates, renames or deletes one, and that it does not change modes or SELinux labels in the user storage. Do not leave them out: a key upgraded in recovery could lock the ROM out of its own data.

`sbin/dby_prepdecrypt.sh` reads the Android version and patch levels from the installed ROM, because keymaster compares them with those of the keys. For the same reason the recovery kernel image carries `12.1.0` / `2022-09`, like the LineageOS `boot` image. TWRP starts about 15 seconds later than without decryption, as it waits for keymaster.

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
- **`prop_additions.txt`:** Adds `ro.fastbootd.available=true` (required so `adb reboot fastboot` enters FastbootD instead of falling back to bootloader), `ro.minui.pixel_format=RGBA_8888`, `ro.adb.secure=0` (**ADB in this TWRP is root and asks nobody**, and `/data` is open when no screen lock is set) and the `ro.crypto.*` values for decryption.

---

## Step-by-Step Build Instructions

### Prerequisites
- Linux x86_64 host with Android build dependencies, `clang`, `aarch64-linux-gnu` binutils (GNU `ld`), LLVM tools, `flex`, `bison`, `bc`, `openssl`, `python3` and `repo`. The kernel on the tablet was built with clang 21.1.8 and binutils 2.46.
- ~50–60 GB free disk space for the minimal `twrp-11` tree + `out/`, and a few GB for the kernel.
- From **your own** MatePad 11 (`DBY-W09`), nothing of this is in the repository:
  - `recovery.img` and `recovery_vbmeta.img`, the stock partitions
  - the extracted stock `vendor` partition (keymaster and gatekeeper)
  - `libxml2.so` of the VNDK 30. From a running LineageOS 19.1: `adb pull /apex/com.android.vndk.v30/lib64/libxml2.so`. The one that TWRP builds needs ICU, which does not fit.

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
git clone -b twrp-11 https://github.com/Faxcon/twrp_device_huawei_dby_w09.git device/huawei/dby_w09

for repo in bootable/recovery system/core system/hwservicemanager; do
    git -C $repo apply "$PWD"/device/huawei/dby_w09/patches/${repo//\//_}/*.patch
done
```

### 3. Build TWRP
`BoardConfig.mk` wants a kernel and a device tree in `prebuilt/`. They only fill the combined image, which is never flashed, so the ones of any DBY-W09 `boot.img` will do: put them there as `Image.gz` and `dtb.img`.

```bash
cd ~/twrp
export ALLOW_MISSING_DEPENDENCIES=true
source build/envsetup.sh
lunch twrp_dby_w09-eng
mka recoveryimage init_second_stage.recovery libminuitwrp libtwrpfscrypt hwservicemanager lptools_static
```

### 4. Build the Recovery Kernel (`recovery` partition)
```bash
export PATH="$PWD/out/host/linux-x86/bin:$PATH"          # mkbootimg
bash device/huawei/dby_w09/scripts/build_recovery_kernel.sh /path/to/stock/recovery.img dby_recovery_kernel.img
```
The script
1. clones the LineageOS 19.1 branch **`lineage-19.1-4.19.157`** of [`Faxcon/dby-w09-4.0`](https://github.com/Faxcon/dby-w09-4.0) into its own directory, `~/dby-w09-twrp-kernel` (change it with `KERNEL_DIR`), or updates it;
2. **makes SELinux permissive** in that copy with `patches/kernel/0001-selinux-permissive-for-recovery.patch`. The branch itself stays enforcing;
3. builds it with `vendor/dby_w09_defconfig`;
4. packs it with the ramdisk, `recovery_dtbo` and device tree of your stock image, adds the `ramoops` node, and sets the version `12.1.0` / `2022-09`.

Tested on the tablet: commit `482dfa414` of that branch, built by this script with clang 21.1.8 and binutils 2.46.

**Never flash this kernel to `boot`.** It would run Android without SELinux protection. The script refuses to work in a kernel directory that it did not create.

### 5. Build the Ramdisk (`recovery_ramdisk` partition)
```bash
bash device/huawei/dby_w09/scripts/build_ramdisk.sh /path/to/stock/vendor /path/to/libxml2.so dby_twrp_ramdisk.img
```
This takes the finished build, adds the overlay, the properties and the closed files, packs a header `v0` image and checks it. Wrong modes or a missing program would only show on the tablet, as a kernel panic or a black screen.

### 6. Sign `recovery_vbmeta` Again
Needed for `/data` only. With the stock image `/data` stays closed; the rest does not depend on it.
```bash
python3 device/huawei/dby_w09/scripts/make_recovery_vbmeta.py \
    /path/to/stock/recovery_vbmeta.img dby_recovery_vbmeta.img
```
The script keeps the contents of your stock image and signs them with a new key, which it throws away. Which key it is does not matter, only that it is not Huawei's.

- This is `recovery_vbmeta`, **not `vbmeta`**. Android does not read it when it starts. Do not touch `vbmeta`.
- It works only with an **unlocked** bootloader. Never lock the bootloader with this image or with TWRP installed.

### 7. Flash
> Back up your stock `boot`, `recovery`, `recovery_ramdisk`, `recovery_vendor` and `recovery_vbmeta` first, and copy your important files off the tablet. `fastboot boot` is **not** supported by the DBY-W09 bootloader.

```bash
adb reboot bootloader
fastboot flash recovery dby_recovery_kernel.img
fastboot flash recovery_ramdisk dby_twrp_ramdisk.img
fastboot flash recovery_vbmeta dby_recovery_vbmeta.img
fastboot reboot recovery
```
Use the three images together. Success looks like this:
```bash
adb shell grep Decrypted /tmp/recovery.log     # User 0 Decrypted Successfully
adb shell ls /data/data                        # readable package names
```

- In LineageOS, turn off *Updater → Preferences → Update recovery*. Otherwise Android may replace TWRP with the LineageOS Recovery.
- If TWRP offers *Format Data* because it could not open `/data`, do not use it: it deletes everything. Check the three images and the screen lock instead.

**Back to stock:**
```bash
fastboot flash recovery stock/recovery.img
fastboot flash recovery_ramdisk stock/recovery_ramdisk.img
fastboot flash recovery_vbmeta stock/recovery_vbmeta.img
```

If you also run a custom HarmonyOS 4.2 kernel on `boot`, make sure it is built from the **`harmonyos-stock`** branch of [`Faxcon/dby-w09-4.0`](https://github.com/Faxcon/dby-w09-4.0) (with the `kona.c` fix); otherwise `Reboot → System` and `adb reboot` can randomly freeze at the HarmonyOS logo.

### If `/data` Stays Closed
| In `/tmp/recovery.log` or on the screen | Reason |
| :--- | :--- |
| `begin failed, code -33` | Stock `recovery_vbmeta`, or another OS version or patch level than the ROM |
| `export_key failed, code -33` | Patch `0004` is missing |
| `Unable to open ce key directory` | Patch `0005` is missing |
| TWRP asks for a password | A screen lock is set. Remove it in Android first |

The keymaster lines go to Android's log, and there is no `logd` in recovery. To see them, preload a small library that prints `__android_log_*` to stderr when `/system/bin/recovery` starts.

---

## Agent / Automation Checklist (Common Pitfalls)
1. **Never** flash the raw `mka recoveryimage` output (~57 MB) to `recovery_ramdisk` (32 MB) — use `scripts/build_ramdisk.sh`.
2. A single `mka <module>` installs into `out/target/product/dby_w09/system/`, not into `recovery/root`. `scripts/build_ramdisk.sh` copies the ones that matter.
3. **Never** replace `/system/etc/recovery.fstab` (AOSP v2) with TWRP v2 syntax — keep TWRP syntax in `/system/etc/twrp.fstab`.
4. **Never** build a HarmonyOS / ROM `boot` kernel with `patches/kernel/0001-selinux-permissive-for-recovery.patch`.
5. **Always** verify `msm_aux_codec_init` disassembly is not reduced to a single `ret` instruction when building the `4.19.157` kernel with modern Clang (`llvm-objdump -d vmlinux`).
6. Keep `init.recovery.qcom.rc`'s `on property:sys.usb.ffs.ready=1` trigger scoped to `sys.usb.config=adb` so FastbootD (`18d1:4ee0`) works cleanly.
7. Never wipe `/dev/block/by-name/misc` unconditionally on boot when `--fastboot` or `--sideload` is present.
8. **Do not** leave `CONFIG_FRAMEBUFFER_CONSOLE=y`, `CONFIG_VT_HW_CONSOLE_BINDING=y`, `console=tty0`, `loglevel=7`, or `fastboot oem uart enable` active for daily use — they can deadlock `aptouch_daemon` (`thp_bus_lock`) and `suspend@1.0-service` (`pm_prepare_console` → `console_lock`) on `console_sem`, causing screen freezes, power-button lag, and `khungtaskd` panics. Keep `CONFIG_PSTORE_PMSG=y` and `ramoops@b0500000` for zero-overhead crash logs instead.
