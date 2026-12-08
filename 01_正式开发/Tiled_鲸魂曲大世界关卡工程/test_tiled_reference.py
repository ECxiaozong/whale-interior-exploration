"""地图检查和搭图说明书随实际图集更新。"""
import json
from pathlib import Path
import unittest

from PIL import Image, ImageDraw

import build_tiled_mechanisms as mechanisms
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

    def test_canvas_colors_cover_formal_objects_and_toolbox_templates(self):
        def read(path):
            return json.loads(path.read_text(encoding="utf-8"))

        defined = {entry["name"] for entry in read(ROOT / "whale_requiem.tiled-project")["propertyTypes"]
                   if entry.get("type") == "class" and "object" in entry.get("useAs", [])}
        formal = ROOT / "正式关卡"
        for entry in read(formal / "正式大世界.world")["maps"]:
            room = formal / entry["fileName"]
            for layer in read(room)["layers"]:
                if layer.get("name") != "机关与实体" and layer.get("class") != "Entities":
                    continue
                for obj in layer.get("objects", []):
                    base = read(room.parent / obj["template"])["object"] if obj.get("template") else {}
                    kind = obj.get("class") or obj.get("type") or base.get("class") or base.get("type")
                    self.assertIn(kind, defined, f"{room.stem} 的对象 {obj['id']} 无编辑器配色")
        for folder in ("搭图工具箱", "常用预设模板"):
            for template in (ROOT / folder).rglob("*.tj"):
                obj = read(template)["object"]
                self.assertIn(obj.get("class") or obj.get("type"), defined, str(template))
                self.assertTrue(obj.get("name"), str(template))

    def test_formal_mechanisms_use_native_tiles(self):
        tiles = mechanisms.read(mechanisms.SHEET)["tiles"]
        by_sample = {mechanisms.tile_sample(tile): tile for tile in tiles}
        self.assertEqual([mechanisms.tile_sample(tile) for tile in tiles[:16]], mechanisms.SAMPLES)
        for room in mechanisms.formal_paths():
            doc = mechanisms.read(room)
            self.assertNotIn("backgroundcolor", doc, room.stem)
            act = mechanisms.properties(doc)["act"]
            has_arch_set = "../../tilesets/鲸腔建筑与中景.tsj" in {r.get("source") for r in doc.get("tilesets", [])}
            if act in mechanisms.ACT_TINTS:
                terrain = next(layer for layer in doc["layers"] if layer["name"] == "地形墙体")
                if not (has_arch_set and "tintcolor" not in terrain):
                    self.assertEqual(terrain["tintcolor"], mechanisms.ACT_TINTS[act], room.stem)
            bindings = mechanisms.map_bindings(room, doc)
            first = next((first for first, path in bindings if path == mechanisms.SHEET), None)
            for instance, body, sample in mechanisms.room_objects(room, doc):
                if body.get("type") in ("Spawn", "ExitDoor", "DarkPocket", "Sunbeam", "DesignNote"):
                    self.assertFalse(instance.get("gid"), (room.stem, instance["id"]))
                if sample:
                    tile = by_sample[sample]
                    self.assertIsNotNone(first, room.stem)
                    self.assertEqual(instance["gid"], first + tile["id"], (room.stem, instance["id"]))
                    self.assertEqual((instance["width"], instance["height"]),
                                     (tile["imagewidth"], tile["imageheight"]))

    def test_decoration_reference(self):
        sheet = ROOT.parent / "Godot4_LDtk实时热重载无字主工程/assets/environment/props/extra_props_decor_sheet.json"
        sprites = set(json.loads(sheet.read_text(encoding="utf-8"))["sprites"]) | {"tendril_veil"}
        manual = (ROOT / "搭图工具箱/00_机关与灯光说明书.md").read_text(encoding="utf-8")
        for key in sprites:
            self.assertIn("`" + key + "`", manual, "装饰速查表遗漏 " + key)

    def test_vflip_mechanism_body_geometry(self):
        from tiled_object_geometry import body_geometry

        lever_tile = {"imagewidth": 16, "imageheight": 21, "_tile_offset_y": 5,
                      "properties": [{"name": "body_height", "value": 16}]}
        self.assertEqual(
            body_geometry({"x": 336, "y": 187, "width": 16, "height": 21, "gid": 0x40000000 | 166}, lever_tile),
            {"x": 336, "y": 176, "width": 16, "height": 16},
        )
        self.assertEqual(
            body_geometry({"x": 80, "y": 112, "width": 16, "height": 21, "gid": 166}, lever_tile),
            {"x": 80, "y": 96, "width": 16, "height": 16},
        )
        angler_tile = {"imagewidth": 16, "imageheight": 28, "_tile_offset_y": 5,
                       "properties": [{"name": "body_height", "value": 16}, {"name": "body_bottom_offset", "value": 7}]}
        self.assertEqual(
            body_geometry({"x": 100, "y": 187, "width": 16, "height": 28, "gid": 0x40000000 | 26}, angler_tile),
            {"x": 100, "y": 176, "width": 16, "height": 16},
        )
