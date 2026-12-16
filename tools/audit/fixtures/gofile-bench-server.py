#!/usr/bin/env python3
"""Local GoFile API + CDN test double for selftest-verify-release.sh.

Serves a synthetic release zip through:
  GET /api/contents/<code>          GoFile content API response
  POST /api/accounts                GoFile guest account response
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

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt, *a):
            pass

        def _record(self):
            if args.request_log:
                with open(args.request_log, "a", encoding="utf-8") as f:
                    f.write(self.path + "\n")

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
            self._record()
            parsed = urlparse(self.path)
            if parsed.path == "/api/accounts":
                body = json.dumps({"status": "ok",
                                   "data": {"token": args.token}}).encode()
                self._send(200, body, "application/json")
                return
            self._send(404, b'{"status":"notFound"}', "application/json")

        def do_GET(self):
            self._record()
            parsed = urlparse(self.path)
            port = self.server.server_address[1]
            if parsed.path.startswith("/api/contents/"):
                cid = parsed.path.rsplit("/", 1)[-1]
                if cid != args.code:
                    self._send(404, b'{"status":"notFound"}', "application/json")
                    return
                link = ("http://127.0.0.1:%d/cdn/download/web/%s/%s"
                        "?accountToken=%s"
                        % (port, args.fid, quote(args.name), args.token))
                obj = {
                    "status": "ok",
                    "data": {
                        "type": "folder",
                        "children": {
                            "bench": {
                                "type": "file",
                                "id": args.fid,
                                "name": args.name,
                                "parentFolderCode": args.code,
                                "link": link,
                                "servers": ["store-test"],
                                "guestToken": args.token,
                                "size": len(payload),
                            }
                        },
                    },
                }
                self._send(200, json.dumps(obj).encode(), "application/json")
                return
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
