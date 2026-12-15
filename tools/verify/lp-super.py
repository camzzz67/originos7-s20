#!/usr/bin/env python3
"""Read the liblp table of a super image and report what a mount would see.

Called by tools/verify/check-super.sh; not meant to be run alone.

It reads the metadata only. It never writes the image, never flashes anything,
and it works the same on a raw image and on a sparse one: for a sparse image it
follows the sparse chunk map, so it never expands a 9 GiB file on disk.

Exit codes:
  0  the table is consistent and every expected partition is there
  1  bad usage
  2  the header or the metadata cannot be read (bad magic, bad checksum, cut)
  3  an expected partition is absent
  4  a size goes past its group or the device, or two partitions overlap
  5  the sparse format is not one this reader supports

The structures follow system/core/fs_mgr/liblp/include/liblp/metadata_format.h
(Android 15, metadata major version 10):

    4096    geometry, first copy (52 bytes, zero padded to 4096)
    8192    geometry, second copy
    12288   metadata slot 0, 16384 slot 1, ... then the backup copies
"""

import hashlib
import os
import struct
import sys

SPARSE_MAGIC = 0xED26FF3A
GEOM_MAGIC = 0x616C4467
HDR_MAGIC = 0x414C5030
SECTOR = 512
GEOM_AT = 4096
GEOM_SECOND = 8192
METADATA_AT = 12288

ATTRS = ((1, "readonly"), (2, "slot-suffixed"), (4, "updated"), (8, "disabled"))
EXTENT_LINEAR = 0
EXTENT_ZERO = 1


class Unsupported(Exception):
    """The sparse format is not one this reader knows."""


def sha(data):
    return hashlib.sha256(data).digest()


