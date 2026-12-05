"""地图检查和搭图说明书随实际图集更新。"""
import json
from pathlib import Path
import unittest

from PIL import Image, ImageDraw

import render_formal_overview as overview
from validate_tiled_world import check_open_seam

ROOT = Path(__file__).resolve().parent


class TiledReferenceTests(unittest.TestCase):
    def test_seam_requires_opening_at_trigger_on_both_sides(self):
        a = ((0, 0), (32, 48), {(16, 16)})
        b = ((32, 16), (32, 48), {(32, 16)})
        check_open_seam(a, b, (16, 16, 16, 16), "right", "横道")
        check_open_seam(b, a, (0, 0, 16, 16), "left", "回程")
        for target, door in [(b, (16, 0, 16, 16)), ((*b[:2], set()), (16, 16, 16, 16))]:
            with self.assertRaises(ValueError):
                check_open_seam(a, target, door, "right", "横道")
        shaft = ((0, 48), (32, 48), {(16, 48)})
        check_open_seam((*a[:2], {(16, 32)}), shaft, (16, 32, 16, 16), "down", "竖井")

    def test_wall_legend_and_lower_plank(self):
        sheet = json.loads((ROOT / "tilesets/墙面2x2材质.tsj").read_text(encoding="utf-8"))
        kinds = {overview.properties(tile)["terrain_kind"] for tile in sheet["tiles"]}
        self.assertEqual(kinds, set(range(1, len(overview.WALL_NAMES) + 1)))
        for kind in kinds:
            img = Image.new("RGB", (6, 6))
            overview.draw_wall(ImageDraw.Draw(img), 0, 0, kind)
            if kind == 8:
                self.assertEqual(img.getbbox(), (0, 4, 6, 6))

    def test_entity_reference(self):
        toolbox = ROOT / "搭图工具箱"
        manual = (toolbox / "00_机关与灯光说明书.md").read_text(encoding="utf-8")
        for template in toolbox.rglob("*.tj"):
            entity = json.loads(template.read_text(encoding="utf-8"))["object"]
            kind = entity.get("type") or entity["class"]
            self.assertIn(f"`{kind}`" if kind.isascii() else kind, manual, str(template))

    def test_decoration_reference(self):
        sheet = ROOT.parent / "Godot4_LDtk实时热重载无字主工程/assets/environment/props/extra_props_decor_sheet.json"
        sprites = set(json.loads(sheet.read_text(encoding="utf-8"))["sprites"]) | {"tendril_veil"}
        manual = (ROOT / "搭图工具箱/00_机关与灯光说明书.md").read_text(encoding="utf-8")
        for key in sprites:
            self.assertIn("`" + key + "`", manual, "装饰速查表遗漏 " + key)
