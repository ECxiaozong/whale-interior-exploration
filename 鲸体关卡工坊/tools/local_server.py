#!/usr/bin/env python3
"""Lightweight local HTTP server for WhaleForge desktop app launchers."""
from __future__ import annotations

import functools
import json
import mimetypes
import os
import sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

mimetypes.add_type("application/javascript; charset=utf-8", ".js")
mimetypes.add_type("application/javascript; charset=utf-8", ".mjs")
mimetypes.add_type("text/css; charset=utf-8", ".css")
mimetypes.add_type("application/json; charset=utf-8", ".json")
mimetypes.add_type("image/png", ".png")
mimetypes.add_type("image/svg+xml", ".svg")


class WhaleForgeHandler(SimpleHTTPRequestHandler):
    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate")
        self.send_header("Pragma", "no-cache")
        super().end_headers()

    def do_GET(self) -> None:
        if self.path.split("?", 1)[0] == "/__whaleforge_health":
            payload = json.dumps(
                {"ok": True, "root": os.path.realpath(self.directory)},
                ensure_ascii=False,
            ).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            return
        super().do_GET()

    def log_message(self, format: str, *args) -> None:
        pass


class WhaleForgeServer(ThreadingHTTPServer):
    request_queue_size = 64


def main() -> None:
    if len(sys.argv) < 3:
        sys.exit("Usage: local_server.py <root_dir> <port>")
    root = os.path.realpath(sys.argv[1])
    port = int(sys.argv[2])
    handler = functools.partial(WhaleForgeHandler, directory=root)
    server = WhaleForgeServer(("127.0.0.1", port), handler)
    server.serve_forever()


if __name__ == "__main__":
    main()
