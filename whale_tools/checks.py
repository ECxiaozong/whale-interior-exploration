"""只调现有检查器和回放，不用静态推算替代 Godot 试玩。"""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from inspect_rooms import parse_room
from render_rooms import find_godot_bin
from room_graph_analyzer import analyze_topology
from validate_tiled_world import validate_current
from validate_room_design import scan

from . import ENGINE, SKILL, storage
from .world import world


def graph():
    records = {}
    for entry in world().data["maps"]:
        rec = parse_room(storage.FORMAL / entry["fileName"])
        if rec["rid"] in records:
            raise ValueError(f"重复房号 {rec['rid']}")
        records[rec["rid"]] = rec
    return analyze_topology(records) | {"edges": {k: r["door_structs"] for k, r in records.items()}}


def check_world(seams=False):
    output = StringIO()
    with redirect_stdout(output):
        validate_current(world().path, seams)
    return {"result": output.getvalue().strip()}


def check(path, whitebox=False):
    result = []
    for report in scan(path, force_hard=True, whitebox=whitebox):
        result.append(dict(room=report.rid or report.path.name, area=report.area,
                           errors=report.errors, warnings=report.warnings))
    return result


def evaluate(room, whitebox=False):
    from . import intent
    reports = check(room.path, whitebox)
    result = {"passed": all(not i["errors"] and not i["warnings"] for i in reports), "reports": reports}
    info = intent.describe(room)
    result.update(intent_state=info["intent_state"], missing=info["missing"], problems=info["problems"])
    if info["intent_state"] in ("invalid", "stale"):
        result["passed"] = False
    design = info["intent"] if not info["problems"] else None
    if design and design["checks"]:
        result["intent"] = intent.audit(room, design["checks"])
        result["passed"] &= result["intent"]["passed"]
    return result


def run(cmd, *, timeout=180):
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    log = (proc.stdout + proc.stderr).strip()
    if proc.returncode:
        raise ValueError(log or f"{cmd[0]} 退出码 {proc.returncode}")
    return log


def render(room, mode, out, godot):
    registered = any(Path(e["fileName"]).stem == room.rid for e in world().data["maps"])
    if not registered and mode == "auto":
        mode = "tiled"
    if mode == "godot" and (not registered or not find_godot_bin(godot)):
        raise ValueError("实机截图需要已注册的房间和 Godot 4.4.1")
    if out is None:
        out = Path(tempfile.mkdtemp(prefix="whale-render-"))
    log = run([sys.executable, SKILL / "render_rooms.py", room.path, "--world", world().path, "--mode", mode,
               "--out", out, "--godot", godot])
    actual = "godot" if "GODOT_PNG:" in log else "tiled"
    png = out.resolve() / (room.rid + ".png")
    if not png.is_file() or (mode == "godot" and actual != mode):
        raise ValueError(f"未获得指定截图 {png}，{log}")
    return dict(mode=actual, png=png)


def playthrough_catalog():
    pattern = re.compile(r"\b(?:A[1-6]|FA)_[A-Za-z0-9_]+\b")
    folder = ENGINE / "scripts"
    sources = {p.name: p.read_text(encoding="utf-8") for p in folder.glob("test_*.gd")}
    result = {}
    for name, text in sources.items():
        if "## @playthrough_test" not in text:
            continue
        refs, deps = set(), set()
        parent = name
        while parent in sources and parent not in deps:
            deps.add(parent)
            refs.update(pattern.findall(sources[parent]))
            match = re.search(r'^extends "res://scripts/([^"]+)"', sources[parent], re.M)
            parent = match[1] if match else None
        result[name] = (refs, deps)
    return result


def scripts_for(rid, script=None):
    folder = ENGINE / "scripts"
    matches = []
    for path in sorted(folder.glob("test_*.gd")):
        if script and path.name != script:
            continue
        source = path.read_text(encoding="utf-8")
        if "## @playthrough_test" in source and re.search(rf"\b{re.escape(rid)}\b", source):
            matches.append(path)
    return matches


def playtest(rid, script, godot, trace=None, *, all_rooms=False):
    if not script:
        from .room import Room
        from .intent import read
        named = (read(Room(rid)) or {}).get("playtests", [])
        if len(named) == 1:
            script = named[0]
    matches = scripts_for(rid, script)
    if len(matches) != 1:
        raise ValueError(f"请用 --script 指定唯一引用 {rid} 的已标记脚本，候选 {[p.name for p in matches]}")
    path = matches[0]
    run([sys.executable, ENGINE / "validate_playthrough_tests.py", "--require-tag", path])
    binary = find_godot_bin(godot)
    if not binary or not run([binary, "--headless", "--version"]).startswith("4.4.1."):
        raise ValueError("请用 --godot 指定 Godot 4.4.1")
    from . import TILED
    if trace is not None or storage.FORMAL.parent != TILED:
        from .replay import record
        return record(binary, path, rid, trace, all_rooms=all_rooms)
    log = run([binary, "--headless", "--audio-driver", "Dummy", "--path", ENGINE,
               "--script", "res://scripts/" + path.name], timeout=360)
    if "_PASS" not in log or re.search("SCRIPT ERROR|ERROR:|ObjectDB instances leaked|_FAIL", log):
        raise ValueError(f"未通过实走验收\n{log}")
    return dict(script=path.name, output=log)


def review(room, *, out=None, whitebox=False, mode="auto", godot="", replay=False, script=None):
    """检查、全景、可选实走证据。原有严格检查结果原样保留。"""
    import hashlib
    import json
    from tiled_object_geometry import properties

    dest = Path(out or tempfile.mkdtemp(prefix="whale-review-")).resolve()
    dest.mkdir(parents=True, exist_ok=True)
    result = evaluate(room, whitebox)
    meta = properties(room.data)
    result.update(room=room.rid, whitebox=whitebox, sha256=hashlib.sha256(room.file.raw).hexdigest(),
                  map_notes={k: meta[k] for k in ("showcase_title", "design_note", "showcase_goal",
                                                   "design_anti_cheese") if meta.get(k)},
                  scripts=[p.name for p in scripts_for(room.rid)], playtest=None,
                  preview=render(room, mode, dest, godot))
    from . import TILED
    if storage.FORMAL.parent != TILED and (storage.FORMAL.parent.parent / "base.json").is_file():
        from .changes import report
        delta = report(room, visual=True, out=dest)
        result.update(diff=delta["manifest"], comparison=delta["png"], impact=delta["impact"])
    if replay or script:
        result["playtest"] = playtest(room.rid, script, godot, dest)
        result["passed"] &= result["playtest"]["passed"]
    room.file.check_version()
    path = dest / (room.rid + "-review.json")
    result["manifest"] = path
    path.write_text(json.dumps(result, indent=2, ensure_ascii=False, default=str) + "\n", encoding="utf-8")
    return result
