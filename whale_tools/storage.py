"""正式区路径、变更预览和带版本检查的落盘。"""
import json
import os
import re
import tempfile
from pathlib import Path

from . import TILED

FORMAL = TILED / "正式关卡"


def room_path(rid):
    if not re.fullmatch(r"(?:A[1-6]|FA)_[A-Za-z0-9_]+", rid):
        raise ValueError(f"无效房号 {rid}，例如 A3_15")
    dirs = [p for p in FORMAL.glob("00_*" if rid.startswith("FA_") else f"0{rid[1]}_*幕*") if p.is_dir()]
    if len(dirs) != 1 or dirs[0].is_symlink():
        raise ValueError(f"{rid} 找不到唯一的幕目录")
    return dirs[0] / (rid + ".tmj")


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


class Document:
    def __init__(self, path, new=None):
        if path.is_symlink():
            raise ValueError(f"拒绝写入符号链接 {path}")
        self.path = path
        if new is not None and path.exists():
            raise FileExistsError(f"文件已存在 {path}")
        self.raw = None if new is not None else path.read_bytes()
        self.data = new if new is not None else json.loads(self.raw)

    def check_version(self):
        path = self.path
        if path.is_symlink() or (path.read_bytes() if path.exists() else None) != self.raw:
            raise ValueError(f"{path.name} 已被其他人修改，请重新读取后再试")

    def changes(self):
        before = json.loads(self.raw) if self.raw else {}
        if before == self.data:
            return {}
        diff = {"file": str(self.path.relative_to(FORMAL)), "new": self.raw is None}
        if self.path.name.endswith(".intent.json"):
            diff["fields"] = sorted(k for k in before.keys() | self.data.keys()
                                    if before.get(k) != self.data.get(k))
            return diff
        if "maps" in self.data:
            diff["registered"] = self.data["maps"][len(before["maps"]):]
            return diff
        old = {l["name"]: l for l in before.get("layers", [])}
        for layer in self.data["layers"]:
            prev = old.get(layer["name"], {})
            if "data" in layer:
                w = self.data["width"]
                cells = prev.get("data", [0] * len(layer["data"]))
                changed = [[i % w, i // w, a, b] for i, (a, b) in
                           enumerate(zip(cells, layer["data"])) if a != b]
                if changed:
                    diff[layer["name"]] = changed
            elif "objects" in layer:
                a, b = ({o["id"]: o for o in l.get("objects", [])} for l in (prev, layer))
                ids = sorted(k for k in a.keys() | b.keys() if a.get(k) != b.get(k))
                if ids:
                    diff[layer["name"]] = [dict(id=k, before=a.get(k), after=b.get(k)) for k in ids]
        return diff

    def encode(self):
        indent = re.search(rb'\n( +)"', self.raw or b"")
        return (json.dumps(self.data, ensure_ascii=False, allow_nan=False,
                           indent=len(indent[1]) if indent else 2) + "\n").encode()


def replace(path, content):
    with tempfile.NamedTemporaryFile(dir=path.parent, suffix=".tmp", delete=False) as f:
        temp = Path(f.name)
        try:
            f.write(content)
            f.close()
            temp.chmod(path.stat().st_mode & 0o777 if path.exists() else 0o644)
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def verify_polish(doc):
    """前两幕只允许视觉精装，逐格比较物理材质并保留所有对象、属性和流体。"""
    from .tiles import Tiles, WALL
    if doc.raw is None or doc.path.suffix != ".tmj":
        raise ValueError("精修只允许已有地图")
    old = json.loads(doc.raw)

    def gameplay(data):
        result = {k:v for k,v in data.items() if k not in ("layers", "tilesets", "nextlayerid")}
        result["layers"] = [l for l in data["layers"] if l["name"] not in ("中景背景墙", "前景修饰", WALL)]
        tiles = Tiles(doc.path, data)
        result["grid"] = tiles.grid
        result["wall"] = {k:v for k,v in tiles.layers[WALL].items() if k not in ("tintcolor", "data")}
        for layer in data["layers"]:
            if layer["name"] in ("中景背景墙", "前景修饰") and layer["type"] != "tilelayer":
                raise ValueError("精修只可替换装饰瓦片层")
        result["tilesets"] = [t for t in data["tilesets"] if Path(t["source"]).stem != "鲸腔建筑与中景"]
        return result
    if gameplay(old) != gameplay(doc.data):
        raise ValueError("精装必须保留玩法、地形碰撞、流体与原有机关")


def save_all(*docs, dry_run=False, detail=False, polish=False):
    pending = {}
    changes = []
    for doc in docs:
        if doc.path.stem.startswith("FA_"):
            raise ValueError("鲸背隐藏区仅可读取")
        if doc.path.stem.startswith(("A1_", "A2_")):
            if not polish:
                raise ValueError("前两幕只允许显式视觉精修，请用 room dress --polish")
            if doc.changes():
                verify_polish(doc)
        doc.check_version()
        diff = doc.changes()
        if diff:
            pending[doc] = doc.encode()
            changes.append(diff if detail else {k: len(v) if isinstance(v, list) else v
                                                for k, v in diff.items()})
    written = []
    try:
        if not dry_run:
            for doc, content in pending.items():
                doc.check_version()
                replace(doc.path, content)
                written.append(doc)
    except Exception:
        for doc in reversed(written):
            if doc.path.read_bytes() == pending[doc]:
                if doc.raw is None:
                    doc.path.unlink()
                else:
                    replace(doc.path, doc.raw)
        raise
    for doc in written:
        doc.raw = pending[doc]
    return {"dry_run": dry_run, "changes": changes}
