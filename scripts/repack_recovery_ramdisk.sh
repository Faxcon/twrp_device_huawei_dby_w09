#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 2 ]; then
    echo "Usage: $0 <ramdisk_root_dir> <output_img>"
    echo "Needs mkbootfs and mkbootimg in PATH (out/host/linux-x86/bin after the build)"
    exit 1
fi

RD_DIR="$1"
OUT_IMG="$2"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

touch "$TMP_DIR/empty_kernel"
# mkbootfs sets owner and mode from Android's own table. Do not use cpio with the modes of the files on
# disk: init and ueventd skip .rc files that the group may write to. ueventd then finds no firmware
# and the IPA driver panics three seconds into the boot.
mkbootfs "$RD_DIR" > "$TMP_DIR/ramdisk.cpio"
gzip -9 < "$TMP_DIR/ramdisk.cpio" > "$TMP_DIR/ramdisk.gz"

# Same OS version and patch level as the ROM's boot image: keymaster may compare them with the ones
# the /data keys were made with. The recovery kernel image needs the same values.
mkbootimg \
    --kernel "$TMP_DIR/empty_kernel" \
    --ramdisk "$TMP_DIR/ramdisk.gz" \
    --base 0x80000000 \
    --kernel_offset 0x00008000 \
    --ramdisk_offset 0x02000000 \
    --second_offset 0x00f00000 \
    --tags_offset 0x00000100 \
    --pagesize 2048 \
    --header_version 0 \
    --os_version 12.1.0 \
    --os_patch_level 2022-09 \
    --cmdline "androidboot.hardware=qcom msm_rtb.filter=0x237 ehci-hcd.park=3 lpm_levels.sleep_disabled=1 androidboot.bootdevice=7824900.sdhci slub_min_objects=12 unmovable_isolate1=2:192M,3:224M,4:256M androidboot.selinux=enforcing buildvariant=user" \
    -o "$OUT_IMG"

SIZE=$(stat -c%s "$OUT_IMG")
echo "Created: $OUT_IMG ($SIZE bytes)"
if [ "$SIZE" -gt 33554432 ]; then
    echo "ERROR: Image exceeds the 32 MB (33554432 bytes) recovery_ramdisk partition limit!"
    exit 1
fi
