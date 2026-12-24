#!/system/bin/sh
LOG=/tmp/twrp_usb.log
REC_LOG=/tmp/rec_diag.txt

setup_adb_gadget() {
    # adbd artik init servisi olarak yonetiliyor (sideload / minadbd gecisi icin)
    setprop ctl.stop adbd
    killall adbd 2>/dev/null
    sleep 1

    mkdir -p /dev/usb-ffs/adb
    mount -t functionfs adb /dev/usb-ffs/adb 2>/dev/null

    mkdir -p /config/usb_gadget/g1/strings/0x409
    mkdir -p /config/usb_gadget/g1/functions/ffs.adb
    mkdir -p /config/usb_gadget/g1/configs/b.1/strings/0x409

    echo "" > /config/usb_gadget/g1/UDC 2>/dev/null
    setprop sys.usb.ffs.ready 0
    echo 0x18d1 > /config/usb_gadget/g1/idVendor
    echo 0xd001 > /config/usb_gadget/g1/idProduct
    echo "adb" > /config/usb_gadget/g1/configs/b.1/strings/0x409/configuration
    rm -f /config/usb_gadget/g1/configs/b.1/f*
    ln -s /config/usb_gadget/g1/functions/ffs.adb /config/usb_gadget/g1/configs/b.1/f1

    setprop sys.usb.config adb
    setprop ctl.start adbd

    i=0
    while [ $i -lt 15 ]; do
        ready="$(getprop sys.usb.ffs.ready 2>/dev/null)"
        if [ "$ready" = "1" ]; then
            echo "a600000.dwc3" > /config/usb_gadget/g1/UDC 2>>"$LOG"
            setprop sys.usb.state adb
            echo "BIND_OK at try=$i" >> "$LOG"
            break
        fi
        i=$((i + 1))
        sleep 1
    done
    echo "UDC_NOW=[$(cat /config/usb_gadget/g1/UDC 2>/dev/null)]" >> "$LOG"
}

echo "=== V33 START ===" > "$LOG"
# Huawei's /vendor/default.prop is read after ours and sets this back to 1. adbd would then accept only
# computers whose key is in the image, and TWRP cannot ask on the screen.
/system/bin/resetprop ro.adb.secure 0 2>>"$LOG"
echo "ADB_SECURE=[$(getprop ro.adb.secure)]" >> "$LOG"

stop usb_port 2>/dev/null
killall usb_port 2>/dev/null

# BCB kontrolu: --fastboot / --sideload / diger recovery argumanlarini SILME!
FASTBOOT_MODE=0
MISC_CMD="$(dd if=/dev/block/by-name/misc bs=13 count=1 2>/dev/null)"
MISC_DUMP="$(dd if=/dev/block/by-name/misc bs=256 count=1 2>/dev/null | tr '\0' ' ')"
echo "MISC_CMD=[$MISC_CMD]" >> "$LOG"

case "$MISC_DUMP" in
    *"--fastboot"*|*"boot-fastboot"*)
        FASTBOOT_MODE=1
        echo "FASTBOOT_BCB_DETECTED" >> "$LOG"
        ;;
    *"--sideload"*|*"--wipe_data"*|*"--wipe_cache"*|*"--update_package"*|*"--nandroid"*)
        echo "BCB_ARGS_PRESERVED" >> "$LOG"
        ;;
    *)
        if [ "$MISC_CMD" = "boot-recovery" ]; then
            dd if=/dev/zero of=/dev/block/by-name/misc bs=2048 count=1 conv=notrunc 2>/dev/null
            sync
            echo "BCB_CLEARED" >> "$LOG"
        fi
        ;;
esac

if grep -q "twrpfastboot=1" /proc/cmdline 2>/dev/null; then
    FASTBOOT_MODE=1
    echo "FASTBOOT_CMDLINE_DETECTED" >> "$LOG"
fi

echo 2500 > /sys/class/backlight/panel0-backlight/brightness 2>/dev/null