class Sparse:
    """The logical image behind a sparse file: block map, no expansion."""

    def __init__(self, path):
        self.path = path
        self.f = open(path, 'rb')
        self.chunks = []          # (out_blk, nblk, kind, file_off, fill)
        head = self.f.read(28)
        if len(head) < 28:
            raise Unsupported('the sparse header is cut')
        (magic, major, minor, fhdr, chdr, blk, total_blks, total_chunks,
         checksum) = struct.unpack('<IHHHHIIII', head)
        if magic != SPARSE_MAGIC:
            raise Unsupported('no sparse magic')
        if major != 1 or minor != 0:
            raise Unsupported('sparse version %d.%d is not supported' % (major, minor))
        if fhdr < 28 or chdr < 12 or blk == 0:
            raise Unsupported('the sparse header is not credible')
        self.blk = blk
        self.size = total_blks * blk
        off = fhdr
        out = 0
        for i in range(total_chunks):
            self.f.seek(off)
            raw = self.f.read(chdr)
            if len(raw) < 12:
                raise Unsupported('chunk %d is cut' % i)
            ctype, _res, nblk, total = struct.unpack('<HHII', raw[:12])
            if total < chdr:
                raise Unsupported('chunk %d has a bad size' % i)
            body = off + chdr
            if ctype == 0xCAC1:                       # raw
                self.chunks.append((out, nblk, 'raw', body, None))
            elif ctype == 0xCAC2:                     # fill: one 4-byte pattern
                self.f.seek(body)
                fill = self.f.read(4)
                if len(fill) < 4:
                    raise Unsupported('chunk %d is cut' % i)
                self.chunks.append((out, nblk, 'fill', 0, fill))
            elif ctype == 0xCAC3:                     # don't care: zeros
                self.chunks.append((out, nblk, 'zero', 0, None))
            elif ctype == 0xCAC4:                     # crc32: no image data
                pass
            else:
                raise Unsupported('chunk type 0x%04X is not supported' % ctype)
            out += nblk
            off += total

    def read(self, offset, size):
        """Return size bytes of the logical image at offset."""
        if offset + size > self.size:
            size = max(0, self.size - offset)
        out = bytearray(size)
        if not size:
            return bytes(out)
        end = offset + size
        for out_blk, nblk, kind, file_off, fill in self.chunks:
            start = out_blk * self.blk
            stop = start + nblk * self.blk
            if stop <= offset or start >= end:
                continue
            lo = max(offset, start)
            hi = min(end, stop)
            if kind == 'raw':
                self.f.seek(file_off + (lo - start))
                out[lo - offset:hi - offset] = self.f.read(hi - lo)
            elif kind == 'fill':
                pattern = (fill * ((hi - lo) // 4 + 1))[:hi - lo]
                out[lo - offset:hi - offset] = pattern
        return bytes(out)


class Raw:
    def __init__(self, path):
        self.path = path
        self.f = open(path, 'rb')
        self.size = os.path.getsize(path)

    def read(self, offset, size):
        self.f.seek(offset)
        return self.f.read(size)


def fail(code, msg, problems=None):
    for p in problems or []:
        print('PROBLEM: ' + p)
    print('lp-super: ' + msg, file=sys.stderr)
    sys.exit(code)


def parse_geometry(blob, at):
    if len(blob) < 52:
        raise ValueError('geometry at %d is cut' % at)
    magic, struct_size = struct.unpack_from('<II', blob, 0)
    if magic != GEOM_MAGIC:
        raise ValueError('no geometry magic at %d' % at)
    if struct_size != 52:
        raise ValueError('geometry struct_size is %d, want 52' % struct_size)
    body = bytearray(blob[:52])
    body[8:40] = b'\0' * 32
    if blob[8:40] != sha(bytes(body)):
        raise ValueError('geometry checksum does not match')
    max_size, slots, block = struct.unpack_from('<III', blob, 40)
    if max_size == 0 or slots == 0 or block == 0:
        raise ValueError('geometry gives a zero size, slot count or block size')
    return {'max_size': max_size, 'slots': slots, 'block': block}


def parse_metadata(blob, at):
    """One metadata copy at blob[at]: header, tables, descriptors."""
    if len(blob) < at + 128:
        raise ValueError('the metadata header is cut')
    magic, major, minor, header_size = struct.unpack_from('<IHHI', blob, at)
    if magic != HDR_MAGIC:
        raise ValueError('no metadata header magic')
    if major != 10:
        raise ValueError('metadata major version is %d, want 10' % major)
    if header_size < 128:
        raise ValueError('header_size is %d, want at least 128' % header_size)
    head = bytearray(blob[at:at + header_size])
    head[12:44] = b'\0' * 32
    if blob[at + 12:at + 44] != sha(bytes(head)):
        raise ValueError('header checksum does not match')
    tables_size = struct.unpack_from('<I', blob, at + 44)[0]
    tables = blob[at + header_size:at + header_size + tables_size]
    if len(tables) != tables_size:
        raise ValueError('the tables are cut')
    if tables_size and blob[at + 48:at + 80] != sha(tables):
        raise ValueError('tables checksum does not match')
    desc = [struct.unpack_from('<III', blob, at + 80 + 12 * i) for i in range(4)]
    return {'major': major, 'minor': minor, 'header_size': header_size,
            'tables_size': tables_size, 'tables': tables, 'desc': desc}


def parse_tables(tables, desc):
    part_d, ext_d, grp_d, bdev_d = desc
    for name, (off, num, size) in (('partition', part_d), ('extent', ext_d),
                                   ('group', grp_d), ('block device', bdev_d)):
        if num and (size == 0 or off + num * size > len(tables)):
            raise ValueError('the %s table runs past the tables block' % name)

    def entries(d):
        off, num, size = d
        return [tables[off + i * size:off + (i + 1) * size] for i in range(num)]

    groups = []
    for e in entries(grp_d):
        name, flags, maximum = struct.unpack_from('<36sIQ', e, 0)
        groups.append({'name': name.split(b'\0')[0].decode('ascii', 'replace'),
                       'flags': flags, 'maximum': maximum})
    extents = []
    for e in entries(ext_d):
        sectors, ttype, tdata, tsource = struct.unpack_from('<QIQI', e, 0)
        extents.append({'sectors': sectors, 'type': ttype,
                        'data': tdata, 'source': tsource})
    devices = []
    for e in entries(bdev_d):
        first, align, aoff, dsize, pname, flags = struct.unpack_from('<QIIQ36sI', e, 0)
        devices.append({'first_logical_sector': first, 'alignment': align,
                        'alignment_offset': aoff, 'size': dsize,
                        'name': pname.split(b'\0')[0].decode('ascii', 'replace'),
                        'flags': flags})
    parts = []
    for e in entries(part_d):
        pname, attrs, first, num, group = struct.unpack_from('<36sIIII', e, 0)
        mine = extents[first:first + num]
        if first + num > len(extents):
            raise ValueError('a partition points past the extent table')
        parts.append({'name': pname.split(b'\0')[0].decode('ascii', 'replace'),
                      'attributes': attrs, 'first_extent': first,
                      'num_extents': num, 'group_index': group,
                      'size': sum(x['sectors'] for x in mine) * SECTOR,
                      'extents': mine})
    return {'groups': groups, 'extents': extents, 'devices': devices,
            'partitions': parts}


def load(path, head):
    """Return (reader, geometry, metadata, source) for an image or a prefix."""
    if not os.path.isfile(path):
        fail(1, 'no such file: %s' % path)
    with open(path, 'rb') as f:
        first = f.read(4)
    try:
        if first[:4] == struct.pack('<I', SPARSE_MAGIC):
            reader = Sparse(path)
            how = 'sparse'
        else:
            reader = Raw(path)
            how = 'raw'
    except Unsupported as exc:
        fail(5, str(exc))
    except OSError as exc:
        fail(2, 'cannot read %s: %s' % (path, exc.strerror))

    if head and reader.size > head:
        # Only the first head bytes are on disk. Say so, and do not compare a
        # partition against a device size that is not here.
        reader.size = head

    geom_one = reader.read(GEOM_AT, 52)
    geom_two = reader.read(GEOM_SECOND, 52)
    try:
        geo = parse_geometry(geom_one, GEOM_AT)
        try:
            other = parse_geometry(geom_two, GEOM_SECOND)
        except ValueError as exc:
            raise ValueError('the second geometry copy is not usable: %s' % exc)
        if other != geo:
            raise ValueError('the two geometry copies disagree')
    except ValueError as exc:
        fail(2, 'the geometry cannot be read: %s' % exc)

    span = max(geo['max_size'], 65536) * geo['slots'] * 2
    blob = reader.read(METADATA_AT, span)
    tried = []
    for slot in range(geo['slots']):
        for kind, at in (('primary', slot * geo['max_size']),
                         ('backup', (geo['slots'] + slot) * geo['max_size'])):
            try:
                meta = parse_metadata(blob, at)
                tables = parse_tables(meta['tables'], meta['desc'])
                return reader, geo, meta, tables, how, '%s slot %d' % (kind, slot)
            except ValueError as exc:
                tried.append('%s slot %d: %s' % (kind, slot, exc))
    fail(2, 'no metadata copy can be read', ['metadata ' + t for t in tried])


def main(argv):
    path = ''
    expect = ['system', 'vendor', 'product', 'system_ext', 'odm', 'vendor_dlkm']
    head = 0
    i = 1
    while i < len(argv):
        a = argv[i]
        if a == '--expect':
            i += 1
            expect = [x for x in argv[i].split(',') if x] if i < len(argv) else []
        elif a == '--head':
            i += 1
            try:
                head = int(argv[i])
            except (IndexError, ValueError):
                fail(1, '--head needs a byte count')
        elif a.startswith('-'):
            fail(1, 'unknown option: %s' % a)
        elif not path:
            path = a
        else:
            fail(1, 'unexpected argument: %s' % a)
        i += 1
    if not path:
        fail(1, 'usage: lp-super.py SUPER.IMG [--expect a,b,c] [--head BYTES]')

    reader, geo, meta, tables, how, source = load(path, head)
    problems = []
    print('image      %s (%s)' % (path, how))
    print('device     %d bytes%s' % (reader.size,
                                     ' (only the first bytes were given)' if head else ''))
    print('metadata   version %d.%d, header %d bytes, tables %d bytes, from the %s'
          % (meta['major'], meta['minor'], meta['header_size'],
             meta['tables_size'], source))
    print('metadata   max size %d bytes, %d slot(s), logical block %d bytes'
          % (geo['max_size'], geo['slots'], geo['block']))
    print('partitions %d, extents %d, groups %d, block devices %d'
          % (len(tables['partitions']), len(tables['extents']),
             len(tables['groups']), len(tables['devices'])))
    for d in tables['devices']:
        print('block device %s: %d bytes, first logical sector %d'
              % (d['name'], d['size'], d['first_logical_sector']))
    for g in tables['groups']:
        print('group      %-10s flags %d maximum %d' % (g['name'], g['flags'],
                                                        g['maximum']))

    linear = []
    for p in tables['partitions']:
        gname = ''
        if p['group_index'] < len(tables['groups']):
            gname = tables['groups'][p['group_index']]['name']
        elif tables['groups']:
            problems.append('%s names group %d, which does not exist'
                            % (p['name'], p['group_index']))
        flags = [name for bit, name in ATTRS if p['attributes'] & bit]
        first = 0
        for e in p['extents']:
            if e['type'] == EXTENT_LINEAR:
                first = min(first or e['data'], e['data'])
                linear.append((p['name'], e['data'], e['sectors']))
        print('partition  %-12s %10d bytes  group %-6s at sector %-8d attrs %s'
              % (p['name'], p['size'], gname or '-', first,
                 ','.join(flags) if flags else '-'))

    have = {p['name']: p for p in tables['partitions']}
    for name in expect:
        if name not in have:
            problems.append('%s is not in the table' % name)
    missing = [n for n in expect if n not in have]

    total = sum(p['size'] for p in tables['partitions'])
    by_group = {}
    for p in tables['partitions']:
        if p['group_index'] < len(tables['groups']):
            g = tables['groups'][p['group_index']]
            by_group[g['name']] = by_group.get(g['name'], 0) + p['size']
    for g in tables['groups']:
        used = by_group.get(g['name'], 0)
        if g['maximum'] and used > g['maximum']:
            problems.append('group %s holds %d bytes, its maximum is %d'
                            % (g['name'], used, g['maximum']))
        elif g['maximum']:
            print('group      %-10s %d of %d bytes used' % (g['name'], used,
                                                            g['maximum']))
    if not head:
        for p in tables['partitions']:
            for e in p['extents']:
                if e['type'] != EXTENT_LINEAR:
                    continue
                end = (e['data'] + e['sectors']) * SECTOR
                if end > reader.size:
                    problems.append('%s runs to byte %d, past the device (%d)'
                                    % (p['name'], end, reader.size))

    for a in range(len(linear)):
        an, astart, alen = linear[a]
        for b in range(a + 1, len(linear)):
            bn, bstart, blen = linear[b]
            if astart < bstart + blen and bstart < astart + alen:
                problems.append('%s and %s overlap at sectors %d..%d'
                                % (an, bn, max(astart, bstart),
                                   min(astart + alen, bstart + blen)))

    print('total      %d bytes in %d logical partition(s)' % (total, len(linear) and
                                                             len(tables["partitions"])))
    if problems:
        for p in problems:
            print('PROBLEM: ' + p)
        overrun = [p for p in problems if 'holds' in p or 'past the device' in p
                   or 'overlap' in p]
        if overrun:
            fail(4, 'the table does not fit the device or the group')
        if missing:
            fail(3, 'expected partition(s) absent: %s' % ', '.join(missing))
        fail(4, 'the table is not consistent')

    if expect:
        print('TABLE OK: %s present in %s' % (', '.join(expect), how))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
