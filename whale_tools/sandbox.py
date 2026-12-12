"""沙盒保留 Tiled 相对目录结构。仅显式指定的房间可以合回正式区。"""
from contextlib import contextmanager
import hashlib
import json
from pathlib import Path
import re
import shutil
import tempfile

from . import ROOT, TILED, storage

HOME = ROOT / ".whale"
WORLD = "正式大世界.world"
FOLDERS = ("正式关卡", "tilesets", "assets", "搭图工具箱", "常用预设模板", "templates")


def folder(name):
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]{0,47}", name):
        raise ValueError("沙盒名须为 1–48 位字母、数字、下划线或短横线")
    path = HOME / name
    if HOME.is_symlink() or path.is_symlink():
        raise ValueError("沙盒目录不能是符号链接")
    return path


def files(formal):
    return {p.relative_to(formal).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for pattern in ("*/*.tmj", "*/*.intent.json", WORLD) for p in sorted(formal.glob(pattern))}


def copy_project(source, dest):
    for name in FOLDERS:
        if (source / name).is_dir():
            shutil.copytree(source / name, dest / name, ignore=shutil.ignore_patterns(".DS_Store", "*.tmp"))


def create(name):
    home = folder(name)
    home.mkdir(parents=True, exist_ok=False)
    try:
        project = home / TILED.name
        before = files(storage.FORMAL)
        copy_project(storage.FORMAL.parent, project)
        if files(project / "正式关卡") != before or files(storage.FORMAL) != before:
            raise ValueError("复制期间地图发生变化，请重新创建")
        (home / "base.json").write_text(json.dumps(before, ensure_ascii=False, indent=2), encoding="utf-8")
    except Exception:
        shutil.rmtree(home)
        raise
    return dict(sandbox=name, world=project / "正式关卡" / WORLD)


def snapshot(name):
    home = folder(name)
    root = home / TILED.name / "正式关卡"
    if not (home / "base.json").is_file() or not (root / WORLD).is_file():
        raise ValueError(f"沙盒 {name} 不存在或不完整")
    if any(p.is_symlink() for p in home.rglob("*")):
        raise ValueError("沙盒中存在符号链接")
    return root


@contextmanager
def use(name):
    original = storage.FORMAL
    try:
        if name:
            storage.FORMAL = snapshot(name)
        yield
    finally:
        storage.FORMAL = original


def status(name):
    root = snapshot(name)
    base, now, live = storage.read(folder(name) / "base.json"), files(root), files(storage.FORMAL)
    changed = [key for key in sorted(set(base) | set(now)) if base.get(key) != now.get(key)]
    return dict(sandbox=name, changed=changed,
                conflicts=[k for k in changed if live.get(k) not in (base.get(k), now.get(k))])


def apply(name, ids, write=False, detail=False, *, polish=False):
    """用当前正式区合成候选世界，避免把沙盒中无关的地图和共享文件一同覆盖。"""
    from .checks import check, check_world
    from .intent import issues as intent_issues
    from .room import Room

    if storage.FORMAL.is_relative_to(HOME):
        raise ValueError("不能从沙盒作用域内调用合入")
    ids = list(dict.fromkeys(ids))
    if not ids:
        raise ValueError("需要明确指定待合入房号")
    root = snapshot(name)
    base = storage.read(folder(name) / "base.json")
    live = storage.FORMAL
    world = storage.Document(live / WORLD)
    entries = world.data["maps"]
    registered = {e["fileName"]: e for e in entries}
    drafts = {e["fileName"]: e for e in storage.read(root / WORLD)["maps"]}
    docs = []
    for rid in ids:
        target = storage.room_path(rid)
        rel = target.relative_to(live).as_posix()
        if polish:
            if not rid.startswith(("A1_", "A2_")) or rel not in registered:
                raise ValueError("--polish 限前两幕已注册房间")
        elif not rid.startswith(("A3_", "A4_", "A5_", "A6_")):
            raise ValueError(f"{rid} 只可显式合入视觉精修")
        if rel not in drafts or not (root / rel).is_file():
            raise ValueError(f"{rid} 需要先在沙盒中注册")
        if rel in registered and registered[rel] != drafts[rel]:
            raise ValueError(f"{rid} 已注册，不能覆盖既有世界位置")
        if rel not in registered:
            if rel in base:
                raise ValueError(f"{rid} 正式世界注册状态已变化")
            entries.append(drafts[rel])
        for path in (target, target.with_suffix(".intent.json")):
            key = path.relative_to(live).as_posix()
            src = root / key
            if not src.exists():
                if key in base:
                    raise ValueError(f"不支持通过沙盒删除 {key}")
                continue
            draft = storage.read(src)
            doc = storage.Document(path, None if path.exists() else draft)
            if doc.raw is not None and doc.data == draft:
                continue
            if (hashlib.sha256(doc.raw).hexdigest() if doc.raw is not None else None) != base.get(key):
                raise ValueError(f"正式区 {key} 已变化，拒绝覆盖")
            doc.data = draft
            if polish:
                storage.verify_polish(doc)
            docs.append(doc)
    with tempfile.TemporaryDirectory(prefix="whale-check-") as temp:
        stage = Path(temp) / TILED.name
        copy_project(live.parent, stage)
        try:
            storage.FORMAL = stage / "正式关卡"
            for doc in [*docs, world]:
                (storage.FORMAL / doc.path.relative_to(live)).write_bytes(doc.encode())
            check_world(seams=True)
            for rid in ids:
                r = Room(rid)
                r.check_links()
                errors = intent_issues(r)
                if errors:
                    raise ValueError(f"{rid} {'，'.join(errors)}")
                for report in check(r.path):
                    issues = report["errors"] + report["warnings"]
                    if issues:
                        raise ValueError(f"{rid} 严格验收未通过 {issues}")
        finally:
            storage.FORMAL = live
    return storage.save_all(*docs, world, dry_run=not write, detail=detail, polish=polish)
