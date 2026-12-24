#!/system/bin/sh
LOG=/tmp/dby_decrypt.log
REC_LOG=/tmp/recovery.log

log_msg() {
    echo "dby_prepdecrypt: $*" >> "$LOG"
    echo "I:dby_prepdecrypt: $*" >> "$REC_LOG"
}

echo "=== DBY PREPDECRYPT START ===" > "$LOG"

# Skip in FastbootD so dynamic partitions stay untouched
if grep -q "twrpfastboot=1" /proc/cmdline 2>/dev/null; then
    log_msg "FastbootD cmdline detected; skipping decrypt prep."
    exit 0
fi
MISC_DUMP="$(dd if=/dev/block/by-name/misc bs=256 count=1 2>/dev/null | tr '\0' ' ')"
case "$MISC_DUMP" in
    *"--fastboot"*|*"boot-fastboot"*)
        log_msg "FastbootD BCB detected; skipping decrypt prep."
        exit 0
        ;;
esac

if [ -x /system/bin/resetprop ]; then
    SETPROP_BIN=/system/bin/resetprop
elif [ -x /sbin/resetprop ]; then
    SETPROP_BIN=/sbin/resetprop
else
    SETPROP_BIN=setprop
fi
log_msg "SETPROP_BIN=$SETPROP_BIN"

# Huawei's /vendor/default.prop is read after prop.default and says 30. libfscrypt would then use
# version 2 encryption policies, but this tablet's /data has version 1 (the ROM says 29).
"$SETPROP_BIN" ro.product.first_api_level 29 >> "$LOG" 2>&1
log_msg "ro.product.first_api_level=$(getprop ro.product.first_api_level)"

# Ensure /vendor/etc files exist even if /vendor was unpacked after early copy
mkdir -p /vendor/etc/vintf/manifest /mnt/vendor/persist /vendor/firmware_mnt /tmp/misc/keystore
if [ ! -f /vendor/etc/gpfspath_oem_config.xml ] && [ -f /system/etc/dby_crypto/gpfspath_oem_config.xml ]; then
    cp /system/etc/dby_crypto/gpfspath_oem_config.xml /vendor/etc/gpfspath_oem_config.xml
    chmod 0644 /vendor/etc/gpfspath_oem_config.xml
    log_msg "Copied gpfspath_oem_config.xml to /vendor/etc/"
fi
if [ ! -f /vendor/etc/vintf/manifest/android.hardware.keymaster@4.0-service.xml ] && [ -f /system/etc/dby_crypto/android.hardware.keymaster@4.0-service.xml ]; then
    cp /system/etc/dby_crypto/android.hardware.keymaster@4.0-service.xml /vendor/etc/vintf/manifest/android.hardware.keymaster@4.0-service.xml
    chmod 0644 /vendor/etc/vintf/manifest/android.hardware.keymaster@4.0-service.xml
    log_msg "Copied keymaster@4.0 VINTF fragment to /vendor/etc/vintf/manifest/"
fi

# Wait briefly for blockdevice symlink
i=0
while [ ! -e /dev/block/bootdevice/by-name/modem ] && [ $i -lt 20 ]; do
    sleep 0.25
    i=$((i + 1))
done

# Mount modem (cmnlib/cmnlib64 TZ TAs) read-only
if ! mount | grep -q " /vendor/firmware_mnt "; then
    if mount -t vfat -o ro,shortname=lower,uid=1000,gid=1000,dmask=227,fmask=337,context=u:object_r:firmware_file:s0 /dev/block/bootdevice/by-name/modem /vendor/firmware_mnt >> "$LOG" 2>&1; then
        log_msg "Mounted modem -> /vendor/firmware_mnt (ro)"
    else
        log_msg "WARN: failed to mount modem"
    fi
fi

# Mount persist (needed by libdrmfs SFS listener /mnt/vendor/persist/data/)
if ! mount | grep -q " /mnt/vendor/persist "; then
    if mount -t ext4 -o rw,noatime,nosuid,nodev,barrier=1 /dev/block/bootdevice/by-name/persist /mnt/vendor/persist >> "$LOG" 2>&1; then
        log_msg "Mounted persist -> /mnt/vendor/persist (rw)"
    else
        log_msg "WARN: failed to mount persist"
    fi
fi

