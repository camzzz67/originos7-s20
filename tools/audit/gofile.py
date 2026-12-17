#!/usr/bin/env python3
"""GoFile link resolver for the current GoFile API.

The public API now expects a guest account token plus an X-Website-Token
header.  The header is produced by the site script /js/wt.obf.js with the
same User-Agent and language sent in the request.  This module mints a guest
token, fetches that script, evaluates generateWT with Node.js when it is
available, and returns the direct download link with the file metadata.

When the API or the script cannot be reached, the resolver can build the
direct link from local publish metadata (GOFILE_METADATA, work/out/publish,
releases); this is the offline fallback used by the bench and by hosts where
the API is down.

Offline use: point GOFILE_API_BASE and GOFILE_SITE_BASE at a local server
that serves the same JSON responses and wt.obf.js (see
tools/audit/fixtures/gofile-bench-server.py).

Usage:
  python3 tools/audit/gofile.py https://gofile.io/d/HnabzqPZ [--json]
"""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.request
from urllib.parse import parse_qsl, quote, urlencode, urlsplit, urlunsplit, parse_qs

USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) verify-release/1"
BROWSER_LANGUAGE = "en-US"
DEFAULT_API_BASE = "https://api.gofile.io"
DEFAULT_SITE_BASE = "https://gofile.io"

_NODE_HARNESS = r"""
const fs = require('fs');
const vm = require('vm');
const code = fs.readFileSync(0, 'utf8');
const token = process.env.GF_TOKEN || '';
const ua = process.env.GF_UA || 'Mozilla/5.0';
const bl = process.env.GF_BL || 'en-US';
let webcrypto = null;
try { webcrypto = require('crypto').webcrypto; } catch (e) {}
const ctx = {
  window: {}, globalThis: {}, navigator: { userAgent: ua, language: bl, platform: 'Linux x86_64' },
  document: {}, location: { hostname: 'gofile.io' },
  performance: { now: () => 1 }, Date: Date, Math: Math, console: { log: () => {}, warn: () => {}, error: () => {} },
  TextEncoder: TextEncoder, TextDecoder: TextDecoder, crypto: webcrypto
};
ctx.window = ctx; ctx.globalThis = ctx;
vm.runInNewContext(code, ctx, { timeout: 5000 });
if (typeof ctx.generateWT !== 'function') {
  process.stderr.write('wt.obf.js did not define generateWT\n');
  process.exit(1);
}
const out = ctx.generateWT(token);
if (typeof out === 'string') {
  process.stdout.write(out);
} else if (out && typeof out.then === 'function') {
  out.then((v) => process.stdout.write(String(v))).catch((e) => {
    process.stderr.write(String(e) + '\n'); process.exit(1);
  });
} else {
  process.stdout.write(String(out));
}
""".strip()


class GoFileError(Exception):
    pass


