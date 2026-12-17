# Publication checklist for the next zip

Run these commands and controls in this order before you publish the next `OriginOS7-S20.zip`. Stop at the first refusal. Do not publish, flash or format anything after a refusal until the cause is fixed.

Set the two paths used below:

```sh
ZIP=out/OriginOS7-S20.zip
IMAGES=work/rebase
```

Fill the release fields in [DOWNLOAD.md](DOWNLOAD.md) and [RELEASE_NOTES.md](../releases/RELEASE_NOTES.md) only from the measured build output. A field marked `TO FILL` (à remplir) is not ready to publish.

## 1. Repository state

```sh
git fetch origin
git status --short --branch
git rev-parse HEAD origin/main
```

Expected:

- the working tree is clean;
- `git rev-parse HEAD` and `git rev-parse origin/main` print the same commit;
- the branch is `main`.

Any changed file or different commit stops the publication.

## 2. Documentation controls

```sh
bash tools/docs/check-route.sh
```

Expected:

- exit code `0`;
- no `[FAIL]` line;
- the last line is `ROUTE: OK - every document gives the order the installers take`.

```sh
sh tools/docs/check-sizes.sh
```

Expected:

- exit code `0`;
- no `[FAIL]` line;
- the last line is `58 passed, 0 failed` when no zip is passed.

```sh
sh tools/docs/check-sizes.sh "$ZIP"
```

Expected:

- exit code `0`;
- no `[FAIL]` line;
- the lines `[ OK ]  FLASH-INFO: partition 9437184000` and `[ OK ]  FLASH-INFO: image 9437184000`;
- the line `[ OK ]  check-super.sh in the zip expects 9437184000`;
- the last line is `63 passed, 0 failed`.

```sh
bash tools/docs/check-third-party.sh
```

Expected:

- exit code `0`;
- no `[FAIL]` line;
- the last line is `THIRD-PARTY: OK - 2 vendored file(s) match the inventory`.

The `[WARN]` lines for rows with no licence upstream are existing warnings. They do not fail the control.

Check local Markdown links and anchors:

```sh
python3 - <<'PY'
import os, re, urllib.parse
mds = []
for root, dirs, files in os.walk('.'):
    dirs[:] = [d for d in dirs if d not in ('.git', 'node_modules')]
    for name in files:
        if name.endswith('.md'):
            mds.append(os.path.join(root, name))
def slug(text):
    text = text.strip().lower().replace('`', '')
    text = re.sub(r'[^\w\s-]', '', text, flags=re.UNICODE)
    return re.sub(r'\s+', '-', text.strip())
anchors = {}
for md in mds:
    heads = set()
    inside = False
    for line in open(md, encoding='utf-8'):
        if line.strip().startswith('```'):
            inside = not inside
            continue
        if inside:
            continue
        m = re.match(r'^(#{1,6})\s+(.*?)\s*#*\s*$', line)
        if m:
            heads.add(slug(m.group(2)))
    anchors[os.path.normpath(md)] = heads
links = 0
broken = []
for md in mds:
    inside = False
    for lineno, line in enumerate(open(md, encoding='utf-8'), 1):
        if line.strip().startswith('```'):
            inside = not inside
            continue
        if inside:
            continue
        for m in re.finditer(r'!?\[[^\]]*\]\(([^)]+)\)', line):
            target = m.group(1).strip()
            if target.startswith('<'):
                target = target[1:-1]
            if re.match(r'^(https?:|mailto:|tel:)', target):
                continue
            links += 1
            path, _, anchor = target.partition('#')
            path = urllib.parse.unquote(path)
            dest = os.path.normpath(md) if not path else os.path.normpath(os.path.join(os.path.dirname(md), path))
            if not os.path.exists(dest):
                broken.append((md, lineno, target))
                continue
            if anchor and dest.endswith('.md') and anchor.lower() not in anchors.get(dest, set()):
                broken.append((md, lineno, target))
print('LINKS: %d Markdown file(s), %d local link(s), %d broken' % (len(mds), links, len(broken)))
for item in broken:
    print('  broken: %s:%d %s' % item)
