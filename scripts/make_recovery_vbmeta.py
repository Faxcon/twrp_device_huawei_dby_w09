#!/usr/bin/env python3
"""Sign your own stock recovery_vbmeta again with a throwaway key.

Needed for /data decryption, see the README. Only the key, the hash and the signature change. The key
is not kept. This is for the recovery_vbmeta partition, not for vbmeta.

usage: make_recovery_vbmeta.py <stock recovery_vbmeta.img> <output.img>     (needs openssl)
"""
import hashlib
import os
import struct
import subprocess
import sys
import tempfile

SIZE = 1 << 20
PARTITIONS = {"recovery", "dtbo", "recovery_ramdisk", "recovery_vendor"}


def chained_partitions(aux, start, size):
    names, pos = set(), start
    while pos < start + size:
        tag, length = struct.unpack_from(">QQ", aux, pos)
        if tag == 4:
            name_len, = struct.unpack_from(">I", aux, pos + 20)
            names.add(aux[pos + 92:pos + 92 + name_len].decode())
        pos += 16 + length
    return names


def openssl(*args, data=None):
    return subprocess.run(["openssl", *args], input=data, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, check=True).stdout


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    with open(sys.argv[1], "rb") as f:
        data = f.read()
    if data[:4] != b"AVB0":
        sys.exit("ERROR: not a vbmeta image")
    (auth_size, aux_size, algorithm, hash_pos, hash_size, sig_pos, sig_size, key_pos, key_size,
     _, _, desc_pos, desc_size) = struct.unpack_from(">QQI10Q", data, 12)
    header = data[:256]
    auth = bytearray(data[256:256 + auth_size])
    aux = bytearray(data[256 + auth_size:256 + auth_size + aux_size])
    if chained_partitions(aux, desc_pos, desc_size) != PARTITIONS:
        sys.exit("ERROR: this is not the recovery_vbmeta image of a DBY-W09")
    if (algorithm, hash_size, sig_size, key_size) != (1, 32, 256, 520):
        sys.exit("ERROR: expected a signature with SHA256_RSA2048")

    with tempfile.TemporaryDirectory() as tmp:
        key = os.path.join(tmp, "key.pem")
        openssl("genrsa", "-out", key, "2048")
        n = int(openssl("rsa", "-in", key, "-noout", "-modulus").decode().split("=")[1], 16)
        aux[key_pos:key_pos + key_size] = (
            struct.pack(">II", 2048, 2 ** 32 - pow(n, -1, 2 ** 32)) + n.to_bytes(256, "big") +
            pow(2, 4096, n).to_bytes(256, "big"))
        signed = header + bytes(aux)
        auth[hash_pos:hash_pos + hash_size] = hashlib.sha256(signed).digest()
        auth[sig_pos:sig_pos + sig_size] = openssl("dgst", "-sha256", "-sign", key, data=signed)

    with open(sys.argv[2], "wb") as f:
        f.write((header + bytes(auth) + bytes(aux)).ljust(SIZE, b"\0"))
    print("Created: %s" % sys.argv[2])


main()
