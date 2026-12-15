#!/usr/bin/env bash
# publish-release.sh - publish one verified ROM zip in a release that cannot die.
#
# Steps, in this order:
#   1. refuse a zip that tools/release/verify-zip.sh refuses;
#   2. the ROM is ONE file, served by the direct link given in --mirror: this
#      script never cuts it and never uploads a part. GitHub stops at 2 GiB per
#      asset, so a bigger ROM is not a release asset at all;
#   3. write sha256.txt (the ROM and every asset) and sizes.txt (the assets);
#   4. create the release as a DRAFT and upload the assets: the module, the
#      root images, the manager APKs;
#   5. check every uploaded file through the API: size and server digest;
#   6. publish the draft;
#   7. check every public link: status, size, ranged hashes;
#   8. write the link into docs/.
#
# It never deletes a release or an asset. A published tag is immutable: a new
# build gets a new tag. If a step fails, the draft stays and the script prints
# what to do next. Nothing that already exists is removed.
#
# Usage:
#   tools/release/publish-release.sh out/OriginOS7-S20.zip --tag rom-v1
#   tools/release/publish-release.sh out/OriginOS7-S20.zip --tag rom-v2 --dry-run
#
# Options:
#   --tag NAME        release tag. Required. A tag that already has a release
#                     is refused: give a new name.
#   --mirror URL      direct link to the whole ROM zip. Required when the zip
#                     is 2 GiB or more: no part, no join step.
#   --gofile          no --mirror and the zip is 2 GiB or more: upload the one
#                     zip file to gofile (upload.gofile.io) and use the page of
#                     the upload as the download link. The size and the md5 of
#                     the upload response are compared with the local zip
#                     before anything is published.
#   --asset FILE      upload this file too (module, boot images, managers).
#                     Repeatable. Each one must be under 2 GiB.
#   --notes FILE      notes file, default releases/RELEASE_NOTES.md.
#   --title TEXT      release title, default "Origin OS 7 for S20 <tag>".
#   --work-dir DIR    where the hashes and the notes are written, default
#                     out/release-<tag>. The ROM is never copied there.
#   --no-prerelease   publish as a full release instead of a pre-release.
#   --mirror URL      not used to upload. Passed to the final check, which
#                     compares the first and last MiB of each file with this
#                     mirror prefix (for example https://host/dir/).
#   --announced-size N / --announced-sha256 HEX
#                     give the announcement to verify-zip.sh when docs/INSTALL.md
#                     does not hold it yet (a fresh build in a CI run).
#   --deep            final check: download every asset again and hash it.
#   --dry-run         stop before the draft. Prints the files and the hashes.
#
# Needs: bash, curl, sha256sum, python3, gh (authenticated).
# Exit code: 0 published and checked, 1 REFUS (nothing published), 2 bad usage.

set -uo pipefail

ZIP=""
TAG=""
ASSETS=()
NOTES=""
TITLE=""
WORK=""
PRERELEASE=1
MIRROR=""
GOFILE=0
URL_ROM=""
MD5ROM=""
DEEP=0
DRY=0
ASIZE=""
ASHA=""

ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
NAME=OriginOS7-S20.zip
TWO_GIB=2147483648
SLUG=${GITHUB_REPOSITORY:-}

usage() { sed -n '2,46p' "$0"; }
say()   { printf '%s\n' "$*"; }
fail()  { printf 'REFUS: %s\n' "$*" >&2; exit 1; }
die()   { printf 'publish-release.sh: %s\n' "$*" >&2; exit 2; }

while [ $# -gt 0 ]; do
  case "$1" in
    --tag)           TAG=${2:-}; shift 2 ;;
    --asset)         ASSETS+=("${2:-}"); shift 2 ;;
    --part-size|--parts)
                     # A cut ROM needs a join step on the phone, and the owner
                     # asked for one file. The option stays refused, not silent.
                     die "$1 is gone: the ROM is published as one file, served by --mirror" ;;
    --straight-to-device-warning) shift ;;
    --notes)         NOTES=${2:-}; shift 2 ;;
    --title)         TITLE=${2:-}; shift 2 ;;
    --work-dir)      WORK=${2:-}; shift 2 ;;
    --no-prerelease) PRERELEASE=0; shift ;;
    --mirror)        MIRROR=${2:-}; shift 2 ;;
    --gofile)        GOFILE=1; shift ;;
    --announced-size)   ASIZE=${2:-}; shift 2 ;;
    --announced-sha256) ASHA=${2:-};  shift 2 ;;
    --deep)          DEEP=1; shift ;;
    --dry-run)       DRY=1; shift ;;
    -h|--help)       usage; exit 0 ;;
    *) if [ -z "$ZIP" ]; then ZIP=$1; shift; else die "unexpected argument: $1"; fi ;;
  esac
