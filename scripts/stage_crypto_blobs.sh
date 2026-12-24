#!/usr/bin/env bash
set -euo pipefail

# Stage proprietary DBY-W09 crypto blobs (NOT tracked in git) from an
# extracted stock vendor directory into a TWRP recovery_ramdisk stage dir.
#
# Note: qseecomd, oeminfo_nvm_server, libQSEEComAPI.so, libdrmfs.so,
# libdiag.so, liboeminfo.so, libc_secshared.so, libqcbor.so, librpmb.so,
# libssd.so, libGPreqcancel*.so, and libtime_genoff.so are already supplied
# by the stock recovery_vendor (sda21) partition.

if [ $# -lt 2 ]; then
    echo "Usage: $0 <extracted_vendor_dir> <twrp_rd_stage_dir>"
    exit 1
fi

VENDOR_DIR="$1"
STAGE_DIR="$2"

copy_req() {
    local src="$VENDOR_DIR/$1"
    local dst="$STAGE_DIR/$2"
    if [ ! -f "$src" ]; then
        echo "ERROR: Missing source file: $src"
        exit 1
    fi
    mkdir -p "$(dirname "$dst")"
    cp -f "$src" "$dst"
    if [ -n "${3:-}" ]; then
        chmod "$3" "$dst"
    fi
    echo "  STAGED: $2 ($(stat -c%s "$dst") bytes)"
}

echo "=== Staging DBY-W09 FBE crypto blobs ==="
copy_req "bin/hw/android.hardware.keymaster@4.0-service-qti" "system/bin/android.hardware.keymaster@4.0-service-qti" 0755
copy_req "bin/hw/android.hardware.gatekeeper@1.0-service-qti" "system/bin/android.hardware.gatekeeper@1.0-service-qti" 0755
copy_req "lib64/hw/android.hardware.gatekeeper@1.0-impl-qti.so" "system/lib64/hw/android.hardware.gatekeeper@1.0-impl-qti.so" 0644
copy_req "lib64/libqtikeymaster4.so" "system/lib64/libqtikeymaster4.so" 0644
copy_req "lib64/libkeymasterutils.so" "system/lib64/libkeymasterutils.so" 0644
copy_req "lib64/libkeymasterdeviceutils.so" "system/lib64/libkeymasterdeviceutils.so" 0644
copy_req "lib64/libspcom.so" "system/lib64/libspcom.so" 0644
copy_req "lib64/libdrmtime.so" "system/lib64/libdrmtime.so" 0644
copy_req "etc/gpfspath_oem_config.xml" "system/etc/dby_crypto/gpfspath_oem_config.xml" 0644
copy_req "etc/vintf/manifest/android.hardware.keymaster@4.0-service.xml" "system/etc/dby_crypto/android.hardware.keymaster@4.0-service.xml" 0644
copy_req "etc/gpfspath_oem_config.xml" "system/vendor/etc/gpfspath_oem_config.xml" 0644
copy_req "etc/vintf/manifest/android.hardware.keymaster@4.0-service.xml" "system/vendor/etc/vintf/manifest/android.hardware.keymaster@4.0-service.xml" 0644

echo "=== Checking required TWRP-built shared libraries ==="
MISSING=0
for lib in \
    android.hardware.keymaster@4.0.so \
    android.hardware.keymaster@4.1.so \
    android.hardware.gatekeeper@1.0.so \
    libion.so \
    libxml2.so \
    libhidlbase.so \
    libcrypto.so \
    libhardware.so; do
    if [ -f "$STAGE_DIR/system/lib64/$lib" ]; then
        echo "  OK: system/lib64/$lib"
    else
        echo "  MISSING: system/lib64/$lib"
        MISSING=1
    fi
done

# dby_prepdecrypt.sh reads the ROM version with it. TW_INCLUDE_LPTOOLS does not copy the static one.
if [ -x "$STAGE_DIR/system/bin/lptools_static" ]; then
    echo "  OK: system/bin/lptools_static"
else
    echo "  MISSING: system/bin/lptools_static (mka lptools_static, out/target/product/dby_w09/system/bin)"
    MISSING=1
fi

if [ "$MISSING" -ne 0 ]; then
    echo "WARN: Some shared libraries are missing from stage dir; verify TWRP build output."
fi
