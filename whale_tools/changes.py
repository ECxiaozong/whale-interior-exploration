"""按房间比较已保存的 Tiled 数据。沙盒与正式区比较，正式区与 HEAD 比较。"""
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

from tiled_object_geometry import properties
from . import ROOT, TILED, checks, intent, storage
from .entities import Entities
from .sandbox import WORLD
from .tiles import FLOW, WALL, Tiles
from .world import box


class View(Entities):
    def __init__(self, path, doc):
        self.path = path
        self.rid = path.stem
        self.data = doc
        self.tiles = Tiles(path, doc)


def previous(path):
    if storage.FORMAL != TILED / "正式关卡":
        return path.read_bytes() if path.exists() else None
    key = path.relative_to(ROOT).as_posix()
    cmd = ["git", "-C", str(ROOT)]
    if not subprocess.check_output([*cmd, "ls-tree", "HEAD", "--", key], stderr=subprocess.PIPE):
        return None
    return subprocess.check_output([*cmd, "show", "HEAD:" + key], stderr=subprocess.PIPE)


def changed(before, after):
    return {k: dict(before=before.get(k), after=after.get(k))
            for k in sorted(before.keys() | after.keys()) if before.get(k) != after.get(k)}


def tiles(view):
    if not view:
        return {}
    result = {}
    for name, layer in view.tiles.layers.items():
        if "data" not in layer:
            continue
        for i, gid in enumerate(layer["data"]):
            if gid:
                body = view.tiles.grid[name][i] if name in (WALL, FLOW) else None
                result[name, i % view.tiles.w, i // view.tiles.w] = (body, gid, name == WALL and view.tiles.can_drop(i))
    return result


def objects(view):
    if not view:
        return {}
    return {e["id"]: dict(e, raw=raw) for e, raw in zip(view.entities(), view.objects, strict=True)}


def compare_routes(before, room, old, new):
    """保留两版断言，即使删掉目标也能看见原路线失效。"""
    goals = []
    for design in (old, new):
        if isinstance(design, dict) and isinstance(design.get("checks"), list):
            for goal in design["checks"]:
                if goal not in goals:
                    goals.append(goal)
    result = []
    for goal in goals:
        item = {"goal": goal}
        for key, view in (("before", before), ("after", room)):
            if not view:
                item[key] = None
                continue
            try:
                intent.validate(view, {"room": view.rid, "checks": [goal]})
                check = intent.audit(view, [goal])["checks"][0]
                item[key] = dict(candidate=check["candidate"], matched=check["matched"])
            except (ValueError, TypeError, KeyError) as exc:
                item[key] = dict(error=str(exc))
        result.append(item)
    return result


def read_pair(room):
    live = TILED / "正式关卡"
    ref = live / room.path.relative_to(storage.FORMAL)
    old = previous(ref)
    before = View(ref, json.loads(old)) if old else None
    data = previous(ref.with_suffix(".intent.json"))
    sidecar = room.path.with_suffix(".intent.json")
    old_design = json.loads(data) if data else {}
    design = storage.read(sidecar) if sidecar.exists() else {}
    old_world = previous(live / WORLD)
    previous_maps = json.loads(old_world)["maps"] if old_world else []
    current_maps = storage.read(storage.FORMAL / WORLD)["maps"]
    def entries(maps):
        return {Path(m["fileName"]).stem: m for m in maps}
    old_maps, maps = entries(previous_maps), entries(current_maps)
    report = dict(room=room.rid, baseline="HEAD" if storage.FORMAL == live else "formal",
                  before_sha256=hashlib.sha256(old).hexdigest() if old else None,
                  sha256=hashlib.sha256(room.file.raw).hexdigest(),
                  properties=changed(properties(before.data) if before else {}, properties(room.data)),
                  size=dict(before=[before.tiles.w, before.tiles.h] if before else None,
                            after=[room.tiles.w, room.tiles.h]),
                  registration=dict(before=old_maps.get(room.rid), after=maps.get(room.rid)),
                  intent=changed(old_design, design),
                  static_routes=compare_routes(before, room, old_design, design),
                  objects=changed(objects(before), objects(room)), cells=[])
    for (name, x, y), pair in changed(tiles(before), tiles(room)).items():
        old_kind, old_gid, old_drop = pair["before"] or (0, 0, False)
        kind, gid, drop = pair["after"] or (0, 0, False)
        report["cells"].append(dict(layer=name, x=x, y=y, before=old_gid, after=gid,
                                    physics=name in (WALL, FLOW) and (old_kind != kind or old_drop != drop),
                                    old_drop=old_drop, drop=drop,
                                    old_kind=old_kind, kind=kind))
    return before, report, old_maps, maps


def neighbors(entry, maps):
    if not entry:
        return set()
    x, y, w, h = box(entry)
    result = set()
    for rid, other in maps.items():
        a, b, c, d = box(other)
        if ((x+w == a or a+c == x) and min(y+h, b+d) > max(y, b)
                or (y+h == b or b+d == y) and min(x+w, a+c) > max(x, a)):
            result.add(rid)
    return result


def impact(room, before, delta, old_maps, maps):
    from .reach import cells
    rid = room.rid
    existing = objects(before)
    current = objects(room)
    both = list(existing.values()) + list(current.values())
    outgoing = {e["fields"]["target_room"] for e in both if e["kind"] == "ExitDoor"}
    adjacent = neighbors(old_maps.get(rid), old_maps) | neighbors(maps.get(rid), maps)
    incoming, shared = set(), {}
    keys = {e["fields"]["sync_key"] for e in both if e["fields"].get("sync_key")}
    for name, entry in maps.items():
        if name == rid:
            continue
        path = storage.FORMAL / entry["fileName"]
        raw = path.read_text(encoding="utf-8")
        if rid not in raw and not keys and '"template"' not in raw:
            continue
        for e in View(path, json.loads(raw)).entities():
            if e["kind"] == "ExitDoor" and e["fields"].get("target_room") == rid:
                incoming.add(name)
            key = e["fields"].get("sync_key")
            if key in keys:
                shared.setdefault(key, set()).add(name)
    risks = set()
    affected = {(c["x"], c["y"]) for c in delta["cells"] if c["physics"]}
    if any(c["layer"] == WALL and c["physics"] and 2 in (c["old_kind"], c["kind"])
           for c in delta["cells"]):
        risks.add("broken_rocks")
    if delta["size"]["before"] != delta["size"]["after"]:
        risks.add("visited_cells")
    for e in both:
        if e["id"] in delta["objects"]:
            if e["kind"] in ("Spawn", "Altar"):
                risks.update(["checkpoint_room", "checkpoint_spawn"])
            if e["kind"] in ("Spirit", "Altar") or e["fields"].get("ability"):
                risks.add("abilities")
            if e["kind"] in ("Orange", "SpecialOrange"):
                risks.add("saved_special_oranges" if e["kind"] == "SpecialOrange" else "saved_collected")
            if any(e["fields"].get(k) for k in ("sync_key", "channel", "key_id")):
                risks.add("saved_unlocked_channels")
        if e["kind"] in ("Spawn", "Altar"):
            if "mirror_y" in delta["properties"] or any(
                    (x+dx, y+dy) in affected for x,y in cells(e["body_px"])
                    for dx in (-1,0,1) for dy in (-1,0,1)):
                risks.add("checkpoint_spawn")
    related = {rid} | incoming | outgoing | adjacent
    for peers in shared.values():
        related.update(peers)
    scripts = {k: [p.name for p in checks.scripts_for(k)] for k in sorted(related)}
    return dict(incoming=sorted(incoming), outgoing=sorted(outgoing), adjacent=sorted(adjacent),
                shared={k:sorted(v) for k,v in shared.items()}, save_fields=sorted(risks),
                candidate_tests=scripts, untested=[k for k,v in scripts.items() if not v],
                intent_state=intent.describe(room)["intent_state"])


def report(room, *, visual=False, out=None):
    before, delta, old_maps, maps = read_pair(room)
    delta["impact"] = impact(room, before, delta, old_maps, maps)
    if visual:
        from .visual import draw_diff
        dest = Path(out or tempfile.mkdtemp(prefix="whale-diff-")).resolve()
        dest.mkdir(parents=True, exist_ok=True)
        delta["png"] = draw_diff(before, room, delta, dest)
        path = dest / (room.rid + "-diff.json")
        delta["manifest"] = path
        path.write_text(json.dumps(delta, default=str, ensure_ascii=False, indent=2), encoding="utf-8")
    room.file.check_version()
    return delta
