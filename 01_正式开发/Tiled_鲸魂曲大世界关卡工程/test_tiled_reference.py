"""地图检查和搭图说明书随实际图集更新。"""
import json
from pathlib import Path
import unittest
from unittest.mock import patch

from PIL import Image, ImageDraw

import build_tiled_mechanisms as mechanisms
import render_formal_overview as overview
from validate_tiled_world import check_open_seam, membrane_cells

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

    def test_vertical_seam_recognizes_only_explicit_drop_tiles(self):
        sheet = json.loads((ROOT / "tilesets/双向瓣膜.tsj").read_text(encoding="utf-8"))
        other = {"tiles": [{"id": 0, "properties": [{"name": "terrain_kind", "value": 5}]},
                           {"id": 1, "properties": [{"name": "terrain_kind", "value": 1},
                                                    {"name": "drop_through", "value": True}]}]}
        drop = membrane_cells({42: sheet, 60: other}, [42 | 0x80000000, 60, 61], 3, 16, 32)
        self.assertEqual(drop, {(16, 32)})
        floor = ((16, 32), (16, 16), set())
        shaft = ((16, 48), (16, 16), {(16, 48)})
        door = (0, 0, 16, 16)
        check_open_seam(floor, shaft, door, "down", "下穿", drop)
        check_open_seam(shaft, floor, door, "up", "上跳", (), drop)
        with self.assertRaises(ValueError):
            check_open_seam(floor, shaft, door, "down", "单向台")
        with self.assertRaises(ValueError):
            check_open_seam(floor, ((32, 32), (16, 16), {(32, 32)}), door, "right", "横道", drop)
        with self.assertRaises(ValueError):
            check_open_seam(floor, (*shaft[:2], set()), door, "down", "下侧封堵", drop)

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

    def test_registered_previews_and_template_anchors(self):
        sheet = mechanisms.read(mechanisms.SHEET)
        samples = [mechanisms.tile_sample(t) for t in sheet["tiles"]]
        self.assertEqual(samples, mechanisms.collect_samples())
        self.assertEqual(mechanisms.sample_fields("Altar", "idle")["ability"], "")
        for path in mechanisms.TOOLBOX.rglob("*.tj"):
            data = mechanisms.read(path)
            link = data.get("tileset")
            if not link:
                continue
            with self.subTest(template=path.name):
                source = (path.parent / link["source"]).resolve()
                self.assertTrue(source.is_file(), source)
                if source != mechanisms.SHEET:
                    continue
                obj = data["object"]
                tile = sheet["tiles"][obj["gid"] - link["firstgid"]]
                self.assertEqual((obj["width"], obj["height"]), (tile["imagewidth"], tile["imageheight"]))

    def test_gate_mode_templates_and_legacy_preview(self):
        modes = ["持续门", "限时门", "解谜门", "永久捷径门"]
        project = mechanisms.read(ROOT / "whale_requiem.tiled-project")
        types = {item["name"]: item for item in project["propertyTypes"]}
        self.assertEqual(types["闸门行为"]["values"], ["沿用旧配置", *modes])
        for name in ("Gate", "闸门"):
            props = {m["name"]: m for m in types[name]["members"]}
            self.assertEqual(props["gate_mode"]["propertyType"], "闸门行为")
            self.assertEqual(props["gate_mode"]["value"], "沿用旧配置")
        tiles = mechanisms.read(mechanisms.SHEET)["tiles"]
        for i, mode in enumerate(modes, 1):
            path = next(mechanisms.TOOLBOX.rglob(f"门型{i}_{mode}.tj"))
            doc = mechanisms.read(path)
            obj, fields = mechanisms.template_objects(path, doc)
            self.assertEqual(fields["gate_mode"], mode)
            self.assertEqual(fields["requires_plates"], 1)
            expected = "energy" if i <= 2 else "bone"
            self.assertEqual(mechanisms.tile_sample(tiles[obj["gid"]-1])[1], expected)
            fields["momentary"] = i > 2
            self.assertEqual(mechanisms.variant_for(obj, fields, 1)[1], expected)
        legacy = {"type":"Gate", "id":12, "width":16, "height":48}
        self.assertEqual(mechanisms.variant_for(legacy, {"requires_plates":1}, 1, {("gate",12)})[1], "energy")
        self.assertEqual(mechanisms.variant_for(legacy, {"requires_plates":1}, 1)[1], "bone")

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
                    self.assertEqual(terrain["tintcolor"], mechanisms.terrain_tint(mechanisms.properties(doc)), room.stem)
            bindings = mechanisms.map_bindings(room, doc)
            for instance, body, sample in mechanisms.room_objects(room, doc):
                with self.subTest(room=room.stem, oid=instance["id"], sample=sample):
                    if body.get("type") in mechanisms.LOGIC_REGIONS:
                        self.assertFalse(body.get("gid"))
                    if not sample:
                        continue
                    # 模板 gid 属于模板图集，实例 gid 属于地图。翻转位不属于图块编号。
                    obj, _, tile = mechanisms.resolve_object(room, instance, bindings)
                    self.assertTrue(obj.get("gid", 0) & 0x0fffffff, "机关缺失贴图")
                    if tile is None:
                        # 旧装饰模板走独立图集，按真实图名核对模板的局部编号。
                        self.assertEqual(sample[0], "DecorProp")
                        self.assertNotIn("gid", instance)
                        path = room.parent / instance["template"]
                        ref = mechanisms.read(path)["tileset"]
                        sheet = mechanisms.read(path.parent / ref["source"])
                        local_id = (obj["gid"] & 0x0fffffff) - ref["firstgid"]
                        images = {t["id"]: Path(t["image"]).stem for t in sheet["tiles"]}
                        self.assertEqual(images.get(local_id), sample[1])
                        continue
                    expected = mechanisms.preview_tile(sample, by_sample)
                    self.assertIsNotNone(expected, "图集中没有同类机关")
                    self.assertEqual(mechanisms.tile_sample(tile)[:2], mechanisms.tile_sample(expected)[:2])
                    # 自定义尺寸可缩放，反推锚点须还原 Tiled 实例，含翻转和贴图外沿。
                    for key, value in mechanisms.tile_geometry(body, tile).items():
                        self.assertAlmostEqual(obj[key], value)

    def test_formal_refresh_is_idempotent(self):
        with patch.object(mechanisms, "write_room") as write:
            self.assertFalse(mechanisms.update_formal(mechanisms.read(mechanisms.SHEET)["tiles"]))
            write.assert_not_called()

    def test_preview_tile_keeps_variant_and_palette(self):
        tiles = {mechanisms.tile_sample(t): t for t in mechanisms.read(mechanisms.SHEET)["tiles"]}
        for sample, tile in tiles.items():
            self.assertEqual(mechanisms.preview_tile(sample, tiles)["id"], tile["id"])
        self.assertIsNone(mechanisms.preview_tile(("Gate", "unknown", 16, 48), tiles))
        lamp = mechanisms.preview_tile(("AnglerLure", "14_stomach", 16, 16), tiles)
        self.assertTrue(mechanisms.tile_sample(lamp)[1].endswith("_stomach"))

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