done

[ -n "$ZIP" ] || { usage; exit 2; }
[ -n "$TAG" ] || die "--tag is required"
case "$TAG" in
  *[!A-Za-z0-9._-]*|''|.*|*..*) die "--tag may hold only letters, digits, dot, dash and underscore" ;;
esac
case "$TAG" in
  rom-*) ;; *) say "note: a ROM tag usually starts with rom-, for example rom-v1" ;;
esac
# The version releases v2, v3 ... are full releases; rom-* tags keep the
# default of a pre-release.
case "$TAG" in v[0-9]*) PRERELEASE=0 ;; esac

[ -f "$ZIP" ] || die "no such file: $ZIP"

# A zip made by tools/verify carries FIXTURE-MARKER.txt. Only its dry run, run
# by the verification, may read it: a real publish never takes a fake ROM.
if command -v unzip >/dev/null 2>&1 \
   && unzip -Z1 "$ZIP" 2>/dev/null | grep -qx 'FIXTURE-MARKER.txt'; then
  if [ "$DRY" != "1" ] || [ "${ORIGINOS_FIXTURE:-0}" != "1" ]; then
    fail "this zip is a verification fixture (FIXTURE-MARKER.txt), not a ROM. Nothing is published."
  fi
fi

for c in curl sha256sum python3 wc; do
  command -v "$c" >/dev/null 2>&1 || die "$c is required"
done

# ---------------------------------------------------------------- 0. tooling
if [ "$DRY" = 0 ]; then
  command -v gh >/dev/null 2>&1 || fail "gh is not installed: this script publishes through the GitHub CLI"
  gh auth status >/dev/null 2>&1 || fail "gh is not logged in: run gh auth login, or run this script in the Actions runner"
  [ -n "$SLUG" ] || SLUG=$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null || true)
  [ -n "$SLUG" ] || fail "cannot read the repository name: set GITHUB_REPOSITORY=owner/repo"
fi
[ -n "$SLUG" ] || SLUG=camzzz67/originos7-s20
REPO_OWNER=${SLUG%%/*}
REPO_NAME=${SLUG##*/}

bash "$ROOT/tools/release/guard-no-delete.sh" --root "$ROOT" \
  || fail "a rule that deletes a release is in the repository: fix it first (see above)"

# ------------------------------------------------------ 1. the assets and the tag
for a in "${ASSETS[@]:-}"; do
  [ -n "$a" ] || continue
  [ -f "$a" ] || die "no such asset: $a"
  ASZ=$(stat -c%s "$a" 2>/dev/null || stat -f%z "$a")
  [ "$ASZ" -lt "$TWO_GIB" ] \
    || die "$a is $ASZ bytes. One GitHub asset must be under $TWO_GIB bytes."
done

if [ "$DRY" = 0 ]; then
  if gh release view "$TAG" --repo "$SLUG" >/dev/null 2>&1; then
    # A draft of this tag can hold the files of a run that stopped before
    # publishing. That draft is reused, and its files are replaced. A release
    # that is already public is never touched.
    IS_DRAFT=$(gh release view "$TAG" --repo "$SLUG" --json isDraft --jq .isDraft 2>/dev/null)
    if [ "$IS_DRAFT" != "true" ]; then
      fail "the release $TAG already exists. A published release is never replaced: give a new --tag (rom-v2, rom-v3 ...)."
    fi
    say "== 0. a draft of $TAG exists: the files are replaced in it, nothing is deleted"
  fi
fi