raise SystemExit(1 if broken else 0)
PY
```

Expected:

- exit code `0`;
- one line of the form `LINKS: <N> Markdown file(s), <M> local link(s), 0 broken`;
- no `broken:` line.

## 2.1 FLASH-INFO.txt, the installer contract

`FLASH-INFO.txt` in the zip is not only a text for the user. Its first lines
are the machine-readable source of the expected sizes and of the release
version. `ci/build12.sh` writes them from the measured build; `ROM_VERSION`
(the workflow passes the release tag) sets `VERSION`.

```text
FORMAT=1
VERSION=<release version>
SUPER_PARTITION=9437184000
SUPER_IMAGE=<measured size of super.img>
GROUP_NAME=group_basic
GROUP_MAX=<group maximum: 9,432,989,696 on the S20 = SUPER_PARTITION - 4 MiB>
PARTITION_COUNT=5
PARTITION system <bytes>
PARTITION system_ext <bytes>
PARTITION product <bytes>
PARTITION vendor <bytes>
PARTITION odm <bytes>
```

The `PARTITION` sizes are the rounded sizes read back from the liblp table of
`super.img`. The five names are the five real logical partitions of the phone
(`tools/audit/devices.conf` line 17, `hw/partitions/device-layout.tsv`);
`vendor_dlkm` is not part of this table. The human-readable text follows the
machine block in the same file.

Who reads it, and when:

- `update-binary` reads `FLASH-INFO.txt` before the backup and before any write.
  It refuses the zip if `FORMAT` is not `1`, if `VERSION` is absent or invalid,
  if `SUPER_PARTITION` or `SUPER_IMAGE` is not numeric, or if `SUPER_IMAGE` is
  not the real size of `super.img` in the zip (`E1004`, nothing written).
- `check-super.sh` reads `FLASH-INFO.txt` and compares it with the phone and
  with the liblp table of `super.img`: `SUPER_PARTITION` must equal the real
  size of `/dev/block/by-name/super`; `SUPER_IMAGE` must equal the `EXPECTED`
  value filled by `ci/build12.sh`, the size of `super.img` in the zip, and the
  value announced in the text; `GROUP_NAME` must be `group_basic`;
  `GROUP_MAX` must equal the group maximum in the table; the liblp device
  `super` must be `SUPER_PARTITION`; the table must list exactly five
  partitions with the same names and byte sizes as the `PARTITION` lines, and
  their sum must not exceed `GROUP_MAX`.
- `install-logical.sh` validates the same fields again before the write of
  `super.img` and refuses if any value differs from the real super partition,
  the zip entry or the liblp table.

A missing or duplicate field, an unknown `FORMAT`, an absent or invalid
`VERSION`, a missing or extra partition name, a non-numeric or zero size, a sum
above `GROUP_MAX`, or any size that does not match the real phone or table
stops the installation before any write. Exit codes: `check-super.sh` uses
`13` (FLASH-INFO absent/invalid/unsupported), `14` (size differs from the real
super partition, the zip or the built image) and `15` (liblp table cannot be
read or differs from FLASH-INFO); `install-logical.sh` uses `47`, `48` and `49`
for the same three cases. `update-binary` also keeps `check-super.sh` exit code
`10` for a partition smaller than the image, `11` for no super partition and
`12` for an unreadable size.

The backup folder is unified: boot and dtbo are saved in
`/sdcard/OriginOS7-backup/`. `/tmp/OriginOS7-backup/` is used only when
`/sdcard` is not mounted (no `/sdcard` entry in `/proc/mounts`). The same rule
applies in `update-binary` and `install-logical.sh`.

The dry-run of the super builder prints the five-partition table without
writing a file and without calling `lpmake` (it still refuses when the five
rounded images do not fit the limit):

```sh
bash ci/make-super.sh --dry-run
```

Expected shape (the partition sizes are the 1 MiB-rounded sizes of the five
images in `out/`):

```text
DRY-RUN: no file written, no lpmake call
device super 9437184000 bytes
group group_basic maximum <bytes> bytes        # 9,432,989,696 on the S20
partitions 5
  system <bytes> bytes group group_basic
  system_ext <bytes> bytes group group_basic
  product <bytes> bytes group group_basic
  vendor <bytes> bytes group group_basic
  odm <bytes> bytes group group_basic