# FBE decryption: wait up to 15s for keymaster@4.0 & gatekeeper@1.0 before
# launching recovery (TWRP Decrypt_DE only retries 3 x 2ms).
if [ "$FASTBOOT_MODE" != "1" ]; then
    km_wait=0
    while [ $km_wait -lt 25 ]; do
        km_state="$(getprop init.svc.keymaster-4-0-qti 2>/dev/null)"
        gk_state="$(getprop init.svc.gatekeeper-1-0-qti 2>/dev/null)"
        if [ "$km_state" = "running" ] && [ "$gk_state" = "running" ]; then
            echo "CRYPTO_RUNNING wait=${km_wait}s km=$km_state gk=$gk_state" >> "$LOG"
            break
        fi
        sleep 1
        km_wait=$((km_wait + 1))
    done
    if [ $km_wait -ge 25 ]; then
        echo "CRYPTO_WAIT_TIMEOUT km=[$(getprop init.svc.keymaster-4-0-qti)] gk=[$(getprop init.svc.gatekeeper-1-0-qti)] qsee=[$(getprop init.svc.dby_qseecomd)] prep=[$(getprop crypto.ready)]" >> "$LOG"
    fi
    # "running" means the process is up, not that IKeymasterDevice@4.0 is registered with
    # hwservicemanager. Registration takes a few seconds (TEE HMAC handshake, then addService).
    # TWRP's Decrypt_DE only retries 3 x 2ms, so launching recovery too early makes
    # fscrypt_initialize_systemwide_keys fail before it ever reaches keymaster begin(). No cheap
    # shell probe reports registration here (lshal does not list it), so settle a generous fixed
    # time after the process is running. If decryption still races, raise this.
    if [ "$km_state" = "running" ] && [ "$gk_state" = "running" ]; then
        sleep 12
        echo "CRYPTO_SETTLED extra=12s" >> "$LOG"
    fi
fi

# Once recovery'yi baslat (DRM panel acilisi tamamlansin ve BCB okunsun)
/system/bin/recovery > "$REC_LOG" 2>&1 &
echo "REC_PID=$!" >> "$LOG"

# DRM/panel uyandiktan sonra dokunmatik daemon'ini taze baslat
sleep 4
killall aptouch_daemon 2>/dev/null
/vendor/bin/aptouch_daemon </dev/null > /tmp/aptouch.log 2>&1 &
echo "APTOUCH_PID=$!" >> "$LOG"
echo 2500 > /sys/class/backlight/panel0-backlight/brightness 2>/dev/null

# MTP / FastbootD gecisi / UDC sifirlamasi tamamlanana kadar bekle
sleep 8
echo 2500 > /sys/class/backlight/panel0-backlight/brightness 2>/dev/null

if [ "$FASTBOOT_MODE" = "1" ]; then
    echo "SKIP_ADB_FOR_FASTBOOTD" >> "$LOG"
else
    cur_cfg="$(getprop sys.usb.config 2>/dev/null)"
    if [ "$cur_cfg" != "fastboot" ] && [ "$cur_cfg" != "mtp" ] && [ "$cur_cfg" != "mtp,adb" ] && [ "$cur_cfg" != "sideload" ] && ! pidof fastbootd >/dev/null 2>&1; then
        setup_adb_gadget
    else
        echo "SKIP_ADB_ACTIVE cfg=[$cur_cfg]" >> "$LOG"
    fi
fi

# Guvenli USB/ADB + aptouch_daemon Watchdog
prev_state=""
aptouch_cd=3
while true; do
    sleep 5
    if [ $aptouch_cd -gt 0 ]; then
        aptouch_cd=$((aptouch_cd - 1))
    elif ! pidof aptouch_daemon >/dev/null 2>&1; then
        echo "WATCHDOG_APTOUCH_RESTART" >> "$LOG"
        /vendor/bin/aptouch_daemon </dev/null >> /tmp/aptouch.log 2>&1 &
        aptouch_cd=3
    fi

    cur_cfg="$(getprop sys.usb.config 2>/dev/null)"
    if [ "$cur_cfg" = "fastboot" ] || [ "$cur_cfg" = "sideload" ] || [ "$cur_cfg" = "mtp" ] || [ "$cur_cfg" = "mtp,adb" ]; then
        prev_state=""
        continue
    fi
    if pidof fastbootd >/dev/null 2>&1 || pidof minadbd >/dev/null 2>&1; then
        prev_state=""
        continue
    fi

    cur_udc=$(cat /config/usb_gadget/g1/UDC 2>/dev/null)
    cur_state=$(cat /sys/class/udc/a600000.dwc3/state 2>/dev/null)

    if ! pidof adbd >/dev/null 2>&1 || [ -z "$cur_udc" ]; then
        echo "WATCHDOG_REBIND cfg=[$cur_cfg] udc=[$cur_udc] state=[$cur_state]" >> "$LOG"
        setup_adb_gadget
    elif [ "$prev_state" = "not attached" ] && [ "$cur_state" != "not attached" ] && [ "$cur_state" != "configured" ]; then
        sleep 2
        cur_state=$(cat /sys/class/udc/a600000.dwc3/state 2>/dev/null)
        if [ "$cur_state" != "configured" ]; then
            echo "WATCHDOG_REPLUG state=[$cur_state]" >> "$LOG"
            setup_adb_gadget
        fi
    fi
    prev_state="$cur_state"
done
