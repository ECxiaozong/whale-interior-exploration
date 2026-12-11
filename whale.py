"""《鲸魂曲》房间施工入口。用 python3 whale.py --help 或 from whale import Room。"""
from whale_tools.build import build
from whale_tools.room import Room
from whale_tools.sandbox import use as sandbox
from whale_tools.world import connect, register

__all__ = ["Room", "build", "sandbox", "connect", "register"]

if __name__ == "__main__":
    from whale_tools.cli import main
    raise SystemExit(main())
