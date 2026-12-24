#!/usr/bin/env python3
"""Pack a kernel for the recovery partition with the other parts of the stock recovery image.

The first stock device tree gets a ramoops node, for crash logs in /sys/fs/pstore. The OS version and
the patch level are the ones of the LineageOS 19.1 boot image: keymaster compares them with those the
/data keys were made with.

usage: pack_recovery_kernel.py <Image.gz> <stock recovery.img> <dtc> <output image>
"""
import os
import struct
import subprocess
import sys
import tempfile

OS_VERSION, OS_PATCH_LEVEL = "12.1.0", "2022-09"
CMDLINE = (
    "earlycon=msm_geni_serial,0xa90000 androidboot.hardware=qcom androidboot.console=ttyMSM0 "
    "androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 "
    "msm_rtb.filter=0x237 service_locator.enable=1 androidboot.usbcontroller=a600000.dwc3 "
    "swiotlb=2048 loop.max_part=7 cgroup.memory=nokmem,nosocket reboot=panic_warm "
    "unmovable_isolate1=2:256M,3:312M,4:348M buildvariant=user")
NODE = """\t\tramoops@b0500000 {
\t\t\tcompatible = "ramoops";
\t\t\treg = <0x00 0xb0500000 0x00 0x200000>;
\t\t\trecord-size = <0x40000>;
\t\t\tconsole-size = <0x100000>;
\t\t\tftrace-size = <0x00>;
\t\t\tpmsg-size = <0x40000>;
\t\t\tno-map;
\t\t};

"""
ANCHOR = "\t\tkerneldump {\n"


def read_stock(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != b"ANDROID!" or struct.unpack_from("<I", data, 40)[0] != 2:
        sys.exit("ERROR: %s is not a recovery image with header version 2" % path)
    kernel, _, ramdisk, _, second, _, _, page = struct.unpack_from("<8I", data, 8)
    dtbo, = struct.unpack_from("<I", data, 1632)
    dtb, = struct.unpack_from("<I", data, 1648)
    pos, parts = page, []
    for size in (kernel, ramdisk, second, dtbo, dtb):
        parts.append(data[pos:pos + size])
        pos += (size + page - 1) // page * page
    return parts[1], parts[3], parts[4]


def add_ramoops(dtc, data):
    size, = struct.unpack_from(">I", data, 4)
    first, rest = data[:size], data[size:]

    def run(source, target, stdin):
        return subprocess.run([dtc, "-q", "-I", source, "-O", target], input=stdin,
                              stdout=subprocess.PIPE, check=True).stdout
    text = run("dtb", "dts", first).decode()
    if "ramoops@b0500000" in text:
        return data
    if text.count(ANCHOR) != 1:
        sys.exit("ERROR: no place for the ramoops node in the stock device tree")
    # After the device trees of the three chip revisions comes a small one with only Huawei's checksums
    keep = 0
    for _ in range(2):
        keep += struct.unpack_from(">I", rest, keep + 4)[0]
    return run("dts", "dtb", text.replace(ANCHOR, NODE + ANCHOR).encode()) + rest[:keep]


def main():
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    kernel, stock, dtc, output = sys.argv[1:]
    ramdisk, dtbo, dtb = read_stock(stock)
    with tempfile.TemporaryDirectory() as tmp:
        parts = {"ramdisk": ramdisk, "recovery_dtbo": dtbo, "dtb": add_ramoops(dtc, dtb)}
        args = ["mkbootimg", "--kernel", kernel]
        for name, data in parts.items():
            path = os.path.join(tmp, name)
            with open(path, "wb") as f:
                f.write(data)
            args += ["--" + name, path]
        subprocess.run(args + [
            "--base", "0x00000000", "--kernel_offset", "0x00008000", "--ramdisk_offset", "0x02000000",
            "--tags_offset", "0x00000100", "--dtb_offset", "0x01f00000", "--pagesize", "4096",
            "--header_version", "2", "--os_version", OS_VERSION, "--os_patch_level", OS_PATCH_LEVEL,
            "--cmdline", CMDLINE, "-o", output], check=True)
    print("Created: %s (%d bytes)" % (output, os.path.getsize(output)))


main()
