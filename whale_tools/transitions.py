"""收集换房信号和落地证据，区分指定落点、实体接缝与暂封跨幕口。"""
from collections import Counter
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from tiled_object_geometry import properties
from . import checks, replay, sandbox, storage, ENGINE, TILED
from .tiles import FLOW, FLUIDS


def updraft_exit(room, body):
    """Only infer puffer travel for a whole mouth covered by upward flow."""
    left = int(body["x"] // 16)
    right = int((body["x"] + body["width"] - 1) // 16)
    row = int(body["y"] // 16)
    tiles = room.tiles
    return (0 <= row < tiles.h and 0 <= left <= right < tiles.w
            and all(tiles.grid[FLOW][row * tiles.w + x] == FLUIDS.index("up")
                    for x in range(left, right + 1)))


def doors(rooms):
    meta = {rid: properties(r.data) for rid, r in rooms.items()}
    edges = []
    for rid, room in rooms.items():
        for e in room.entities():
            if e["kind"] != "ExitDoor":
                continue
            f = e["fields"]
            target = f["target_room"]
            a, b = meta[rid], meta.get(target, {})
            deferred = a["act"] != b.get("act") and (a.get("defer_cross_act") or b.get("defer_cross_act"))
            mode = "deferred" if deferred else "authored" if f.get("use_authored_spawn") else "seam"
            direction = f["direction"].lower()
            puff = mode == "seam" and direction == "up" and updraft_exit(room, e["body_px"])
            edges.append(dict(source=rid, door=e["id"], target=target, spawn=f["target_spawn"],
                              direction=direction, mode=mode, gate=f.get("blocked_by_gate_id"),
                              form="puffer" if puff else "base"))
    pairs = {(e["source"], e["target"]) for e in edges if e["mode"] != "deferred"}
    for edge in edges:
        edge["reverse_link"] = (edge["target"], edge["source"]) in pairs
    return edges


def launch(cmd, script, timeout, *, accelerated=True):
    try:
        fps = ["--fixed-fps", "60"] if accelerated else []
        p = subprocess.run([*cmd, *fps, "--script", "res://" + script],
                           capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return False, f"{script} 超时，限时 {timeout} 秒"
    log = (p.stdout + p.stderr).strip()
    ok = p.returncode == 0 and "_PASS" in log and not any(
        key in log for key in ("SCRIPT ERROR", "ERROR:", "ObjectDB instances leaked", "_FAIL"))
    return ok, log


def observe(project, cmd, expected, name, deps):
    path = project / "crossings.jsonl"
    path.unlink(missing_ok=True)
    result = dict(script=name, passed=False, rooms=[], crossings=[])
    try:
        checks.run([sys.executable, ENGINE / "validate_playthrough_tests.py", "--require-tag",
                    project / "scripts" / name])
    except ValueError as exc:
        return result | {"log": str(exc)}
    # Standalone scripts drain audio using real time. Only accelerate suites
    # which explicitly wait for the audio thread after stopping playback.
    accelerated = "test_act2_shrimp_quest.gd" in deps
    ok, log = launch(cmd, "scripts/" + name, 360, accelerated=accelerated)
    for line in path.read_text(encoding="utf-8").splitlines() if path.exists() else []:
        event = json.loads(line)
        if Path(event["world"]).resolve() != expected:
            continue
        result["rooms"].append(event["room"])
        if "travel" in event:
            t = event["travel"]
            if (t["target"], t["spawn"]) != (event["room"], event["entry"]):
                ok = False
                log += f"\n换房信号与实际落点不符 {event}"
            else:
                result["crossings"].append(t | {"frame": event["frame"]})
    result["passed"] = ok
    if not ok:
        result["log"] = log[-3000:]
    return result


def run(edges, scripts, godot, frames):
    if frames < 15 or frames > 600:
        raise ValueError("--frames 范围为 15 到 600")
    jobs = [e for e in edges if e["mode"] != "deferred"]
    if not jobs and not scripts:
        return []
    binary = checks.find_godot_bin(godot)
    if not binary or not checks.run([binary, "--headless", "--version"]).startswith("4.4.1."):
        raise ValueError("请用 --godot 指定 Godot 4.4.1")
    with tempfile.TemporaryDirectory(prefix="whale-verify-") as temp:
        project, cmd = replay.prepare(binary, temp, crossings=bool(scripts))
        expected = (Path(temp) / TILED.name / "正式关卡" / sandbox.WORLD).resolve()
        if jobs:
            shutil.copyfile(Path(__file__).with_name("landing.gd"), project / "landing.gd")
            comparisons = [e for e in jobs if e["form"] == "puffer"]
            config = dict(world=str(expected), frames=frames,
                          edges=jobs + [dict(e, form="base") for e in comparisons])
            (project / "arrivals.json").write_text(json.dumps(config), encoding="utf-8")
            ok, log = launch(cmd, "landing.gd", 60 + len(jobs) * 5)
            if not ok:
                raise ValueError(f"落点探测失败\n{log[-2500:]}")
            results = storage.read(project / "landings.json")
            for edge, landing in zip(jobs, results[:len(jobs)], strict=True):
                edge["landing"] = landing
            for edge, landing in zip(comparisons, results[len(jobs):], strict=True):
                edge["base_landing"] = landing
        catalog = checks.playthrough_catalog()
        return [observe(project, cmd, expected, name, catalog[name][1]) for name in scripts]


def crossing_key(e):
    if "mode" in e:
        vector = {"left": (-1, 0), "right": (1, 0), "up": (0, -1), "down": (0, 1)}
        direction = (0, 0) if e["mode"] == "authored" else vector[e["direction"]]
    else:
        direction = tuple(e["direction"])
    return e["source"], e["target"], e["spawn"], direction


def summarize(edges, tests):
    counts = Counter(map(crossing_key, edges))
    seen = {crossing_key(c) for t in tests if t["passed"] for c in t["crossings"]}
    modes, outcomes = Counter(), Counter()
    for e in edges:
        modes[e["mode"]] += 1
        key = crossing_key(e)
        e["crossed"] = key in seen and counts[key] == 1
        outcomes[e.get("landing", {}).get("status", "skipped")] += 1
    return dict(modes=dict(modes), landings=dict(outcomes), crossed=sum(e["crossed"] for e in edges),
                total=len(edges))
