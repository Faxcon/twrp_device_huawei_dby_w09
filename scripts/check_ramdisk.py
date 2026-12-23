#!/usr/bin/env python3
"""Check a packed recovery_ramdisk image before flashing it.

usage: check_ramdisk.py <image> [<extracted recovery_vendor ramdisk>]

init and ueventd skip .rc files that others may write to, and cannot start programs without the
execute bit. Both mistakes only show on the tablet, as a kernel panic or a black screen.
"""
import gzip
import os
import re
import struct
import sys


def read_ramdisk(image):
    with open(image, "rb") as f:
        data = f.read()
    kernel, ramdisk = struct.unpack_from("<I4xI", data, 8)
    page = struct.unpack_from("<I", data, 36)[0]
    start = page * (1 + (kernel + page - 1) // page)
    cpio, pos, files = gzip.decompress(data[start:start + ramdisk]), 0, {}
    while cpio[pos:pos + 6] == b"070701":
        mode, size, length = (int(cpio[pos + o:pos + o + 8], 16) for o in (14, 54, 94))
        name = cpio[pos + 110:pos + 109 + length].decode()
        body = pos + 110 + length + 3 & ~3
        if name == "TRAILER!!!":
            return files
        files[os.path.normpath(name)] = (mode, cpio[body:body + size])
        pos = body + (size + 3 & ~3)
    sys.exit("not a cpio newc ramdisk")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    files = read_ramdisk(sys.argv[1])
    vendor = sys.argv[2] if len(sys.argv) > 2 else None
    errors = []
    for name, (mode, _) in files.items():
        if name.endswith(".rc") and mode & 0o022:
            errors.append("%s is writable for others, init skips it" % name)
        if os.path.basename(name) == "adb_keys":
            errors.append("%s is a personal adb key" % name)
    if os.path.getsize(sys.argv[1]) > 32 << 20:
        errors.append("larger than the recovery_ramdisk partition")

    def check(path, needs_exec):
        path = path.lstrip("/")
        if path.startswith("bin/"):
            path = "system/" + path
        # The recovery_vendor ramdisk replaces the /vendor link of ours by a directory
        if path.startswith("vendor/"):
            return vendor is None or os.path.isfile(os.path.join(vendor, path))
        entry = files.get(path)
        if entry is None:
            return False
        if entry[0] >> 12 == 0o12:
            target = os.path.normpath(os.path.join("/", os.path.dirname(path), entry[1].decode()))
            return check(target, needs_exec)
        return not needs_exec or bool(entry[0] & 0o100)

    services = 0
    for name, (mode, body) in files.items():
        if not name.endswith(".rc"):
            continue
        for match in re.finditer(r"^service\s+(\S+)\s+(\S+)(?:[ \t]+(\S+))?", body.decode(), re.M):
            services += 1
            service, program, argument = match.groups()
            if service == "charger":  # disabled, this TWRP has no off-mode charging screen
                continue
            if not check(program, True):
                errors.append("%s: %s cannot be started (%s)" % (service, program, name))
            if program.endswith("/sh") and argument and not check(argument, False):
                errors.append("%s: %s is missing (%s)" % (service, argument, name))
    print("%d files, %d services" % (len(files), services))
    for error in errors:
        print("ERROR:", error)
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
