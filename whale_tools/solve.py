"""在临时工程中用真实玩家输入试探目标。未搜索到的路线保持未知。"""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from . import checks, intent, replay, TILED
from .reach import Map, abilities, target_cells
from .visual import draw_trace
from .world import world


def jobs(room, spawn=None, target=None, ability=None, expect=None):
    board = Map(room, spawn)
    design = intent.read(room) or {}
    goals = []
    if expect and target is None:
        raise ValueError("--expect 需要 --target")
    if target is None and not spawn and not ability:
        goals = design.get("checks", [])
    if not goals:
        targets = [target] if target is not None else [
            e["id"] for e in board.objects if e["kind"] == "ExitDoor"
            and "from_" + e["fields"]["target_room"] != board.spawn]
        default = ",".join(design.get("required_abilities", [])) or "base"
        for t in targets:
            skill = ability or default
            matches = [c for c in design.get("checks", []) if c["spawn"] == board.spawn
                       and str(c["target"]) == str(t) and abilities(c["ability"]) == abilities(skill)]
            prediction = matches[0]["expect"] if matches else "reachable"
            goals.append(dict(spawn=board.spawn, target=t, ability=skill, expect=expect or prediction))
    if not goals:
        raise ValueError("没有候选出口，请用 --target 指定对象 ID 或 x,y 格坐标")
    result = []
    for goal in goals:
        target = goal["target"]
        cells = target_cells(room, target)
        door = []
        if "," in str(target):
            x, y = next(iter(cells))
            body = dict(x=x*16, y=y*16, width=16, height=16)
        else:
            item = next(e for e in board.objects if str(e["id"]) == str(target))
            body = item["body_px"]
            if item["kind"] == "ExitDoor":
                door = [item["fields"][k] for k in ("target_room", "target_spawn")]
                if sum(e["kind"] == "ExitDoor" and [e["fields"][k] for k in
                       ("target_room", "target_spawn")] == door for e in board.objects) != 1:
                    raise ValueError(f"出口 {target} 的目标房和出生点不唯一")
        result.append(dict(**goal, **body, door=door, skills=sorted(abilities(goal["ability"]))))
    return result


def solve(room, *, spawn=None, target=None, ability=None, expect=None, attempts=8, frames=360, godot="", out=None):
    if not 1 <= attempts <= 32 or not 1 <= frames <= 1800:
        raise ValueError("每条路线可尝试 1–32 次，每次 1–1800 帧")
    if not any(Path(e["fileName"]).stem == room.rid for e in world().data["maps"]):
        raise ValueError("请先在沙盒世界中注册房间")
    goals = jobs(room, spawn, target, ability, expect)
    binary = checks.find_godot_bin(godot)
    if not binary or not checks.run([binary, "--headless", "--version"]).startswith("4.4.1."):
        raise ValueError("请用 --godot 指定 Godot 4.4.1")
    dest = Path(out or tempfile.mkdtemp(prefix="whale-solve-")).resolve()
    dest.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="whale-explore-") as temp:
        project, cmd = replay.prepare(binary, temp)
        shutil.copyfile(Path(__file__).with_name("explore.gd"), project / "explore.gd")
        source = Path(temp) / TILED.name / "正式关卡" / replay.WORLD
        if (source.parent / room.path.parent.name / room.path.name).read_bytes() != room.file.raw:
            raise ValueError("探索期间地图发生变化")
        config = dict(room=room.rid, world=str(source), attempts=attempts, frames=frames, jobs=goals)
        (project / "request.json").write_text(json.dumps(config, ensure_ascii=False), encoding="utf-8")
        env = {k: v for k, v in os.environ.items() if not k.startswith("WR_PLAYTEST_")}
        proc = subprocess.run([*cmd, "--fixed-fps", "60", "--script", "res://explore.gd"],
                              capture_output=True, text=True, env=env, timeout=360)
        log = proc.stdout + proc.stderr
        if proc.returncode or "WHALE_EXPLORE_DONE" not in log or "ERROR:" in log or "leaked" in log:
            raise ValueError("Godot 探索失败\n" + log[-2400:])
        results = json.loads((project / "routes.json").read_text(encoding="utf-8"))
    room.file.check_version()
    routes = []
    for i, (goal, trial) in enumerate(zip(goals, results, strict=True), 1):
        samples = trial.pop("samples")
        reached = trial.get("verified", False)
        outcome = ("bypass" if goal["expect"] == "blocked" else "reached") if reached else "unknown"
        folder = dest / f"{room.rid}-{i}"
        folder.mkdir(exist_ok=True)
        trace = folder / "inputs.json"
        trace.write_text(json.dumps(samples), encoding="utf-8")
        png = draw_trace(Map(room, goal["spawn"]), samples, folder) if samples else None
        routes.append(dict(goal=goal, outcome=outcome, trace=trace, png=png, **trial))
    path = dest / f"{room.rid}-solve.json"
    report = dict(room=room.rid, intent_state=intent.describe(room)["intent_state"], engine="Godot 4.4.1", sha256=hashlib.sha256(room.file.raw).hexdigest(),
                  attempts=attempts, frames=frames, routes=routes, manifest=path,
                  passed=all(r["outcome"] == "reached" for r in routes))
    path.write_text(json.dumps(report, ensure_ascii=False, default=str, indent=2), encoding="utf-8")
    return report