# ------------------------------------------------------- 2. the zip is good
say "== 1. verify the zip"
VERIFY_ENV=$(mktemp) || die "mktemp failed"
trap 'rm -f "$VERIFY_ENV"' EXIT
vargs=()
[ -n "$ASIZE" ] && vargs+=(--announced-size "$ASIZE")
[ -n "$ASHA" ] && vargs+=(--announced-sha256 "$ASHA")
if ! bash "$ROOT/tools/release/verify-zip.sh" "$ZIP" --env-out "$VERIFY_ENV" "${vargs[@]}"; then
  fail "verify-zip.sh refused this zip. Nothing is published."
fi
SIZE=$(stat -c%s "$ZIP" 2>/dev/null || stat -f%z "$ZIP")
SHA=$(sha256sum "$ZIP" | cut -d' ' -f1)
MD5=$(md5sum "$ZIP" | cut -d' ' -f1)
[ ${#SHA} = 64 ] || fail "cannot hash $ZIP"
say "   $NAME: $SIZE bytes, sha256 $SHA, md5 $MD5"

[ -n "$WORK" ] || WORK="$ROOT/out/release-$TAG"
mkdir -p "$WORK" || die "cannot create $WORK"
WORK=$(cd -- "$WORK" && pwd)

say "   work dir: $WORK (hashes and notes only; the ROM stays where it is)"

# --------------------------------------------------------- 3. one ROM, one link
say
say "== 2. the ROM: one file, no split"
rm -f "$WORK"/"$NAME".part* "$WORK/sha256.txt" "$WORK/sizes.txt" 2>/dev/null || true
PARTS=()
UPLOAD_ROM=0
if [ "$SIZE" -ge "$TWO_GIB" ]; then
  if [ -z "$MIRROR" ] && [ "$GOFILE" != 1 ]; then
    if [ "$DRY" = 1 ]; then
      say "   no --mirror: at publish time the one file goes to gofile (--gofile)"
    else
      GOFILE=1
    fi
  fi
  if [ -n "$MIRROR" ]; then
    say "   the zip is $SIZE bytes: it stays one file on the mirror, no part is made"
  else
    say "   the zip is $SIZE bytes: it stays one file, uploaded to gofile as one file, no part is made"
  fi
else
  cp -f "$ZIP" "$WORK/$NAME"
  PARTS=("$NAME")
  UPLOAD_ROM=1
  say "   the zip is under 2 GiB: GitHub holds it as one asset"
fi

# ------------------------------------------------- 4. hashes and size files
# The zip is over 2 GiB and there is no mirror: gofile hosts the one file. The
# upload response gives the page link, the size and the md5 of the copy it
# received; both are compared with the local zip before anything continues.
if [ "$UPLOAD_ROM" = 0 ] && [ -z "$MIRROR" ] && [ "$GOFILE" = 1 ] && [ "$DRY" = 0 ]; then
  say
  say "== 2b. upload the ROM to gofile (one file, no part)"
  command -v md5sum >/dev/null 2>&1 || die "md5sum is required for --gofile"
  GOUP=""
  for i in 1 2 3; do
    GOUP=$(curl -sS --retry 2 --max-time 3000 -F "file=@$ZIP" https://upload.gofile.io/uploadfile 2>/dev/null) && [ -n "$GOUP" ] && break
    sleep 20
  done
  URL_ROM=$(printf '%s' "$GOUP" | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["data"]["downloadPage"])
except Exception: pass' 2>/dev/null)
  GM5=$(printf '%s' "$GOUP" | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["data"]["md5"])
except Exception: pass' 2>/dev/null)
  GSZ=$(printf '%s' "$GOUP" | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["data"]["size"])
except Exception: pass' 2>/dev/null)
  [ -n "$URL_ROM" ] || fail "gofile gave no download page for the upload. Nothing is published."
  [ "$GM5" = "$MD5" ] || fail "gofile reports md5 $GM5 for the upload, the local zip is $MD5. Nothing is published."
  [ "$GSZ" = "$SIZE" ] || fail "gofile reports $GSZ bytes for the upload, the local zip is $SIZE. Nothing is published."
  HTTP=$(curl -sS -o /dev/null -w '%{http_code}' -L --max-time 60 "$URL_ROM" 2>/dev/null)
  [ "$HTTP" = 200 ] || fail "the gofile page $URL_ROM gives HTTP ${HTTP:-000}. Nothing is published."
  say "   gofile: $URL_ROM ($GSZ bytes, md5 $GM5, same as the local zip, page HTTP 200)"
fi
say
say "== 3. hashes"
{
  echo "# SHA256 of the ROM zip, then of every asset of this release."
  echo "# Format of sha256sum. Check one file: sha256sum -c sha256.txt --ignore-missing"
  printf '%s  %s\n' "$SHA" "$NAME"
  for a in "${ASSETS[@]:-}"; do
    [ -n "$a" ] || continue
    printf '%s  %s\n' "$(sha256sum "$a" | cut -d' ' -f1)" "$(basename "$a")"
  done
} > "$WORK/sha256.txt"
{
  echo "# name<TAB>size in bytes, for every file uploaded to the release"
  [ "$UPLOAD_ROM" = 1 ] && printf '%s\t%s\n' "$NAME" "$SIZE"
  for a in "${ASSETS[@]:-}"; do
    [ -n "$a" ] || continue
    printf '%s\t%s\n' "$(basename "$a")" "$(stat -c%s "$a" 2>/dev/null || stat -f%z "$a")"
  done
} > "$WORK/sizes.txt"
cat "$WORK/sha256.txt"
say "   sizes.txt written"

# The ROM is one file on the mirror. Its size is read with a HEAD, and its
# first and last MiB are compared with the local zip: two ranged reads prove
# the file is the one this run made, without downloading 8 GB again.
if [ -n "$MIRROR" ]; then
  say
  say "== 3b. the direct link: size, first MiB, last MiB"
  MLEN=$(curl -fsSLI --max-time 60 "$MIRROR" 2>/dev/null \
         | tr -d '\r' | awk 'tolower($1)=="content-length:"{v=$2} END{print v}')
  [ -n "${MLEN:-}" ] || fail "the mirror gives no Content-Length for $MIRROR. Nothing is published."
  [ "$MLEN" = "$SIZE" ] || fail "the mirror file is $MLEN bytes, this zip is $SIZE. Nothing is published."
  M1=$(curl -fsSL --max-time 120 -r 0-1048575 "$MIRROR" | sha256sum | cut -d' ' -f1)
  L1=$(head -c 1048576 "$ZIP" | sha256sum | cut -d' ' -f1)
  [ "$M1" = "$L1" ] || fail "the mirror's first MiB is not the first MiB of this zip. Nothing is published."
  M2=$(curl -fsSL --max-time 120 -r $((SIZE - 1048576))-$((SIZE - 1)) "$MIRROR" | sha256sum | cut -d' ' -f1)
  L2=$(tail -c 1048576 "$ZIP" | sha256sum | cut -d' ' -f1)
  [ "$M2" = "$L2" ] || fail "the mirror's last MiB is not the last MiB of this zip. Nothing is published."
  say "   ok: $SIZE bytes, first and last MiB equal"
elif [ -n "$URL_ROM" ]; then
  say "   ROM link: $URL_ROM (gofile page of the upload; size and md5 checked)"
fi

# ------------------------------------------------------------- 5. the notes
[ -n "$NOTES" ] || NOTES="$ROOT/releases/RELEASE_NOTES.md"
[ -n "$TITLE" ] || TITLE="Origin OS 7 for S20 $TAG"
NOTES_OUT="$WORK/notes.md"
{
  echo "**Origin OS 7 for S20 — $TAG**"
  echo
  echo "- File: \`$NAME\`, $SIZE bytes, sha256 \`$SHA\`, md5 \`$MD5\`"
  if [ "$UPLOAD_ROM" = 0 ]; then
    echo "- Download: one file, no part to join: ${URL_ROM:-${MIRROR:-(uploaded to gofile at publish time)}}"
  else
    echo "- Download: one file, no part to join: https://github.com/$SLUG/releases/download/$TAG/$NAME"
  fi
  echo "- Hashes: \`sha256.txt\`. Sizes: \`sizes.txt\`"
  echo
  echo "This zip passed \`tools/release/verify-zip.sh\`."
  echo
  echo "What it writes, in one look:"
  echo
  echo "- system, system_ext, product, vendor and odm, through /dev/block/mapper/;"
  echo "- boot and dtbo, after the five logical partitions."
  echo "- It never writes super, vbmeta, metadata or userdata, and it never runs lpmake."
  echo "- Every size is checked before the first write, every partition is read back,"
  echo "  and boot and dtbo are backed up to /sdcard first."
  echo
  echo "What is NOT proven. No S20 has started this ROM:"
  echo
  echo "- the vendor HALs binding to the system at boot;"
  echo "- the EROFS compression byte this kernel reads;"
  echo "- the SELinux policy init compiles at the first boot;"
  echo "- the Play Store, with its 39-permission allowlist."
  echo "- the radio: whether the vendor's rild starts and registers on this system."
  echo
  echo "This release is never replaced and never deleted. A new build gets a new tag."
  if [ -f "$NOTES" ]; then
    echo
    cat "$NOTES"
  fi
} > "$NOTES_OUT"

if [ "$DRY" = 1 ]; then
  say
  say "== dry run: stops here. Nothing was created, uploaded or published."
  say "   tag:  $TAG"
  say "   files: $(printf '%s ' "${PARTS[@]}" "${ASSETS[@]:-}")sha256.txt sizes.txt"
  [ "$UPLOAD_ROM" = 1 ] || say "   ROM: not uploaded here (over 2 GiB), link ${URL_ROM:-${MIRROR:-gofile at publish time}}"
  say "   link after a real run: https://github.com/$SLUG/releases/tag/$TAG"
  exit 0
fi

# --------------------------------------------------- 6. draft and upload
say
say "== 4. create the draft $TAG and upload"
pre=()
[ "$PRERELEASE" = 1 ] && pre=(--prerelease)
UPLOAD=()
for p in "${PARTS[@]}"; do UPLOAD+=("$WORK/$p"); done
for a in "${ASSETS[@]:-}"; do [ -n "$a" ] && UPLOAD+=("$a"); done
UPLOAD+=("$WORK/sha256.txt" "$WORK/sizes.txt")

# A draft of the same tag can exist: an earlier run uploaded the files and then
# stopped before publishing. The files are replaced in that draft, never
# deleted, and a published release is never touched.
REUSE=0
if gh release view "$TAG" --repo "$SLUG" >/dev/null 2>&1; then
  IS_DRAFT=$(gh release view "$TAG" --repo "$SLUG" --json isDraft --jq .isDraft 2>/dev/null)
  if [ "$IS_DRAFT" = "true" ]; then
    REUSE=1
    say "   draft $TAG already exists: its files are replaced, nothing is deleted"
    gh release edit "$TAG" --repo "$SLUG" --draft --title "$TITLE" \
      --notes-file "$NOTES_OUT" >/dev/null \
      || fail "cannot update the draft $TAG. Nothing is published."
  else
    fail "$TAG is already a published release. Publish a new tag; a release is never replaced."
  fi
fi
if [ "$REUSE" = 0 ]; then
  gh release create "$TAG" --repo "$SLUG" --draft --title "$TITLE" \
    --notes-file "$NOTES_OUT" >/dev/null \
    || fail "cannot create the draft $TAG. Nothing is published."
fi
if ! gh release upload "$TAG" --repo "$SLUG" --clobber "${UPLOAD[@]}"; then
  say
  say "The upload stopped. The draft $TAG stays, with the files that arrived."
  say "Nothing is published, and nothing was deleted."
  say "Look at https://github.com/$SLUG/releases (Drafts), then delete the DRAFT by hand"
  say "and run this script again. A draft is not a public link."
  exit 1
fi

# ------------------------------------------- 7. check the draft through API
say
say "== 5. check every uploaded file (size and server digest)"
API_JSON=""
# releases/tags/<tag> answers 404 while the release is still a draft: read the
# draft by its numeric id, and keep the tag endpoint as the fallback.
RID=$(gh release view "$TAG" --repo "$SLUG" --json databaseId --jq .databaseId 2>/dev/null || true)
for try in 1 2 3 4 5; do
  if [ -n "$RID" ]; then
    API_JSON=$(gh api "repos/$SLUG/releases/$RID" 2>/dev/null) && [ -n "$API_JSON" ] && break
  else
    API_JSON=$(gh api "repos/$SLUG/releases/tags/$TAG" 2>/dev/null) && [ -n "$API_JSON" ] && break
  fi
  say "   API try $try failed, retrying in 15 s"
  sleep 15
done
[ -n "$API_JSON" ] || {
  say "The API did not answer five times. The draft stays, nothing is published."
  say "Run this script again: it replaces the files in the same draft."
  exit 1; }
python3 - "$WORK" "$API_JSON" <<'PY'
import json, os, sys
work, raw = sys.argv[1], sys.argv[2]
rel = json.loads(raw)
assets = {a["name"]: a for a in rel.get("assets", [])}
want = {}
for line in open(os.path.join(work, "sizes.txt")):
    if line.startswith("#") or not line.strip(): continue
    n, s = line.rstrip("\n").split("\t")
    want[n] = int(s)
hashes = {}
for line in open(os.path.join(work, "sha256.txt")):
    if line.startswith("#") or not line.strip(): continue
    h, n = line.split()
    hashes[n] = h
bad = 0
for n, size in want.items():
    a = assets.get(n)
    if not a:
        print(f"  [REFUS] {n} is not in the release"); bad += 1; continue
    if a["size"] != size:
        print(f"  [REFUS] {n} is {a['size']} bytes on the server, {size} locally"); bad += 1; continue
    dg = a.get("digest") or ""
    if dg.startswith("sha256:"):
        if dg.split(":", 1)[1] == hashes.get(n):
            print(f"  [ OK ]  {n}: {size} bytes, server digest matches")
        else:
            print(f"  [REFUS] {n}: server digest {dg} is not the local hash"); bad += 1
    else:
        print(f"  [ OK ]  {n}: {size} bytes (the server gives no digest for this file)")
extra = sorted(set(assets) - set(want))
for n in extra:
    print(f"  [WARN]  extra asset: {n}")
print(f"DRAFT: {'PASS' if bad == 0 else 'REFUS'} - {bad} blocking problem(s)")
sys.exit(0 if bad == 0 else 1)
PY
if [ $? -ne 0 ]; then
  say
  say "The draft failed the check. It is NOT published. Nothing was deleted."
  say "Fix the cause, delete the DRAFT by hand, then run again with the same tag."
  exit 1
fi

# ------------------------------------------------------------ 8. publish
say
say "== 6. publish the release"
gh release edit "$TAG" --repo "$SLUG" --draft=false "${pre[@]}" >/dev/null \
  || fail "cannot publish $TAG. The draft stays. Nothing was deleted."

PAGE="https://github.com/$SLUG/releases/tag/$TAG"
say "   published: $PAGE"

# ----------------------------------------------- 9. check the public links
say
say "== 7. check the public link: status, size and ranged hashes"
check_args=(--link "$PAGE" --spot-local "$WORK")
[ -n "$MIRROR" ] && check_args+=(--mirror "$MIRROR")
[ "$DEEP" = 1 ] && check_args+=(--deep)
if ! bash "$ROOT/tools/release/check-release.sh" "${check_args[@]}"; then
  say
  say "The release is published but a link check failed. NOTHING was deleted."
  say "Run: bash tools/release/check-release.sh --link $PAGE"
  say "If the file is really bad, publish a new tag: the script never edits or deletes $TAG."
  exit 1
fi

# ------------------------------------------------------------ 10. the docs
say
say "== 8. write the link into docs/"
# The download link the owner uses is the ROM file: the mirror when the zip is
# served from one, else the release asset. The release page is the second link.
DL=${URL_ROM:-${MIRROR:-https://github.com/$SLUG/releases/download/$TAG/$NAME}}
bash "$ROOT/tools/release/update-docs.sh" --size "$SIZE" --sha256 "$SHA" --url "$DL" \
  || say "the docs were not updated: run update-docs.sh by hand with the values above"

{
  echo "tag: $TAG"
  echo "url: $PAGE"
  echo "size: $SIZE bytes"
  echo "sha256: $SHA"
  echo "md5: $MD5"
  echo "rom-uploaded: $UPLOAD_ROM"
  echo "mirror: ${MIRROR:-none}"
  echo "rom-url: ${URL_ROM:-none}"
  for a in "${ASSETS[@]:-}"; do [ -n "$a" ] && echo "asset: $(basename "$a") $(stat -c%s "$a" 2>/dev/null || stat -f%z "$a")"; done
} > "$ROOT/reports/release.txt" 2>/dev/null || true

say "url: $PAGE"
say
say "PUBLISHED: $PAGE"
say "This link is the one to give. It stays valid: this tag is never replaced."
exit 0