sum <bytes> bytes, limit 9437184000 bytes, free <bytes> bytes
```

Compare the five printed names with `hw/partitions/device-layout.tsv`: the
table must never list `vendor_dlkm`. For the real build, `ci/make-super.sh`
looks for `lpmake` first in `PATH`, then `assets/lpmake`, then the test double
`ci/rehearse/bin/lpmake`; a machine with the real tool in `PATH` never packs a
bench image. `lpdump`/`lpdumps` is looked for in the repository before `PATH`.
The workflow sets `LPM=/usr/local/bin/lpmake` and `LPD=/usr/local/bin/lpdumps`
so the real release uses the installed liblp tools; the tool and table reader
actually used are printed and written to the report. When no lpdump tool is
found, the table is still checked with `tools/super/lp-read.py`.

## 3. Zip identity

```sh
stat -c '%s %n' "$ZIP"
sha256sum "$ZIP"
md5sum "$ZIP"
unzip -l "$ZIP"
```

Expected:

- the zip size in bytes matches the `- Taille totale :` field in [DOWNLOAD.md](DOWNLOAD.md);
- the SHA256 matches the `- SHA256 :` field in [DOWNLOAD.md](DOWNLOAD.md) and the `sha256:` line of `docs/ZIP.txt`;
- the MD5 matches the `- MD5 :` field in [DOWNLOAD.md](DOWNLOAD.md);
- `unzip -l` shows the entries listed in [DOWNLOAD.md](DOWNLOAD.md): `super.img`, `boot.img`, `dtbo.img`, `META-INF/com/google/android/update-binary`, `META-INF/com/google/android/updater-script`, `install-logical.sh`, `check-super.sh`, `images.sha256` and `FLASH-INFO.txt`.

A missing or different value stops publication.

## 4. Preflight and zip audit

```sh
sh tools/audit/originos-preflight.sh "$ZIP" "$IMAGES"
```

Expected:

- exit code `0`;
- no `FAIL` line;
- the last lines are:

```text
RESULT: 8 PASS, 0 FAIL, 0 SKIP
VERDICT: PASS
```

The preflight accepts a zip only when its eight controls pass. It refuses the zip on any `FAIL` line, including an unresolved `NEEDED` name or a failed HIDL closure audit. The preflight reads `super.img` directly from the zip, streams the five partition slices and extracts the five EROFS trees in a temporary directory under `work/`; it does not rely on `IMAGES` or on temporary symlinks. An empty `IMAGES` directory is accepted (a missing directory prints a warning only). Control 3 runs the manifest size/SHA-256 check, the `NEEDED` closure and the HIDL closure audit on those extracted trees, using real files (hard links or copies), not symlinks. A `SKIP` line is not a proof and blocks publication.

Control 8, `installer`, compares the three installer scripts in the zip with the repository at the current commit: `META-INF/com/google/android/update-binary`, `install-logical.sh` and `check-super.sh`. It checks the size and SHA-256 of each one. `check-super.sh` is compared after the same `EXPECTED_BYTES` replacement that `ci/build12.sh` applies, and its `EXPECTED` value must equal `SUPER_IMAGE` in `FLASH-INFO.txt`. A stale or foreign script makes control 8 `FAIL` and names the zip entry. There is no legacy hash whitelist: every published zip must carry the current repository scripts. Control 8 also requires `FLASH-INFO.txt` with `FORMAT=1`, a valid `VERSION`, `SUPER_PARTITION=9437184000`, `SUPER_IMAGE` equal to the size of `super.img` in the zip, `GROUP_NAME=group_basic`, and `GROUP_MAX` plus the five `PARTITION` capacities equal to the real liblp table of that `super.img`.

```sh
bash tools/audit/audit-zip.sh "$ZIP" --deep
```

Expected:

- exit code `0`;
- no `[REFUS]` line;
- one `VERDICT: PASS - <N> check(s) passed, <N> warning(s)` line;
- warnings are allowed only when the release notes explain each one.

If `audit-zip.sh` prints `[REFUS]` or ends with `VERDICT: REFUS`, do not publish.

## 5. Release verification

```sh
bash tools/release/verify-zip.sh "$ZIP" --announced-size <bytes> --announced-sha256 <hex>
```

Replace `<bytes>` by the measured zip size and `<hex>` by the measured SHA256. Expected:

- exit code `0`;
- no `[REFUS]` line;
- the last line is `VERIFY: PASS - the zip, its metadata and the announcement agree`.

If the build already recorded the values in `docs/ZIP.txt`, run the same command without the two announcement options:

```sh
bash tools/release/verify-zip.sh "$ZIP"
```

Expected: the same `VERIFY: PASS` line and exit code `0`.

## 6. Self-tests before publication

```sh
bash tools/verify/all.sh --strict
```

Expected:

- exit code `0`;
- no `ÉCHEC` line;
- the summary shows `échecs    : 0`.

Do not publish when a test ends with `ÉCHEC`.

## 7. Fill the release fields

Only after every control above passes:

1. Fill the size, SHA256, MD5 and GoFile link in [DOWNLOAD.md](DOWNLOAD.md) and [RELEASE_NOTES.md](../releases/RELEASE_NOTES.md). Remove every `TO FILL` marker.
2. Fill the ROM contents, zip entries and preflight/audit results in both pages.
3. Run section 2 again and confirm that every control is still green.
4. Publish with `tools/release/publish-release.sh` and a new tag; never reuse a published tag.
5. Run `tools/release/check-release.sh --link <published link>` and confirm it ends with `CHECK: OK`.
