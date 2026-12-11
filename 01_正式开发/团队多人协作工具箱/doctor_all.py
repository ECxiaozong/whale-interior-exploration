#!/usr/bin/env python3
"""汇总正式关卡、示例世界和 Godot 回归结果，可选生成正式关卡实机画廊。"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

TOOLS = Path(__file__).resolve().parent
ENGINE = TOOLS.parent / "Godot4_LDtk实时热重载无字主工程"
TILED = TOOLS.parent / "Tiled_鲸魂曲大世界关卡工程"
WORLD = TILED / "正式关卡/正式大世界.world"
FONT = "/System/Library/Fonts/STHeiti Medium.ttc"
SIZE = (1024, 576)
ENGINE_ERRORS = re.compile(
    r"(?im)^.*(?:(?:\b|\x1b\[[0-9;]*m)ERROR:|ObjectDB instances leaked|resources still in use|RID allocations.*remain).*$"
)


def find_godot(explicit):
    override = explicit or os.environ.get("GODOT_BIN")
    candidates = [override] if override else [
        folder / bundle / "Contents/MacOS/Godot"
        for folder in (Path.home() / "Applications", Path("/Applications"))
        for bundle in ("Godot-4.4.1.app", "Godot.app")
    ] + ["godot", "godot4"]
    issues = []
    for candidate in candidates:
        binary = shutil.which(os.path.expanduser(candidate))
        if not binary:
            continue
        try:
            proc = subprocess.run([binary, "--headless", "--version"], capture_output=True,
                                  text=True, timeout=15, check=True)
        except (OSError, subprocess.SubprocessError) as exc:
            issues.append(str(exc))
            continue
        if re.search(r"^4\.4\.1\b", proc.stdout, re.M):
            return Path(binary).resolve()
        issues.append(f"{binary} 版本为 {proc.stdout.strip()}")
    detail = "，".join(issues) or str(override or "请指定 --godot 或 GODOT_BIN")
    raise ValueError(f"找不到可运行的 Godot 4.4.1（{detail}）")


def run(command, *, timeout=600, engine=False):
    proc = subprocess.run(command, cwd=TOOLS.parent.parent, text=True, errors="replace",
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout,
                          env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"})
    print(proc.stdout, end="", flush=True)
    if proc.returncode:
        raise ValueError(f"退出码 {proc.returncode}")
    issue = ENGINE_ERRORS.search(proc.stdout) if engine else None
    if issue:
        raise ValueError(issue.group().strip())
    return proc.stdout


def room_titles():
    world = json.loads(WORLD.read_text(encoding="utf-8"))
    titles = {}
    for entry in world["maps"]:
        path = WORLD.parent / entry["fileName"]
        room = json.loads(path.read_text(encoding="utf-8"))
        props = {p["name"]: p["value"] for p in room["properties"]}
        rid = props["id"]
        titles[rid] = props.get("showcase_title") or room.get("name") or path.stem
    return titles


def create_gallery(binary, output):
    from PIL import Image, ImageDraw, ImageFont

    titles = room_titles()
    log = run([binary, "--path", ENGINE, "--script", "res://scripts/capture_formal_gallery.gd",
               "--", "--out", output, "--crt", "1"], engine=True)
    if not titles or f"GALLERY_CAPTURE_PASS {len(titles)}" not in log.splitlines():
        raise ValueError("截图数量与正式世界登记的房间数不符")

    columns = 2 if len(titles) <= 8 else 3
    rows = (len(titles) + columns - 1) // columns
    margin, gap, header, caption = 44, 28, 116, 72
    width, height = SIZE
    sheet = Image.new("RGB", (2*margin + columns*width + (columns-1)*gap,
                              header + rows*(height+caption) + (rows-1)*gap + margin), "#F4F3ED")
    draw = ImageDraw.Draw(sheet)
    title_font = ImageFont.truetype(FONT, 46)
    id_font = ImageFont.truetype(FONT, 25)
    name_font = ImageFont.truetype(FONT, 32)
    draw.text((margin, header//2), "鲸魂曲 · 正式关卡实机画廊", font=title_font,
              fill="#173D42", anchor="lm")
    for index, (rid, title) in enumerate(sorted(titles.items())):
        x = margin + (index % columns) * (width + gap)
        y = header + (index // columns) * (height + caption + gap)
        with Image.open(output / f"{rid}.png") as frame:
            if frame.format != "PNG" or frame.size != SIZE:
                raise ValueError(f"{rid} 截图格式或尺寸异常（{frame.format} {frame.size}）")
            rgb = frame.convert("RGB")
            if all(low == high for low, high in rgb.getextrema()):
                raise ValueError(f"{rid} 截图为纯色")
            sheet.paste(rgb, (x, y))
        draw.rectangle((x, y+height, x+width-1, y+height+caption-1), fill="white")
        baseline = y + height + caption//2
        draw.text((x+20, baseline), rid, font=id_font, fill="#35736C", anchor="lm")
        name_x = x + 40 + round(draw.textlength(rid, font=id_font))
        draw.text((name_x, baseline), title, font=name_font, fill="#18343D", anchor="lm")
    target = output / "正式关卡实机画廊总览.png"
    sheet.save(target)
    print(f"{target}（{sheet.width}×{sheet.height}）")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="Godot 4.4.1 可执行文件")
    parser.add_argument("--with-sync", action="store_true", help="运行团队同步离线测试")
    parser.add_argument("--gallery", type=Path, help="实机截图与总览图输出目录")
    parser.add_argument("--quick", action="store_true", help="仅做静态检查与 Python 回归，无需 Godot")
    args = parser.parse_args()
    if args.quick and args.gallery:
        parser.error("--gallery 需要完整总检，请去掉 --quick")
    if sys.version_info < (3, 10):
        parser.error("工程总检需要 Python 3.10 或更新版本")
    results = []

    def check(name, action, *params, **kwargs):
        print(f"\n▶ {name}", flush=True)
        try:
            value = action(*params, **kwargs)
        except (OSError, ValueError, KeyError, ImportError, subprocess.SubprocessError) as exc:
            print(f"🔴 {exc}", flush=True)
            results.append((name, str(exc)))
            return None
        results.append((name, ""))
        return value

    def godot_check(name, action, *params, **kwargs):
        if binary is None:
            results.append((name, "缺少 Godot 4.4.1"))
        else:
            check(name, action, *params, **kwargs)

    python = sys.executable
    whale = TOOLS.parent.parent / "whale.py"
    # 快检由下方历史对比拦截新增警告。完整验收仍要求零警告。
    design = [python, TILED / "validate_room_design.py"]
    check("正式关卡设计体检", run, design if args.quick else [*design, "--strict"])
    check("历史问题对比（新增问题阻断）", run, [python, whale, "world", "regressions"])
    check("正式和示例世界格式与可步行接缝", run, [python, TILED / "validate_tiled_world.py", "--要求可步行接缝"])
    check("Tiled 编辑器、模板和地图测试", run, [python, "-m", "unittest", "discover", "-s", TILED])
    check("房间工具测试", run, [python, "-m", "unittest", "discover", "-s", whale.parent / "whale_tools"])
    check("总检自身测试", run, [python, TOOLS / "test_doctor_all.py"])
    check("示例 01（14房精选示范）设计体检", run,
          [python, TILED / "validate_room_design.py", "--strict",
           TILED / "示例/01_14房精选示范大世界/14房精选示范大世界.world"])
    validator = [python, ENGINE / "validate_ldtk_godot.py"]
    binary = None if args.quick else check("探测 Godot 4.4.1", find_godot, args.godot)
    if binary:
        print(binary)
        check("正式大世界与示例世界综合验收", run, [*validator, "--godot", binary], engine=True)
    else:
        check("Godot 工程静态检查", run, validator)
    if not args.quick:
        tests = sorted((ENGINE / "scripts").glob("test_*.gd"))
        if not tests:
            results.append(("Godot 无头回归", "未发现 scripts/test_*.gd"))
        for script in tests:
            godot_check(f"无头回归 {script.name}", run, [binary, "--headless", "--audio-driver",
                        "Dummy", "--path", ENGINE, "--script", f"res://scripts/{script.name}"],
                        engine=True, timeout=360 if script.name == "test_act3_macro_loops.gd" else 120)
    if args.with_sync:
        check("团队同步离线验收", run, [python, TOOLS / "test_team_sync.py"])
    if args.gallery:
        godot_check("正式关卡实机画廊", create_gallery, binary, args.gallery.expanduser().resolve())

    print("\n工程健康总检　｜　结果")
    for name, reason in results:
        print(f"🔴 失败　{name}　{reason}" if reason else f"🟢 通过　{name}")
    if any(reason for _, reason in results):
        return 1
    print("DOCTOR_QUICK_PASS" if args.quick else "DOCTOR_ALL_PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
