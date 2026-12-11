"""复用仓库随附的 Tiled 工具与关卡设计技能。"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TILED = ROOT / "01_正式开发/Tiled_鲸魂曲大世界关卡工程"
ENGINE = ROOT / "01_正式开发/Godot4_LDtk实时热重载无字主工程"
SKILL = ROOT / ".agents/skills/metroidvania-level-design/scripts"
sys.path[:0] = [str(SKILL), str(TILED), str(ENGINE)]
