#!/usr/bin/env python3
"""ramdisk_cpio.py - read and write a ramdisk in the newc cpio format.

The ramdisk of an Android boot image is a gzipped cpio archive in the newc
format. This module reads every record and writes it back with the same header
fields, so a file that is not edited comes out byte for byte the same. That is
what makes a ramdisk edit reviewable: only the edited entry differs.

Record fields: ino, mode, uid, gid, nlink, mtime, filesize, devmajor, devminor,
rdevmajor, rdevminor, name, data.
"""

MAGIC = b"070701"
TRAILER = "TRAILER!!!"


def _pad(n):
    return (4 - n % 4) % 4


class Record:
    __slots__ = ("ino", "mode", "uid", "gid", "nlink", "mtime", "devmajor",
                 "devminor", "rdevmajor", "rdevminor", "name", "data")

    def __init__(self, **kw):
        for key in self.__slots__:
            if key in kw:
                setattr(self, key, kw[key])
            elif key == "data":
                self.data = b""
            elif key == "name":
                self.name = ""
            else:
                setattr(self, key, 0)

    def header(self):
        fields = (self.ino, self.mode, self.uid, self.gid, self.nlink,
                  self.mtime, len(self.data), self.devmajor, self.devminor,
                  self.rdevmajor, self.rdevminor, len(self.name) + 1, 0)
        return MAGIC + b"".join(b"%08X" % (int(f) & 0xFFFFFFFF) for f in fields)

    def raw(self):
        out = self.header()
        name = self.name.encode() + b"\0"
        out += name + b"\0" * _pad(110 + len(name))
        out += self.data + b"\0" * _pad(len(self.data))
        return out


def read(data):
    """Return the list of records, trailer excluded."""
    records, pos = [], 0
    while pos + 110 <= len(data):
        if data[pos:pos + 6] != MAGIC:
            raise ValueError("no newc magic at offset %d" % pos)
        f = [int(data[pos + 6 + i * 8:pos + 14 + i * 8], 16) for i in range(13)]
        namesize, filesize = f[11], f[6]
        name = data[pos + 110:pos + 110 + namesize].rstrip(b"\0").decode(
            "utf-8", "replace")
        start = pos + 110 + namesize + _pad(110 + namesize)
        body = data[start:start + filesize]
        pos = start + filesize + _pad(filesize)
        if name == TRAILER:
            break
        records.append(Record(ino=f[0], mode=f[1], uid=f[2], gid=f[3],
                              nlink=f[4], mtime=f[5], devmajor=f[7],
                              devminor=f[8], rdevmajor=f[9], rdevminor=f[10],
                              name=name, data=body))
    return records


def write(records):
    out = b"".join(r.raw() for r in records)
    trailer = Record(name=TRAILER, nlink=1, mode=0)
    out += trailer.raw()
    return out + b"\0" * _pad(len(out))
