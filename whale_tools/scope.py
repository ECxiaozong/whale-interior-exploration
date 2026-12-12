"""按正式世界和 Git 工作区选择一跳影响范围，不写索引或临时检出。"""
from collections import defaultdict
import json
from pathlib import Path
import subprocess

from . import ENGINE, ROOT, TILED, changes, checks, sandbox, storage
from .room import Room
from .transitions import doors
from .world import world

FORMAL = TILED / "正式关卡"


def entries(data):
    return {Path(m["fileName"]).stem: m for m in data["maps"]}


def git(*args):
    p = subprocess.run(["git", "-C", ROOT, *args], capture_output=True)
    if p.returncode:
        raise ValueError(p.stderr.decode(errors="replace").strip())
    return p.stdout


def delta(since):
    if storage.FORMAL != FORMAL:
        if since:
            raise ValueError("沙盒 --changed 比较当前正式区，不支持 --since")
        live, draft = sandbox.files(FORMAL), sandbox.files(storage.FORMAL)
        paths = [FORMAL / k for k in sorted(live.keys() | draft.keys()) if live.get(k) != draft.get(k)]
        return paths, lambda path: storage.read(path) if path.exists() else None
    ref = git("rev-parse", "--verify", "--end-of-options", (since or "HEAD") + "^{commit}").decode().strip()
    changed = git("diff", "--name-only", "-z", "--no-renames", ref, "--")
    new = git("ls-files", "--others", "--exclude-standard", "-z")
    paths = [ROOT / p.decode() for p in sorted(set((changed + new).split(b"\0")) - {b""})]

    def prior(path):
        name = path.relative_to(ROOT).as_posix()
        if git("ls-tree", ref, "--", name):
            return json.loads(git("show", ref + ":" + name))
    return paths, prior


def select(a):
    maps = entries(world().data)
    rooms = {rid: Room(rid) for rid in maps}
    edges = doors(rooms)
    catalog = checks.playthrough_catalog()
    direct, extra, forced, files = set(), set(), set(), []
    old_maps = maps
    previous = []
    global_change = False
    if a.changed or a.since:
        files, prior = delta(a.since)
        for path in files:
            if path == FORMAL / sandbox.WORLD:
                old_maps = entries(prior(path) or {"maps":[]})
                direct.update(k for k in maps.keys() | old_maps.keys() if maps.get(k) != old_maps.get(k))
            elif path.is_relative_to(FORMAL) and path.name.endswith((".tmj", ".intent.json")):
                direct.add(path.name.split(".")[0])
                if path.suffix == ".tmj":
                    data = prior(path)
                    if data:
                        previous.append(changes.View(path, data))
            elif path.parent == ENGINE / "scripts" and path.match("test_*.gd"):
                if not path.exists():
                    global_change = True
                for name, (refs, deps) in catalog.items():
                    if path.name in deps:
                        forced.add(name)
                        direct.update(refs & rooms.keys())
            elif (path.is_relative_to(ENGINE) and path.suffix in (".gd", ".tscn", ".tres", ".godot", ".json")
                  or path.is_relative_to(TILED) and path.suffix in (".tj", ".tsj")):
                global_change = True
        if global_change:
            direct.update(rooms)
        for rid in direct:
            extra.update(changes.neighbors(maps.get(rid), maps))
            extra.update(changes.neighbors(old_maps.get(rid), old_maps))
        for e in edges:
            if e["source"] in direct or e["target"] in direct:
                extra.update((e["source"], e["target"]))
        shared = defaultdict(set)
        for room in [*rooms.values(), *previous]:
            for entity in room.entities():
                f = entity["fields"]
                if f.get("sync_key"):
                    shared[f["sync_key"]].add(room.rid)
                if entity["kind"] == "ExitDoor" and room.rid in direct:
                    extra.add(f["target_room"])
        for members in shared.values():
            if members & direct:
                extra.update(members)
    elif a.room:
        direct.add(a.room)
    elif a.act:
        direct.update(k for k, room in rooms.items() if room.act == a.act)
    else:
        direct.update(rooms)
    for rid in (a.room, getattr(a, "source", None), getattr(a, "target", None)):
        if rid and rid not in rooms:
            raise ValueError(f"未注册的房间 {rid}")
    selected = (direct | extra) & rooms.keys()
    edges = [e for e in edges if (e["source"] in selected or e["target"] in selected)
             and (not getattr(a, "source", None) or e["source"] == a.source)
             and (not getattr(a, "target", None) or e["target"] == a.target)]
    if getattr(a, "source", None) or getattr(a, "target", None):
        if not edges:
            raise ValueError("筛选范围内没有对应的换房出口")
        selected = {e[k] for e in edges for k in ("source", "target")}
        direct = selected
    tests = forced | {name for name, (refs, _) in catalog.items() if refs & selected}
    if getattr(a, "all", False) or global_change:
        tests.update(catalog)
    scope = dict(files=[p.relative_to(ROOT).as_posix() for p in files], direct=sorted(direct),
                 affected=sorted(selected - direct), unregistered=sorted(direct - rooms.keys()),
                 rooms=sorted(selected), scripts=sorted(tests), doors=len(edges))
    return scope, {r: rooms[r] for r in sorted(selected)}, edges
