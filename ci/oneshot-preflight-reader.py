import io, sys

p = "tools/preflight/preflight.py"
s = io.open(p, encoding="utf-8").read()
if "import time\nimport zipfile" not in s:
    assert "import tempfile\nimport zipfile" in s
    s = s.replace("import tempfile\nimport zipfile", "import tempfile\nimport time\nimport zipfile", 1)

NEW_SHA = '''def image_sha(img, rel, size=0):
    """(sha256 or "", notes) of one file inside a packed EROFS image.

    The readers, in order: a read-only loop mount, then erofsfuse, then a
    fsck.erofs whole-image extraction. fsck.erofs 1.8.1 has no --path option
    (it exits with an error before writing anything), so it is not called that
    way. The notes say what happened, for the control message.
    """
    notes = []
    name = os.path.basename(rel)

    def resolve(root, path):
        for _ in range(8):
            if not os.path.islink(path):
                return path
            tgt = os.readlink(path)
            if tgt.startswith("/"):
                path = os.path.join(root, tgt.lstrip("/"))
            else:
                path = os.path.normpath(os.path.join(os.path.dirname(path), tgt))
        return ""

    def take_tree(root):
        for pre in ("", "system"):
            cand = resolve(root, os.path.join(root, pre, rel))
            if cand and os.path.isfile(cand):
                return file_sha(cand)
        return ""

    def take_walk(root):
        for base, _, files in os.walk(root):
            if name in files:
                cand = resolve(root, os.path.join(base, name))
                if cand and os.path.isfile(cand):
                    return file_sha(cand)
        return ""

    # 1. read-only loop mount
    mnt = tempfile.mkdtemp(prefix="preflight-mnt-")
    mounted = False
    try:
        r = subprocess.run(["sudo", "mount", "-o", "loop,ro", img, mnt],
                           capture_output=True, text=True, timeout=600)
        mounted = r.returncode == 0
        if mounted:
            sha = take_tree(mnt)
            if sha:
                notes.append("read after a loop mount")
                return sha, notes
            notes.append("loop mount of %s: %s is absent" % (name, rel))
        else:
            notes.append("mount: %s" % (r.stderr or r.stdout).strip()[:160])
    except (OSError, subprocess.SubprocessError) as exc:
        notes.append("mount: %s" % exc)
    finally:
        if mounted:
            subprocess.run(["sudo", "umount", mnt], capture_output=True, timeout=600)
        shutil.rmtree(mnt, ignore_errors=True)

    # 2. erofsfuse, no root and no kernel EROFS driver
    tool = shutil.which("erofsfuse")
    if tool:
        mnt = tempfile.mkdtemp(prefix="preflight-fuse-")
        proc = None
        try:
            proc = subprocess.Popen([tool, img, mnt], stdout=subprocess.DEVNULL,
                                    stderr=subprocess.PIPE, text=True)
            for _ in range(120):
                if proc.poll() is not None:
                    break
                if os.path.isdir(os.path.join(mnt, "etc")) or os.path.isdir(os.path.join(mnt, "system")):
                    break
                time.sleep(0.5)
            sha = take_tree(mnt) if proc.poll() is None else ""
            if sha:
                notes.append("read with erofsfuse")
                return sha, notes
            err = ""
            if proc.poll() is not None and proc.stderr:
                err = proc.stderr.read().strip().replace("\\n", " ")[:120]
            notes.append("erofsfuse: %s" % (err or "%s not found" % rel))
        except (OSError, subprocess.SubprocessError) as exc:
            notes.append("erofsfuse: %s" % exc)
        finally:
            if proc and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=10)
                except subprocess.SubprocessError:
                    proc.kill()
            for fu in ("fusermount3", "fusermount"):
                if shutil.which(fu):
                    subprocess.run([fu, "-u", mnt], capture_output=True, timeout=60)
                    break
            subprocess.run(["sudo", "umount", mnt], capture_output=True, timeout=60)
            shutil.rmtree(mnt, ignore_errors=True)

    # 3. fsck.erofs whole-image extraction (1.8.1 has no single-path option)
    tool = shutil.which("fsck.erofs")
    if tool:
        tmp = tempfile.mkdtemp(prefix="preflight-img-")
        try:
            p = subprocess.run(
                [tool, "-d", "2", "--force", "--extract=%s" % tmp, img],
                capture_output=True, text=True, timeout=1800)
            sha = take_walk(tmp)
            if sha:
                notes.append("read after fsck.erofs extraction")
                return sha, notes
            said = (p.stderr or p.stdout).strip().replace("\\n", " ")[:160]
            notes.append("fsck.erofs --extract: exit %d %s" % (p.returncode, said))
        except (OSError, subprocess.SubprocessError) as exc:
            notes.append("fsck.erofs: %s" % exc)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    else:
        notes.append("fsck.erofs is not installed")
    return "", notes
'''

a = s.index("def image_sha(img, rel, size=0):")
b = s.index("\n\ndef _system_image(ctx):", a)
s = s[:a] + NEW_SHA + s[b:]

old = '        why = "; ".join(notes_all[:1])\n'
assert old in s
s = s.replace(old, '        why = "; ".join(notes_all)\n', 1)

old = ('        if readable:\n'
       '            rep.add("C14", "FAIL", "%s is not in %s" % (", ".join(missing), os.path.basename(img)),\n')
new = ('        if readable:\n'
       '            rep.add("C14", "FAIL", "%s is not in %s (%s)" % (", ".join(missing),\n'
       '                    os.path.basename(img), why[:300]),\n')
assert old in s
s = s.replace(old, new, 1)

old = '        why = "; ".join(notes[:1])\n'
assert old in s
s = s.replace(old, '        why = "; ".join(notes)\n', 1)

old = ('        if "absent" in (why or ""):\n'
       '            rep.add("C15", "FAIL", "system/apex/%s is not in %s" % (APEX_NAME, os.path.basename(img)),\n')
new = ('        if "absent" in (why or ""):\n'
       '            rep.add("C15", "FAIL", "system/apex/%s is not in %s (%s)" % (APEX_NAME,\n'
       '                    os.path.basename(img), why[:300]),\n')
assert old in s
s = s.replace(old, new, 1)

io.open(p, "w", encoding="utf-8").write(s)
print("patched", p, len(s))
