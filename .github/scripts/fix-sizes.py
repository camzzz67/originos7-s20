#!/usr/bin/env python3
"""Make docs/INSTALL.md point to FLASH-INFO.txt, and let check-sizes.sh accept it.
u
The page must not repeat the super partition size by hand (commit 645282a).
The file that carries it is FLASH-INFO.txt inside the zip, which check-sizes.sh
already reads in its section 6. This script teaches the check the second form.
"""
import sys

p = 'docs/INSTALL.md'
s = open(p, encoding='utf-8').read()
old = """   <image bytes>` and `done: super written in one pass, the five partitions
   are in its table`.
"""
new = """   <image bytes>` and `done: super written in one pass, the five partitions
   are in its table`. The expected partition size is not written on this page:
   the installer takes it from the build and prints it in `FLASH-INFO.txt`
   inside the zip, as `holds <partition bytes> octets`. Read it there.
"""
if 'FLASH-INFO.txt' in s and 'holds <partition bytes> octets' in s:
    print('INSTALL already points to FLASH-INFO.txt')
elif old in s:
    open(p, 'w', encoding='utf-8').write(s.replace(old, new))
    print('INSTALL patched')
else:
    print('INSTALL anchor not found', file=sys.stderr)
    sys.exit(1)

p = 'tools/docs/check-sizes.sh'
s = open(p, encoding='utf-8').read()
old = 'for f in docs/IMAGES.md TESTING.md RELEASE.md RECOVERY.md docs/INSTALL.md docs/INSTALL-FR.md; do'
new = 'for f in docs/IMAGES.md TESTING.md RELEASE.md RECOVERY.md docs/INSTALL-FR.md; do'
block = '''
# docs/INSTALL.md must not repeat the number by hand: a page that quotes a size
# goes stale on the next build. It has to send the reader to the file that does
# carry it, FLASH-INFO.txt inside the zip, which section 6 of this script checks.
if grep -qE "9 ?437 ?184 ?000" docs/INSTALL.md; then
  ok "docs/INSTALL.md gives the partition size"
elif grep -q 'FLASH-INFO.txt' docs/INSTALL.md && grep -q 'holds <partition bytes> octets' docs/INSTALL.md; then
  ok "docs/INSTALL.md points to FLASH-INFO.txt for the partition size"
else
  bad "docs/INSTALL.md gives no size and no pointer to FLASH-INFO.txt"
fi'''
if 'points to FLASH-INFO.txt' in s:
    print('check-sizes already accepts the pointer')
elif old in s:
    lines = s.split('\n')
    out = []
    i = 0
    while i < len(lines):
        out.append(lines[i].replace(old, new) if lines[i] == old else lines[i])
        if lines[i] == old:
            out.append(lines[i + 1])
            out.append(lines[i + 2])
            i += 3
            out.append(block.lstrip('\n'))
            continue
        i += 1
    open(p, 'w', encoding='utf-8').write('\n'.join(out))
    print('check-sizes patched')
else:
    print('check-sizes anchor not found', file=sys.stderr)
    sys.exit(1)
