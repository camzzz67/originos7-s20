#!/usr/bin/env python3
# make-fake-elf.py - build a tiny ELF64/AArch64 shared object for a test case.
#
# Usage: make-fake-elf.py PATH SONAME [NEEDED...]
#
# The file has an ELF header, one PT_LOAD, one PT_DYNAMIC with DT_NEEDED,
# DT_SONAME, DT_STRTAB and DT_STRSZ. readelf -h says ELF64/AArch64 and
# readelf -d lists the NEEDED and SONAME lines. It has no code, no sections
# and no symbols: it tests the closure gate, not a loader.
#
# It is a fixture: every tree that holds one also holds FIXTURE-MARKER, and
# the real scripts refuse such a tree unless ORIGINOS_FIXTURE=1.

import struct
import sys


def main():
    if len(sys.argv) < 3:
        sys.stderr.write("usage: make-fake-elf.py PATH SONAME [NEEDED...]\n")
        return 2
    path = sys.argv[1]
    soname = sys.argv[2]
    needed = sys.argv[3:]

    strtab = bytearray(b"\x00")
    offsets = {}

    def add(s):
        off = len(strtab)
        strtab.extend(s.encode("utf-8") + b"\x00")
        return off

    offsets["soname"] = add(soname)
    need_offsets = [add(n) for n in needed]

    dyn_off = 64 + 2 * 56
    dyn_size = (len(needed) + 4) * 16
    strtab_off = dyn_off + dyn_size
    total = strtab_off + len(strtab)

    ident = b"\x7fELF" + bytes([2, 1, 1, 0]) + b"\x00" * 8
    ehdr = ident + struct.pack(
        "<HHIQQQIHHHHHH",
        3,       # ET_DYN
        0xB7,    # EM_AARCH64
        1,       # EV_CURRENT
        0,       # e_entry
        64,      # e_phoff
        0,       # e_shoff
        0,       # e_flags
        64,      # e_ehsize
        56,      # e_phentsize
        2,       # e_phnum
        0,       # e_shentsize
        0,       # e_shnum
        0,       # e_shstrndx
    )
    ph_load = struct.pack("<IIQQQQQQ", 1, 5, 0, 0, 0, total, total, 0x1000)
    ph_dyn = struct.pack(
        "<IIQQQQQQ", 2, 6, dyn_off, dyn_off, dyn_off, dyn_size, dyn_size, 8
    )
    dyn = b""
    for off in need_offsets:
        dyn += struct.pack("<qQ", 1, off)       # DT_NEEDED
    dyn += struct.pack("<qQ", 14, offsets["soname"])  # DT_SONAME
    dyn += struct.pack("<qQ", 5, strtab_off)  # DT_STRTAB
    dyn += struct.pack("<qQ", 10, len(strtab))  # DT_STRSZ
    dyn += struct.pack("<qQ", 0, 0)           # DT_NULL

    with open(path, "wb") as f:
        f.write(ehdr + ph_load + ph_dyn + dyn + bytes(strtab))
    return 0


if __name__ == "__main__":
    sys.exit(main())
