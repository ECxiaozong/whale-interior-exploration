#!/usr/bin/env python3
"""Godot 主工程目录下的关卡实走测试反瞬移检查器快捷入口。"""
import sys
from pathlib import Path

SKILL_SCRIPTS = Path(__file__).resolve().parents[2] / ".agents/skills/metroidvania-level-design/scripts"
sys.path.insert(0, str(SKILL_SCRIPTS))
from validate_playthrough_tests import main

if __name__ == "__main__":
    raise SystemExit(main())
