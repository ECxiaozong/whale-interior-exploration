#!/usr/bin/env python3
"""Tiled 工程目录下的语义分区房间精装器快捷入口（转发至关卡设计 Skill 的 dress_room.py）。"""
import sys
from pathlib import Path

SKILL_SCRIPTS = Path(__file__).resolve().parents[2] / ".agents/skills/metroidvania-level-design/scripts"
sys.path.insert(0, str(SKILL_SCRIPTS))
from dress_room import main

if __name__ == "__main__":
    main()
