#!/usr/bin/env python3
"""Local GoFile API + CDN test double for selftest-verify-release.sh.

Serves a synthetic release zip through the current GoFile flow:
  POST /api/accounts                GoFile guest account response
  GET /js/wt.obf.js                 sample script that defines generateWT
  GET /api/contents/<code>          content API; requires Bearer token,
                                    X-Website-Token and X-BL headers
  GET /cdn/download/web/<id>/<name> CDN direct download with HTTP Range

The server binds 127.0.0.1 on an ephemeral port and writes that port to
--port-file. It logs every request path to --request-log when given.
"""

import argparse
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import quote, parse_qs, urlparse


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--archive", required=True)
    ap.add_argument("--code", required=True)
    ap.add_argument("--fid", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--token", required=True)
    ap.add_argument("--port-file", required=True)
    ap.add_argument("--request-log", default="")
    args = ap.parse_args()

    payload = open(args.archive, "rb").read()
    sample_js = (
        "// sample wt.obf.js served by the offline GoFile double\n"
        "function generateWT(token) { return 'bench-wt-' + token; }\n"
    )

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt, *a):
            pass

        def _record(self, extra=""):
            if args.request_log:
                rng = self.headers.get("Range", "")
                note = (" [range=%s]" % rng) if rng else ""
                with open(args.request_log, "a", encoding="utf-8") as f:
                    f.write(self.path + extra + note + "\n")

        def _json(self, code, obj, extra=None):
            self._send(code, json.dumps(obj).encode(), "application/json", extra)

        def _send(self, code, body, ctype="application/octet-stream", extra=None):
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(body)))
            for k, v in (extra or {}).items():
                self.send_header(k, v)
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)

        def do_POST(self):
            length = int(self.headers.get("Content-Length", "0") or 0)
            if length:
                self.rfile.read(length)
            self._record()
            parsed = urlparse(self.path)
            if parsed.path == "/api/accounts":
                self._json(200, {
                    "status": "ok",
                    "data": {
                        "id": "bench-account",
                        "rootFolder": "bench-root",
                        "tier": "guest",
                        "token": args.token,
                    },
                })
                return
            self._json(404, {"status": "notFound"})

        def do_GET(self):
            parsed = urlparse(self.path)
            port = self.server.server_address[1]
            if parsed.path == "/js/wt.obf.js":
                self._record()
                self._send(200, sample_js.encode(), "application/javascript")
                return
            if parsed.path.startswith("/api/contents/"):
                auth = self.headers.get("Authorization", "")
                wt = self.headers.get("X-Website-Token", "")
                bl = self.headers.get("X-BL", "")
                self._record(" [wt=%s]" % (wt or "missing"))
                if auth != "Bearer " + args.token or wt != "bench-wt-" + args.token or not bl:
                    self._json(401, {"status": "error-token",
                                     "message": "missing or bad website token"})
                    return
                cid = parsed.path.rsplit("/", 1)[-1]
                if cid != args.code:
                    self._json(404, {"status": "notFound"})
                    return
                link = ("http://127.0.0.1:%d/cdn/download/web/%s/%s"
                        % (port, args.fid, quote(args.name)))
                obj = {
                    "status": "ok",
                    "data": {
                        "id": args.code,
                        "type": "folder",
                        "name": args.code,
                        "code": args.code,
                        "children": {
                            "bench": {
                                "type": "file",
                                "id": args.fid,
                                "name": args.name,
                                "parentFolderCode": args.code,
                                "link": link,
                                "servers": ["store-test"],
                                "serverSelected": "store-test",
                                "size": len(payload),
                            }
                        },
                    },
                }
                self._json(200, obj)
                return
            self._record()
            expected = "/cdn/download/web/%s/%s" % (args.fid, quote(args.name))
            if parsed.path == expected:
                qs = parse_qs(parsed.query)
                if qs.get("accountToken", [""])[0] != args.token:
                    self._send(403, b"forbidden", "text/plain")
                    return
                rng = self.headers.get("Range", "")
                if rng.startswith("bytes="):
                    spec = rng[len("bytes="):].split(",", 1)[0]
                    a, _, b = spec.partition("-")
                    try:
                        start = int(a) if a else 0
                        end = int(b) if b else len(payload) - 1
                    except ValueError:
                        self._send(416, b"bad range", "text/plain")
                        return
                    end = min(end, len(payload) - 1)
                    if start > end or start < 0:
                        self._send(416, b"bad range", "text/plain",
                                   {"Content-Range": "bytes */%d" % len(payload)})
                        return
                    body = payload[start:end + 1]
                    self._send(206, body, "application/octet-stream", {
                        "Accept-Ranges": "bytes",
                        "Content-Range": "bytes %d-%d/%d"
                        % (start, end, len(payload)),
                    })
                    return
                self._send(200, payload, "application/octet-stream",
                           {"Accept-Ranges": "bytes"})
                return
            self._send(404, b"not found", "text/plain")

    srv = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    with open(args.port_file + ".tmp", "w") as f:
        f.write(str(srv.server_address[1]))
    os.replace(args.port_file + ".tmp", args.port_file)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
