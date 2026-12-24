#!/usr/bin/env bash
# Assemble the recovery_ramdisk image from a finished TWRP build, the overlay and the closed files of
# your own tablet. Run it in the top directory of the TWRP tree.
#
# usage: build_ramdisk.sh <extracted stock vendor dir> <libxml2.so of the VNDK 30> <output image>
set -euo pipefail

if [ $# -ne 3 ]; then
    sed -n '2,5s/^# \{0,1\}//p' "$0"
    exit 1
fi
VENDOR="$1"; LIBXML2="$2"; OUTPUT="$3"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
PRODUCT="${OUT:-$PWD/out/target/product/dby_w09}"
[ -d "$PRODUCT/recovery/root" ] || { echo "ERROR: no TWRP build in $PRODUCT"; exit 1; }
# The libxml2 of the TWRP build wants the 30 MB ICU library, which does not fit
if grep -q libandroidicu "$LIBXML2"; then
    echo "ERROR: $LIBXML2 needs libandroidicu.so, take the one of the VNDK 30"
    exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/root"
cp -a "$PRODUCT/recovery/root" "$STAGE"
rm -f "$STAGE/Image.gz" "$STAGE/adb_keys"   # unused kernel copy, personal adb key

# A single "mka <module>" installs into system/, not into recovery/root
for f in lib64/libminuitwrp.so lib64/libtwrpfscrypt.so lib64/libion.so bin/hwservicemanager bin/lptools_static; do
    cp "$PRODUCT/system/$f" "$STAGE/system/$f"
done
cp "$LIBXML2" "$STAGE/system/lib64/libxml2.so"

cp -a "$HERE/ramdisk_overlay/." "$STAGE/"
rm "$STAGE/prop_additions.txt"
mkdir -p "$STAGE/external_sd"
# The build makes default.prop a link; the tested images have two files
rm -f "$STAGE/default.prop"
cp "$STAGE/prop.default" "$STAGE/default.prop"
for props in "$STAGE/prop.default" "$STAGE/default.prop"; do
    while IFS= read -r line; do
        case "$line" in ''|'#'*) continue ;; esac
        if grep -q "^${line%%=*}=" "$props"; then
            sed -i "s|^${line%%=*}=.*|$line|" "$props"
        else
            echo "$line" >> "$props"
        fi
    done < "$HERE/ramdisk_overlay/prop_additions.txt"
done

bash "$HERE/scripts/stage_crypto_blobs.sh" "$VENDOR" "$STAGE"
PATH="$PWD/out/host/linux-x86/bin:$PATH" bash "$HERE/scripts/repack_recovery_ramdisk.sh" "$STAGE" "$OUTPUT"
python3 "$HERE/scripts/check_ramdisk.py" "$OUTPUT"
