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
- the last line is `54 passed, 0 failed` when no zip is passed.

```sh
sh tools/docs/check-sizes.sh "$ZIP"
```

Expected:

- exit code `0`;
- no `[FAIL]` line;
- the lines `[ OK ]  FLASH-INFO: partition 9437184000` and `[ OK ]  FLASH-INFO: image 9382658048`;
- the line `[ OK ]  check-super.sh in the zip expects 9382658048`;
- the last line is `59 passed, 0 failed`.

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
RESULT: 7 PASS, 0 FAIL, 0 SKIP
VERDICT: PASS
```

The preflight accepts a zip only when its seven controls pass. It refuses the zip on any `FAIL` line, including an unresolved `NEEDED` name or a failed HIDL closure audit. When `reports/hidl-closure.md` is present and `IMAGES` holds the extracted `system/` and `vendor/` trees, control 3 runs `tools/audit/hidl-closure.sh`; an unresolved `NEEDED` name makes control 3 `FAIL` and the verdict `FAIL`. When the report is absent, that external audit is skipped; the built-in `NEEDED` check still runs.

On the real release zip, the extracted trees must be present so control 3 does not print `SKIP`. A `SKIP` line is not a proof and blocks publication.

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
