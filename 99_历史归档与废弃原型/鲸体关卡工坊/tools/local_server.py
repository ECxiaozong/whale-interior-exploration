#!/usr/bin/env python3
"""Lightweight local HTTP server for WhaleForge desktop app launchers."""
from __future__ import annotations

import base64
import functools
import json
import mimetypes
import os
import posixpath
import re
import sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

ALLOWED_ROOT_FILES = {"index.html", "styles.css", "manifest.json", "version.json"}
ALLOWED_PREFIXES = ("js/", "assets/")
ALLOWED_EXTS = {".html", ".css", ".js", ".mjs", ".json", ".png", ".jpg", ".jpeg", ".svg"}
MAX_UPDATE_BYTES = 16 * 1024 * 1024


def is_allowed_update_path(rel_path: str) -> bool:
    if not isinstance(rel_path, str) or not rel_path or "\\" in rel_path or rel_path.startswith("/"):
        return False
    norm = posixpath.normpath(rel_path)
    if norm != rel_path or norm.startswith("..") or "/../" in norm:
        return False
    if norm.startswith("assets/requiem/audio/"):
        return bool(re.fullmatch(r"assets/requiem/audio/[a-z0-9_]+\.ogg", norm))
    if norm.startswith("assets/requiem/pixel/"):
        return bool(re.fullmatch(r"assets/requiem/pixel/(?:[a-z0-9_]+\.png|pixel_manifest\.json)", norm))
    if norm == "assets/requiem/i18n_8lang.json" or norm in ALLOWED_ROOT_FILES:
        return True
    if any(norm.startswith(prefix) for prefix in ALLOWED_PREFIXES):
        _, ext = os.path.splitext(norm)
        return ext.lower() in ALLOWED_EXTS
    return False


def has_parent_git(root: str) -> bool:
    cur = os.path.realpath(root)
    for _ in range(3):
        if os.path.exists(os.path.join(cur, ".git")):
            return True
        parent = os.path.dirname(cur)
        if parent == cur:
            break
        cur = parent
    return False


def read_local_version(root: str) -> dict:
    vpath = os.path.join(root, "version.json")
    try:
        with open(vpath, "r", encoding="utf-8") as fh:
            data = json.load(fh)
            if isinstance(data, dict):
                return data
    except Exception:
        pass
    return {"version": "1.0.0", "commitSha": ""}

mimetypes.add_type("application/javascript; charset=utf-8", ".js")
mimetypes.add_type("application/javascript; charset=utf-8", ".mjs")
mimetypes.add_type("text/css; charset=utf-8", ".css")
mimetypes.add_type("application/json; charset=utf-8", ".json")
mimetypes.add_type("audio/ogg", ".ogg")
mimetypes.add_type("image/png", ".png")
mimetypes.add_type("image/svg+xml", ".svg")


class WhaleForgeHandler(SimpleHTTPRequestHandler):
    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate")
        self.send_header("Pragma", "no-cache")
        super().end_headers()

    def send_json(self, status: int, data: dict) -> None:
        payload = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self) -> None:
        if self.path.split("?", 1)[0] == "/__whaleforge_health":
            root = os.path.realpath(self.directory)
            is_git = has_parent_git(root)
            self.send_json(
                200,
                {
                    "ok": True,
                    "root": root,
                    "selfUpdate": not is_git,
                    "isGitRepo": is_git,
                    "versionInfo": read_local_version(root),
                },
            )
            return
        super().do_GET()

    def do_POST(self) -> None:
        if self.path.split("?", 1)[0] != "/__whaleforge_apply_update":
            self.send_json(404, {"ok": False, "error": "Not found"})
            return
        root = os.path.realpath(self.directory)
        if has_parent_git(root):
            self.send_json(403, {"ok": False, "error": "当前位于 Git 开发库内，请使用 git pull 更新"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self.send_json(400, {"ok": False, "error": "无效请求大小"})
            return
        if length <= 0 or length > MAX_UPDATE_BYTES:
            self.send_json(413, {"ok": False, "error": "更新包过大或为空"})
            return
        try:
            body = json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            self.send_json(400, {"ok": False, "error": "更新请求 JSON 无效"})
            return
        files = body.get("files")
        if not isinstance(files, list) or not files:
            self.send_json(400, {"ok": False, "error": "缺少待更新文件列表"})
            return
        staged: list[tuple[str, bytes]] = []
        for entry in files:
            if not isinstance(entry, dict):
                self.send_json(400, {"ok": False, "error": "文件项格式错误"})
                return
            rel = entry.get("path", "")
            b64 = entry.get("base64", "")
            if not is_allowed_update_path(rel):
                self.send_json(403, {"ok": False, "error": f"路径不在热更新白名单内：{rel}"})
                return
            target = os.path.realpath(os.path.join(root, rel))
            if not (target == root or target.startswith(root + os.sep)):
                self.send_json(403, {"ok": False, "error": f"非法写入路径：{rel}"})
                return
            try:
                raw = base64.b64decode(b64, validate=True)
            except Exception:
                self.send_json(400, {"ok": False, "error": f"文件编码无效：{rel}"})
                return
            staged.append((target, raw))
        for target, raw in staged:
            os.makedirs(os.path.dirname(target), exist_ok=True)
            tmp = target + ".whaleforge.tmp"
            with open(tmp, "wb") as fh:
                fh.write(raw)
            os.replace(tmp, target)
        version_info = {
            "version": str(body.get("version") or read_local_version(root).get("version") or "1.1.0"),
            "commitSha": str(body.get("commitSha") or ""),
            "updatedAt": str(body.get("updatedAt") or ""),
        }
        vtmp = os.path.join(root, "version.json.whaleforge.tmp")
        with open(vtmp, "w", encoding="utf-8") as fh:
            json.dump(version_info, fh, ensure_ascii=False, indent=2)
        os.replace(vtmp, os.path.join(root, "version.json"))
        self.send_json(200, {"ok": True, "updatedCount": len(staged), "versionInfo": version_info})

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
