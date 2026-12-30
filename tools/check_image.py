#!/usr/bin/env python3
"""Check that boot.img can start both Android and TWRP, and report its size.

usage: check_image.py BOOT_IMG DEVICE_TREE
"""
import gzip
import os
import struct
import subprocess
import sys
import tempfile
import zlib

LIMIT = 33554432
GONE = ("system/bin/magiskboot", "system/bin/bash", "system/bin/nano", "system/bin/strace",
        "system/etc/terminfo", "system/lib64/libxml2.so")


def main():
    image = open(sys.argv[1], "rb").read()
    tree = sys.argv[2]
    errors = []

    def check(ok, text):
        print(("ok    " if ok else "ERROR ") + text)
        if not ok:
            errors.append(text)

    ksize, _, rsize, _, ssize, _, _, page, version, os_version = struct.unpack("<10I", image[8:48])
    dtb_size = struct.unpack("<I", image[1648:1652])[0]
    check(image[:8] == b"ANDROID!" and version == 2, "boot image header version 2")
    cmdline = (image[64:576].split(b"\0")[0] + image[608:1632].split(b"\0")[0]).decode()
    check("twrpfastboot" not in cmdline and "buildvariant=eng" not in cmdline, "command line: " + cmdline)
    patch = os_version & 0x7FF
    check((2000 + (patch >> 4), patch & 15) == (2025, 11), f"patch level {2000 + (patch >> 4)}-{patch & 15:02}")

    pages = lambda size: (size + page - 1) // page * page
    kernel = image[page:page + ksize]
    start = page + pages(ksize)
    data = gzip.decompress(image[start:start + rsize])
    files, pos = {}, 0
    while data[pos:pos + 6] == b"070701":
        field = [int(data[pos + 6 + 8 * i:pos + 14 + 8 * i], 16) for i in range(13)]
        name = data[pos + 110:pos + 109 + field[11]].decode()
        pos = (pos + 110 + field[11] + 3) & ~3
        if name == "TRAILER!!!":
            break
        files[name] = (field[1], data[pos:pos + field[6]])
        pos = (pos + field[6] + 3) & ~3

    read = lambda path: open(os.path.join(tree, path), "rb").read()
    check(kernel == read("prebuilt/kernel"), "kernel is prebuilt/kernel")
    for name, source in (
            ("init", "prebuilt/first_stage_init"),
            ("first_stage_ramdisk/fstab.mt6765", "recovery/root/first_stage_ramdisk/fstab.mt6765"),
            ("first_stage_ramdisk/system/bin/snapuserd", "recovery/root/first_stage_ramdisk/system/bin/snapuserd"),
            ("system/etc/ramdisk/build.prop", "recovery/root/system/etc/ramdisk/build.prop")):
        check(name in files and files[name][1] == read(source), f"{name} is unchanged")
    for name in ("init", "system/bin/init", "system/bin/recovery", "first_stage_ramdisk/system/bin/snapuserd"):
        check(name in files and files[name][0] & 0o170100 == 0o100100, f"{name} is an executable file")
    rc = files.get("system/etc/init/keystore2.rc", (0, b""))[1].decode()
    check("on property:tee.done=*" in rc and "on late-init" not in rc, "keystore2 waits for tee_start")
    for name in ("system/bin/tee_start.sh", "system/etc/tee/manifest.xml", "system/etc/vintf/manifest.xml",
                 "system/bin/keystore2", "system/bin/servicemanager"):
        check(name in files, f"{name} is in the ramdisk")
    # Declared without a working service: TWRP would wait for it without an end.
    check(not any("vintf/manifest/android.hardware.boot@" in f for f in files), "no boot control service is declared")
    for name in GONE:
        check(not any(f == name or f.startswith(name + "/") for f in files), f"{name} is left out")

    # Libraries that a program or library asks for but that are not in the ramdisk.
    names = {os.path.basename(f) for f in files}
    with tempfile.NamedTemporaryFile() as tmp:
        for name, (mode, content) in sorted(files.items()):
            if content[:4] != b"\x7fELF":
                continue
            tmp.seek(0)
            tmp.truncate()
            tmp.write(content)
            tmp.flush()
            out = subprocess.run(["readelf", "-d", tmp.name], capture_output=True, text=True).stdout
            need = [l.split("[")[1].rstrip("]") for l in out.splitlines() if "(NEEDED)" in l]
            missing = [n for n in need if n not in names]
            if missing:
                print(f"note  {name} needs missing {' '.join(missing)}")

    used = page + pages(ksize) + pages(rsize) + pages(ssize) + pages(dtb_size)
    print(f"size  kernel {ksize}, ramdisk {rsize}, used {used}, free {LIMIT - used}")
    print("largest files (packed one by one):")
    for size, name in sorted(((len(zlib.compress(c, 9)), n) for n, (_, c) in files.items()), reverse=True)[:25]:
        print(f"  {size:8} {name}")
    if errors:
        sys.exit(f"{len(errors)} check(s) failed")


main()
