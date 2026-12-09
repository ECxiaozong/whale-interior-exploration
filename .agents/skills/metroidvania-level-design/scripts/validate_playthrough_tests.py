#!/usr/bin/env python3
"""《鲸魂曲》关卡实走验收脚本反瞬移作弊与双向防偷鸡静态检查器 (validate_playthrough_tests.py)。

专治 Agent 在关卡测试中用 `_respawn_at` / `.global_position =` / `.position =` 瞬移角色或推箱摆拍假测试！

规则：
1. 禁止任何坐标瞬移作弊：严禁出现 `._respawn_at(`、`.position =`、`.global_position =`、`.transform =`、`.global_transform =`；
2. 必须使用真实输入驱动：须包含按键或步行驱动调用（`Input.action_` / `walk(` / `jump_input(` / `shoot(` / `fire_input(` / `pull_lever(` / `_send_action(`）；
3. 必须包含双向防偷鸡证明：须同时包含「正解走通断言」与显式标注 `# ANTI_CHEESE:` 或 `anti_cheese` 函数名的「缺能力/缺前置偷鸡必败断言」。

用法：
  python3 01_正式开发/Godot4_LDtk实时热重载无字主工程/validate_playthrough_tests.py scripts/test_xxx.gd
  python3 01_正式开发/Godot4_LDtk实时热重载无字主工程/validate_playthrough_tests.py --scan-tagged
"""
import argparse
import re
import sys
from pathlib import Path

TELEPORT_PATTERNS = (
    (re.compile(r"\._respawn_at\s*\("), "严禁调用 _respawn_at() 瞬移跳过路径，必须从入口或出生点真实按键走过去"),
    (re.compile(r"\b(hero|player|crate|chute_crate|b_crate|box|salt|raft|mimic|echo|[a-zA-Z0-9_]*crate[a-zA-Z0-9_]*)\s*\.\s*(global_position|position|global_transform|transform)\s*="),
     "严禁直接赋值修改角色/箱子/盐块坐标瞬移摆拍，必须用按键推动或行走"),
    (re.compile(r"\.\s*(global_position|position)\s*[+\-]="), "严禁直接加减修改实体坐标作弊"),
)

INPUT_DRIVER_RE = re.compile(
    r"\b(Input\.action_press|Input\.parse_input_event|walk\s*\(|jump_input\s*\(|shoot\s*\(|fire_input\s*\(|pull_lever\s*\(|_send_action\s*\()"
)
ANTI_CHEESE_RE = re.compile(r"(#\s*ANTI_CHEESE\b|func\s+[a-zA-Z0-9_]*anti_cheese[a-zA-Z0-9_]*\s*\()", re.IGNORECASE)
TAG_RE = re.compile(r"^\s*##\s*@playthrough_test\b", re.MULTILINE)


def find_engine_dir() -> Path:
    for start in (Path.cwd().resolve(), Path(__file__).resolve()):
        for cand in (start, *start.parents):
            eng = cand / "01_正式开发/Godot4_LDtk实时热重载无字主工程"
            if eng.is_dir():
                return eng
            if cand.name == "Godot4_LDtk实时热重载无字主工程" and (cand / "project.godot").is_file():
                return cand
    return Path.cwd().resolve()


def check_test_file(path: Path, require_tag: bool = False) -> list[str]:
    if not path.is_file():
        return [f"{path}: 文件不存在"]
    src = path.read_text(encoding="utf-8")
    issues = []
    if require_tag and not TAG_RE.search(src):
        issues.append(f"{path.name}:1: 缺少关卡实走测试文件头标记 `## @playthrough_test`")

    lines = src.splitlines()
    for lineno, raw_line in enumerate(lines, start=1):
        code = raw_line.split("#", 1)[0]
        if not code.strip():
            continue
        for pat, reason in TELEPORT_PATTERNS:
            if pat.search(code):
                issues.append(f"{path.name}:{lineno}: [瞬移假测拦截] {reason} -> `{raw_line.strip()}`")

    # 若该脚本继承自已含驱动器的父脚本 (如 extends "res://scripts/test_act2_shrimp_quest.gd")，同样允许 walk/shoot
    if not INPUT_DRIVER_RE.search(src):
        issues.append(f"{path.name}: 未检测到任何真实输入驱动调用 (Input.action_press / walk / jump_input / shoot 等)")
    if not ANTI_CHEESE_RE.search(src):
        issues.append(f"{path.name}: 缺少反向防偷鸡证明（须包含 `func test_anti_cheese_*()` 或 `# ANTI_CHEESE:` 标记的缺能力/缺箱子必败断言）")
    return issues


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("files", nargs="*", help="待校验的 GDScript 关卡实走测试脚本路径")
    ap.add_argument("--scan-tagged", action="store_true", help="自动扫描 scripts/ 下所有带 `## @playthrough_test` 标记的测试脚本")
    ap.add_argument("--require-tag", action="store_true", help="强制要求传入的脚本带有 `## @playthrough_test` 标记")
    args = ap.parse_args(argv)

    engine = find_engine_dir()
    targets: list[Path] = []
    if args.scan_tagged:
        for p in sorted((engine / "scripts").glob("test_*.gd")):
            if TAG_RE.search(p.read_text(encoding="utf-8")):
                targets.append(p)
    for f in args.files:
        p = Path(f)
        if not p.is_file() and (engine / f).is_file():
            p = engine / f
        elif not p.is_file() and (engine / "scripts" / f).is_file():
            p = engine / "scripts" / f
        targets.append(p.resolve())

    if not targets and not args.scan_tagged:
        ap.error("请指定至少一个测试脚本，或使用 --scan-tagged")

    failed = False
    for p in dict.fromkeys(targets):
        errs = check_test_file(p, require_tag=args.require_tag)
        if errs:
            failed = True
            print(f"[FAIL] {p.name}")
            for e in errs:
                print(f"  错误  {e}")
        else:
            print(f"[PASS] {p.name} (纯按键实走 + 双向防偷鸡校验通过)")
    if args.scan_tagged and not failed:
        print(f"PLAYTHROUGH_ANTI_TELEPORT_PASS ({len(targets)} tagged files)")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