def _open_json(url, method="GET", headers=None, body=None, timeout=20.0):
    h = {"User-Agent": USER_AGENT, "Accept": "application/json"}
    for k, v in (headers or {}).items():
        h[k] = v
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        h.setdefault("Content-Type", "application/json")
    req = urllib.request.Request(url, data=data, headers=h, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read()
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            obj = json.loads(raw.decode("utf-8", "replace"))
        except ValueError:
            raise GoFileError("HTTP %d from %s" % (e.code, url.split("?", 1)[0]))
        raise GoFileError("HTTP %d, status %r" % (e.code, obj.get("status")))
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        raise GoFileError("cannot reach %s: %s" % (url.split("?", 1)[0], e))
    try:
        return json.loads(raw.decode("utf-8", "replace"))
    except ValueError as e:
        raise GoFileError("invalid JSON from %s: %s" % (url.split("?", 1)[0], e))


def _http_text(url, timeout=20.0):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        raise GoFileError("HTTP %d from %s" % (e.code, url.split("?", 1)[0]))
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        raise GoFileError("cannot reach %s: %s" % (url.split("?", 1)[0], e))


def generate_website_token(token, site_base=None, timeout=20.0):
    """Return the X-Website-Token for one account token."""
    preset = os.environ.get("GOFILE_WT", "")
    if preset:
        return preset
    base = (site_base or os.environ.get("GOFILE_SITE_BASE") or DEFAULT_SITE_BASE).rstrip("/")
    script = _http_text(base + "/js/wt.obf.js", timeout=timeout)
    node = shutil.which("node")
    if not node:
        raise GoFileError("Node.js is required to evaluate GoFile /js/wt.obf.js "
                          "(or set GOFILE_WT); API resolution skipped")
    env = dict(os.environ)
    env.update({"GF_TOKEN": token, "GF_UA": USER_AGENT, "GF_BL": BROWSER_LANGUAGE})
    try:
        proc = subprocess.run([node, "-e", _NODE_HARNESS], input=script,
                              capture_output=True, text=True, timeout=15, env=env)
    except (OSError, subprocess.SubprocessError) as e:
        raise GoFileError("Node.js could not evaluate wt.obf.js: %s" % e)
    if proc.returncode != 0 or not proc.stdout.strip():
        err = (proc.stderr or proc.stdout or "").strip().splitlines()
        raise GoFileError("wt.obf.js failed: %s" % (err[-1] if err else "no output"))
    return proc.stdout.strip()


def _mint_guest(api_base, timeout):
    obj = _open_json(api_base + "/accounts", method="POST", body={}, timeout=timeout)
    if obj.get("status") != "ok":
        raise GoFileError("GoFile accounts returned status %r" % obj.get("status"))
    data = obj.get("data") or {}
    token = data.get("token") or data.get("guestToken")
    if not token:
        raise GoFileError("GoFile accounts returned no token")
    return token


def _pick_files(data):
    files = []
    if data.get("type") == "file" and data.get("link"):
        files.append(data)
    children = data.get("children") or {}
    if isinstance(children, dict):
        children = list(children.values())
    if isinstance(children, list):
        for child in children:
            if isinstance(child, dict) and child.get("type") == "file" and child.get("link"):
                files.append(child)
    return files


def _with_token(link, token):
    if not token:
        return link
    if "accountToken=" in link:
        return link
    sep = "&" if "?" in link else "?"
    return link + sep + "accountToken=" + quote(token)


def _resolve_api(cid, api_base, site_base, timeout):
    token = None
    last_err = None
    for attempt in range(2):
        token = _mint_guest(api_base, timeout)
        wt = generate_website_token(token, site_base=site_base, timeout=timeout)
        query = urlencode({
            "page": "1", "pageSize": "100",
            "sortField": "name", "sortDirection": "1",
        })
        url = "%s/contents/%s?%s" % (api_base, quote(cid), query)
        headers = {
            "Authorization": "Bearer " + token,
            "X-Website-Token": wt,
            "X-BL": BROWSER_LANGUAGE,
            "User-Agent": USER_AGENT,
            "Origin": "https://gofile.io",
            "Referer": "https://gofile.io/d/" + cid,
        }
        try:
            obj = _open_json(url, headers=headers, timeout=timeout)
        except GoFileError as e:
            last_err = e
            if attempt == 0 and ("401" in str(e) or "403" in str(e)):
                continue
            raise
        status = obj.get("status")
        if status != "ok":
            last_err = GoFileError("GoFile API status %r" % status)
            if attempt == 0 and status in ("error-token", "error-wrongToken"):
                continue
            raise last_err
        data = obj.get("data") or {}
        files = _pick_files(data)
        if len(files) != 1:
            if len(files) > 1:
                raise GoFileError("GoFile folder has %d files; use its direct link" % len(files))
            raise GoFileError("GoFile returned no file in the folder")
        f = files[0]
        raw_link = f["link"]
        size = f.get("size")
        try:
            size = int(size) if size is not None else None
        except (TypeError, ValueError):
            size = None
        return {
            "code": cid,
            "file_id": f.get("id"),
            "name": f.get("name"),
            "size": size,
            "md5": (f.get("md5") or "").lower() or None,
            "server": f.get("serverSelected") or (f.get("servers") or [None])[0],
            "raw_link": raw_link,
            "link": _with_token(raw_link, token),
            "token": token,
            "via": "api",
            "api_error": None,
            "metadata_path": None,
        }
    raise last_err or GoFileError("GoFile API failed")


def _gofile_metadata_paths(cid, root):
    """Yield local GoFile publish metadata files that may describe cid."""
    seen = set()
    env = os.environ.get("GOFILE_METADATA")
    cands = []
    if env:
        cands.append(env)
    bases = []
    if root:
        bases.extend([os.path.join(root, "work", "out", "publish"),
                      os.path.join(root, "releases")])
    bases.append(os.getcwd())
    for d in bases:
        if not os.path.isdir(d):
            continue
        for fn in sorted(os.listdir(d)):
            if fn.startswith("gofile") and fn.endswith(".json"):
                cands.append(os.path.join(d, fn))
    for p in cands:
        rp = os.path.abspath(p)
        if rp in seen or not os.path.isfile(rp):
            continue
        seen.add(rp)
        yield rp


def _direct_from_metadata(cid, root):
    errors = []
    cdn_base = os.environ.get("GOFILE_CDN_BASE", "").rstrip("/")
    for path in _gofile_metadata_paths(cid, root):
        try:
            with open(path, "r", encoding="utf-8") as f:
                obj = json.load(f)
        except (OSError, ValueError) as e:
            errors.append("%s: %s" % (path, e))
            continue
        records = []
        if isinstance(obj, dict):
            if isinstance(obj.get("data"), dict):
                d = obj["data"]
                records.append(d)
                for key in ("children", "files"):
                    v = d.get(key)
                    if isinstance(v, dict):
                        records.extend(x for x in v.values() if isinstance(x, dict))
                    elif isinstance(v, list):
                        records.extend(x for x in v if isinstance(x, dict))
            else:
                records.append(obj)
        elif isinstance(obj, list):
            records.extend(x for x in obj if isinstance(x, dict))
        for d in records:
            code = d.get("parentFolderCode") or d.get("code") or d.get("folderCode")
            page = d.get("downloadPage") or ""
            if code != cid and ("/d/" + cid) not in page:
                continue
            link = d.get("direct_url") or d.get("directLink")
            if not link and d.get("link") and "gofile.io/download" in d.get("link"):
                link = d["link"]
            token = d.get("guestToken") or d.get("accountToken") or ""
            if not link:
                fid = d.get("id")
                name = d.get("name") or "file"
                servers = d.get("servers") or []
                server = (servers[0] if isinstance(servers, list) and servers
                          else d.get("server"))
                if not fid or not server:
                    continue
                if cdn_base:
                    base = cdn_base
                elif server.startswith("http"):
                    base = server.rstrip("/")
                else:
                    base = "https://%s.gofile.io" % server
                link = base + "/download/web/%s/%s" % (fid, quote(name))
            size = d.get("size")
            try:
                size = int(size) if size is not None else None
            except (TypeError, ValueError):
                size = None
            return {
                "code": cid,
                "file_id": d.get("id"),
                "name": d.get("name"),
                "size": size,
                "md5": (d.get("md5") or "").lower() or None,
                "server": (d.get("servers") or [d.get("server")])[0] if isinstance(d.get("servers"), list) and d.get("servers") else d.get("server"),
                "raw_link": link,
                "link": _with_token(link, token),
                "token": token,
                "via": "metadata",
                "api_error": None,
                "metadata_path": path,
            }, None
        errors.append("%s: no record for %s" % (path, cid))
    return None, "; ".join(errors) if errors else "no local GoFile metadata"


def resolve(url, root=None):
    """Resolve a GoFile link to a direct link plus size/md5 when available."""
    m = re.search(r"gofile\.(?:io|com)/(?:d|f)/([A-Za-z0-9_-]+)", url)
    if not m:
        raise GoFileError("cannot read a GoFile content id from %s" % url)
    cid = m.group(1)
    api_base = os.environ.get("GOFILE_API_BASE", DEFAULT_API_BASE).rstrip("/")
    site_base = os.environ.get("GOFILE_SITE_BASE", DEFAULT_SITE_BASE).rstrip("/")
    timeout = float(os.environ.get("GOFILE_API_TIMEOUT", "20"))
    try:
        return _resolve_api(cid, api_base, site_base, timeout)
    except GoFileError as api_err:
        direct, src = _direct_from_metadata(cid, root)
        if direct:
            direct["api_error"] = str(api_err)
            return direct
        raise GoFileError("GoFile API unavailable (%s); CDN fallback unavailable (%s)"
                          % (api_err, src))


def probe_size(info, timeout=20.0):
    """Return the size announced by the direct link itself (Range 0-0 only)."""
    link = info.get("link") or info.get("raw_link")
    if not link:
        raise GoFileError("no direct link to probe")
    headers = {"User-Agent": USER_AGENT, "Range": "bytes=0-0"}
    token = info.get("token") or ""
    if token:
        headers["Cookie"] = "accountToken=" + token
    req = urllib.request.Request(link, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            code = resp.getcode()
            if code == 206:
                cr = resp.headers.get("Content-Range", "")
                m = re.match(r"bytes \d+-\d+/(\d+)$", cr.strip())
                if not m:
                    raise GoFileError("bad Content-Range %r from direct link" % cr)
                return int(m.group(1))
            if code == 200:
                cl = resp.headers.get("Content-Length")
                if cl and cl.isdigit():
                    return int(cl)
            raise GoFileError("direct link answered HTTP %d without a size" % code)
    except urllib.error.HTTPError as e:
        raise GoFileError("direct link probe HTTP %d" % e.code)
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        raise GoFileError("cannot probe direct link: %s" % e)


def display_link(link):
    """Return the direct link without the accountToken query parameter."""
    parts = urlsplit(link or "")
    q = [(k, v) for k, v in parse_qsl(parts.query, keep_blank_values=True)
         if k != "accountToken"]
    return urlunsplit((parts.scheme, parts.netloc, parts.path, urlencode(q), ""))


def main(argv=None):
    ap = argparse.ArgumentParser(description="Resolve a GoFile link to a direct link.")
    ap.add_argument("url")
    ap.add_argument("--root", default=".")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--probe-size", action="store_true",
                    help="check the size with one Range 0-0 request on the direct link")
    args = ap.parse_args(argv)
    try:
        info = resolve(args.url, root=args.root)
    except GoFileError as e:
        print("gofile: %s" % e, file=sys.stderr)
        return 1
    out = {
        "page": args.url,
        "via": info.get("via"),
        "code": info.get("code"),
        "file": info.get("name"),
        "size": info.get("size"),
        "md5": info.get("md5"),
        "server": info.get("server"),
        "link": display_link(info.get("link")),
    }
    if info.get("api_error"):
        out["api_error"] = info["api_error"]
    rc = 0
    if args.probe_size:
        try:
            remote = probe_size(info)
            out["remote_size"] = remote
            if out.get("size") is not None and int(out["size"]) != remote:
                out["size_mismatch"] = True
                rc = 1
        except GoFileError as e:
            out["probe_error"] = str(e)
            rc = 1
    if args.json:
        print(json.dumps(out, indent=1, sort_keys=True))
    else:
        for key in ("page", "via", "file", "size", "md5", "server", "link"):
            print("%s: %s" % (key, out.get(key) if out.get(key) is not None else "-"))
        if out.get("api_error"):
            print("api_error: %s" % out["api_error"])
        if "remote_size" in out:
            print("remote_size: %s" % out["remote_size"])
            if out.get("size_mismatch"):
                print("size_mismatch: metadata size and direct link size differ")
            else:
                print("size_check: OK")
        if out.get("probe_error"):
            print("probe_error: %s" % out["probe_error"])
    return rc


if __name__ == "__main__":
    sys.exit(main())
