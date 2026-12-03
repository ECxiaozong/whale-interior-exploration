#!/usr/bin/env python3
"""在独立工作目录运行 CLI，并以正式 TMJ 原始数据核对 PNG。"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageColor

PROJECT = Path(__file__).resolve().parent
WORLD = PROJECT / "示例/01_14房精选示范大世界/14房精选示范大世界.world"


class FormalOverviewTest(unittest.TestCase):
    def test_current_world(self):
        entries = json.loads(WORLD.read_text(encoding="utf-8"))["maps"]
        self.assertEqual(len(entries), 14)
        expected = {}
        for entry in entries:
            doc = json.loads((WORLD.parent / entry["fileName"]).read_text(encoding="utf-8"))
            rid = next(p["value"] for p in doc["properties"] if p["name"] == "id")
            layers = {layer["name"]: layer for layer in doc["layers"]}
            walls = layers["地形墙体"]["data"]
            empty = walls.count(0)
            exits = [p["value"] for obj in layers["机关与实体"]["objects"]
                     if obj.get("type") == "ExitDoor" for p in obj["properties"] if p["name"] == "target_room"]
            expected[rid] = dict(id=rid, width=doc["width"], height=doc["height"], open_cells=empty,
                                 open_percent=round(100 * empty / len(walls), 2), exits=exits,
                                 fake_wall_cells=sum(bool(v) for v in layers.get("伪装假墙", {}).get("data", [])))

        with tempfile.TemporaryDirectory() as temp:
            output = Path(temp) / "正式总览.png"
            for world_args in (["--world", str(WORLD)],):
                with self.subTest(world_args=world_args):
                    subprocess.run([sys.executable, str(PROJECT / "render_formal_overview.py"),
                                    *world_args, "--out", str(output)], cwd=temp, check=True,
                                   stdout=subprocess.PIPE, text=True)
                    self.assertGreater(output.stat().st_size, 0)
                    with Image.open(output) as png:
                        self.assertEqual(png.format, "PNG")
                        png.load()
                        self.assertGreaterEqual(png.width, 6 * 32 * 15)
                        self.assertGreaterEqual(png.height, 6 * 36)
                        self.assertLess(png.width * png.height, 5_000_000)
                        rooms = json.loads(png.info["rooms"])
                        self.assertEqual(len(rooms), 14)
                        self.assertEqual({r["id"]: r for r in rooms}, expected)
                        # 排除标题与图例，检查墙体、暗芯、K14 和连线确实画进了地图。
                        body = png.crop((0, 56, png.width, png.height-44))
                        colors = {color for _, color in body.getcolors(body.width * body.height)}
                        for color in ("#162238", "#8FA8C2", "#0D1626", "#D97706", "#C084FC", "#2DD4BF"):
                            self.assertIn(ImageColor.getrgb(color), colors)
                    output.unlink()
            self.assertEqual(list(Path(temp).iterdir()), [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
