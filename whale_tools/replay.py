"""临时项目加载沙盒中的 Tiled 世界，测试脚本保持原样。"""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

from . import ENGINE, TILED, storage
from .reach import Map
from .room import Room
from .sandbox import copy_project, WORLD
from .visual import draw_trace


def prepare(binary, temp, observe=False, *, crossings=False):
    project = Path(temp) / ENGINE.name
    copy_project(storage.FORMAL.parent, Path(temp) / TILED.name)
    if crossings and (TILED / "示例").is_dir():
        shutil.copytree(TILED / "示例", Path(temp) / TILED.name / "示例")
    for sub in ("assets", "scenes", "scripts", "tests", ".godot"):
        if (ENGINE / sub).exists():
            shutil.copytree(ENGINE / sub, project / sub, ignore=shutil.ignore_patterns("editor"))
    if observe or crossings:
        observer = "crossings.gd" if crossings else "trace_observer.gd"
        shutil.copyfile(Path(__file__).with_name(observer), project / "whale_observer.gd")
    config = (ENGINE / "project.godot").read_text(encoding="utf-8")
    if observe or crossings:
        config = config.replace("[autoload]", '[autoload]\nWhaleObserver="*res://whale_observer.gd"', 1)
    (project / "project.godot").write_text(config, encoding="utf-8")
    cmd = [binary, "--headless", "--audio-driver", "Dummy", "--path", project]
    if not (project / ".godot/imported").exists():
        subprocess.run([*cmd, "--import"], check=True, capture_output=True, timeout=240)
    return project, cmd


def record(binary, script, rid, dest, *, all_rooms=False):
    dest = Path(dest or tempfile.mkdtemp(prefix="whale-route-")).resolve()
    dest.mkdir(parents=True, exist_ok=True)
    if all_rooms and any(dest.glob("*-trace.json")):
        raise ValueError("目录已有回放轨迹，请指定新目录以免混合不同轮次")
    with tempfile.TemporaryDirectory(prefix="whale-godot-") as temp:
        project, cmd = prepare(binary, temp, observe=True)
        if all_rooms:
            cmd.extend(["--fixed-fps", "60"])
        run = subprocess.run([*cmd, "--script", "res://scripts/" + script.name],
                             capture_output=True, text=True, timeout=360)
        log = (run.stdout + run.stderr).strip()
        source = project / "whale_trace.jsonl"
        if not source.is_file():
            raise ValueError("未生成真实回放记录\n" + log)
        expected = (Path(temp) / TILED.name / "正式关卡" / WORLD).resolve()
        registered = {Path(m["fileName"]).stem for m in storage.read(expected)["maps"]} if all_rooms else {rid}
        by_room = {}
        for line in source.read_text(encoding="utf-8").splitlines():
            row = json.loads(line)
            if row["room"] in registered:
                if Path(row.pop("world")).resolve() != expected:
                    raise ValueError(f"测试没有读取指定世界 {expected}")
                by_room.setdefault(row["room"], []).append(row)
        samples = by_room.get(rid)
        if not samples:
            raise ValueError(f"测试未进入 {rid}\n{log}")
        path = dest / (rid+"-trace.json")
        for name, rows in by_room.items():
            (dest / (name + "-trace.json")).write_text(json.dumps(rows, ensure_ascii=False), encoding="utf-8")
        png = draw_trace(Map(Room(rid), samples[0]["entry"] or None), samples, dest)
        ok = run.returncode == 0 and "_PASS" in log and not any(
            t in log for t in ("SCRIPT ERROR","ERROR:","ObjectDB instances leaked","_FAIL"))
        return dict(passed=ok, script=script.name, entries=sorted({r["entry"] for r in samples}),
                    gravity=sorted({r["gravity"] for r in samples}), output=log, trace=path, png=png, samples=len(samples))