# Helper: mount dynamic partition trying ext4 (LineageOS) then erofs (HarmonyOS)
mount_ro_auto() {
    local dev="$1"
    local mnt="$2"
    mkdir -p "$mnt"
    mount -t ext4 -o ro,noload "$dev" "$mnt" >> "$LOG" 2>&1 && return 0
    mount -t erofs -o ro "$dev" "$mnt" >> "$LOG" 2>&1 && return 0
    return 1
}

SYS_DEV=/dev/block/mapper/system
VEN_DEV=/dev/block/mapper/vendor

# Nothing maps the dynamic partitions in recovery until /system/bin/recovery starts, and that waits
# for keymaster. Map system and vendor here and unmap them again below: recovery maps all of them
# itself and stops at the first one that already exists.
LPTOOLS=/system/bin/lptools_static
MAPPED=""

map_part() {
    [ -e "/dev/block/mapper/$1" ] && return 0
    pidof recovery >/dev/null 2>&1 && return 1
    "$LPTOOLS" map "$1" >> "$LOG" 2>&1 || return 1
    MAPPED="$MAPPED $1"
    i=0
    while [ ! -e "/dev/block/mapper/$1" ] && [ $i -lt 20 ]; do
        sleep 0.1
        i=$((i + 1))
    done
    [ -e "/dev/block/mapper/$1" ]
}

i=0
while [ ! -e /dev/block/by-name/super ] && [ $i -lt 20 ]; do
    sleep 0.25
    i=$((i + 1))
done
map_part vendor || log_msg "WARN: could not map vendor"
map_part system || log_msg "WARN: could not map system"

TEMPSYS=/s
TEMPVEN=/v

if [ -e "$VEN_DEV" ] && mount_ro_auto "$VEN_DEV" "$TEMPVEN"; then
    if [ -f "$TEMPVEN/build.prop" ]; then
        vpatch="$(grep -m1 '^ro.vendor.build.security_patch=' "$TEMPVEN/build.prop" | cut -d= -f2-)"
        if [ -n "$vpatch" ]; then
            "$SETPROP_BIN" ro.vendor.build.security_patch "$vpatch" >> "$LOG" 2>&1
            log_msg "ro.vendor.build.security_patch=$vpatch"
        fi
    fi
    umount "$TEMPVEN" >> "$LOG" 2>&1
    rmdir "$TEMPVEN" 2>/dev/null
else
    log_msg "WARN: could not temp-mount $VEN_DEV"
fi

if [ -e "$SYS_DEV" ] && mount_ro_auto "$SYS_DEV" "$TEMPSYS"; then
    SYS_PROP=""
    if [ -f "$TEMPSYS/system/build.prop" ]; then
        SYS_PROP="$TEMPSYS/system/build.prop"
    elif [ -f "$TEMPSYS/build.prop" ]; then
        SYS_PROP="$TEMPSYS/build.prop"
    fi
    if [ -n "$SYS_PROP" ]; then
        osver="$(grep -m1 '^ro.build.version.release=' "$SYS_PROP" | cut -d= -f2-)"
        spatch="$(grep -m1 '^ro.build.version.security_patch=' "$SYS_PROP" | cut -d= -f2-)"
        if [ -n "$osver" ]; then
            "$SETPROP_BIN" ro.build.version.release "$osver" >> "$LOG" 2>&1
            log_msg "ro.build.version.release=$osver"
        fi
        if [ -n "$spatch" ]; then
            "$SETPROP_BIN" ro.build.version.security_patch "$spatch" >> "$LOG" 2>&1
            log_msg "ro.build.version.security_patch=$spatch"
        fi
    fi
    umount "$TEMPSYS" >> "$LOG" 2>&1
    rmdir "$TEMPSYS" 2>/dev/null
else
    log_msg "WARN: could not temp-mount $SYS_DEV"
fi

for part in $MAPPED; do
    if pidof recovery >/dev/null 2>&1; then
        log_msg "WARN: recovery is running already, leaving $part mapped"
    elif "$LPTOOLS" unmap "$part" >> "$LOG" 2>&1; then
        log_msg "Unmapped $part"
    else
        log_msg "WARN: failed to unmap $part"
    fi
done

# Wait for /dev/qseecom before starting dby_qseecomd
i=0
while [ ! -c /dev/qseecom ] && [ $i -lt 20 ]; do
    sleep 0.25
    i=$((i + 1))
done
if [ -c /dev/qseecom ]; then
    chmod 0660 /dev/qseecom
    chown system drmrpc /dev/qseecom
fi

setprop crypto.ready 1
log_msg "crypto.ready=$(getprop crypto.ready) done."
exit 0
