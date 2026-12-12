#!/usr/bin/env python3
"""构造独立的小地图与世界索引，不写入任何关卡或临时文件。"""
import io
import sys
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.dont_write_bytecode = True
import validate_room_design as design
from build_tiled_world import SETS

ROOT = Path(__file__).resolve().parent
FORMAL = ROOT / "正式关卡/01_第一幕_口腔/测试.tmj"


def room(width=32, height=18):
    def layer(name):
        return dict(name=name, type="tilelayer", width=width, height=height, data=[0] * (width * height))

    terrain = layer("地形墙体")
    terrain["data"] = [
        int(not (5 <= y < height - 4 and (6 if y == 5 else 4) <= x < width - (6 if y == 5 else 4)))
        for y in range(height) for x in range(width)
    ]
    return dict(width=width, height=height, tilewidth=16, tileheight=16,
                properties=[dict(name="id", value="样板"), dict(name="shader_id", value=1),
                            dict(name="camera_mode", value="lock")],
                tilesets=[dict(source=f"../../tilesets/{name}.tsj") for name in SETS],
                layers=[terrain, layer("流体与风道"), layer("伪装假墙"),
                        dict(name="机关与实体", type="objectgroup", objects=[])])


def inspect(doc):
    report = design.Report(FORMAL)
    design.inspect_room(doc, report)
    return report


def rect(doc, layer, x, y, w, h, value):
    for row in range(y, y + h):
        start = row * doc["width"] + x
        doc["layers"][layer]["data"][start:start + w] = [value] * w


class RoomDesignTests(unittest.TestCase):
    def test_carved_room_and_auto_camera(self):
        doc = room()
        doc["properties"].pop()
        report = inspect(doc)
        self.assertEqual((report.errors, report.warnings), ([], []))
        self.assertIn("212/576", report.area)

    def test_thin_box_and_door_opening(self):
        doc = room()
        rect(doc, 0, 1, 1, 30, 16, 0)
        rect(doc, 0, 0, 9, 1, 3, 0)
        warnings = inspect(doc).warnings
        self.assertTrue(any("空方盒" in w for w in warnings))
        self.assertTrue(any("上、下、左、右侧为一格薄框" in w for w in warnings))

    def test_narrow_dark_passage_requires_inner_rock(self):
        shade = {(x, 1) for x in range(32)}
        walls = {(x, y) for x in range(32) for y in (0, 2, 3)}
        self.assertIn("上", design.thin_edges(walls, 32, 18))
        self.assertNotIn("上", design.thin_edges(walls, 32, 18, shade))
        hollow = {(x, 0) for x in range(32)}
        self.assertIn("上", design.thin_edges(hollow, 32, 18, shade))

    def test_forbidden_size_and_shader(self):
        doc = room(33, 18)
        doc["properties"][1]["value"] = True
        errors = inspect(doc).errors
        self.assertTrue(any("房型尺寸" in e for e in errors))
        self.assertTrue(any("shader_id" in e for e in errors))

    def test_formal_tileset_path(self):
        doc = room()
        doc["tilesets"][0]["source"] = "../../../tilesets/墙面2x2材质.tsj"
        self.assertTrue(any("路径" in e for e in inspect(doc).errors))

    def test_scenery_binding_and_animation(self):
        doc = room()
        sheet = dict(source="../../tilesets/胃潮/沉木隘口.scenery.tsj", firstgid=3000)
        doc["tilesets"].append(sheet)
        self.assertTrue(inspect(doc).errors)  # an unbound ninth sheet
        cells = [3000] + [0] * 575
        doc["layers"].append({"type":"tilelayer", "class":"Scenery", "name":"沉木隘口", "data":cells})
        self.assertEqual(inspect(doc).errors, [])
        cells[0] = 3001
        self.assertTrue(any("中间帧" in e for e in inspect(doc).errors))
        sheet["source"] = "../../tilesets/../沉木隘口.scenery.tsj"
        self.assertTrue(inspect(doc).errors)

    def test_lung_sac_tiles_are_static(self):
        doc = room()
        doc["tilesets"].append(dict(source="../../tilesets/肺林/双冠总厅.scenery.tsj", firstgid=3000))
        layer = {"type":"tilelayer", "class":"Scenery", "name":"双冠总厅", "data":list(range(3000, 3576)),
                 "properties":[dict(name="lung_forest", value="fork")]}
        doc["layers"].append(layer)
        self.assertEqual(inspect(doc).errors, [])
        layer["properties"].clear()
        self.assertTrue(any("肺泡光源" in e for e in inspect(doc).errors))

    def test_hall_and_multiscreen_camera(self):
        doc = room(64, 36)
        rect(doc, 0, 0, 0, 64, 36, 1)
        rect(doc, 0, 4, 6, 56, 22, 0)
        self.assertEqual(len(inspect(doc).warnings), 1)
        doc["properties"][-1]["value"] = "snap"
        self.assertEqual(inspect(doc).warnings, [])
        doc = room()
        rect(doc, 0, 3, 4, 26, 11, 0)
        self.assertTrue(any("开放面积" in w for w in inspect(doc).warnings))
        doc["properties"].append(dict(name="room_type", value="hall"))
        self.assertEqual(inspect(doc).warnings, [])

    def test_critical_and_safe_heights(self):
        for rise in (2, 3, 4, 5, 6, 7, 8, 9):
            with self.subTest(rise=rise):
                doc = room()
                rect(doc, 0, 4, 3, 24, 11, 0)
                rect(doc, 0, 16, 14 - rise, 12, rise, 1)
                hits = [w for w in inspect(doc).warnings if "临界台" in w]
                if rise in (3, 6, 8):
                    self.assertEqual(len(hits), 1)
                    self.assertIn(f"(15, 14) → (16, {14-rise})", hits[0])
                else:
                    self.assertEqual(hits, [])

    def test_opposite_lip_and_door_lintel(self):
        doc = room()
        rect(doc, 0, 4, 8, 8, 6, 1)
        rect(doc, 0, 15, 11, 13, 3, 1)
        self.assertTrue(any("(15, 11) → (11, 8)" in w for w in inspect(doc).warnings))
        door = dict(type="ExitDoor", x=12*16, y=8*16, width=16, height=3*16)
        doc["layers"][-1]["objects"].append(door)
        self.assertFalse(any("(11, 8)" in w for w in inspect(doc).warnings))

    def test_empty_fake_wall_and_distant_reward_behind_it(self):
        doc = room()
        rect(doc, 2, 18, 5, 1, 9, 1)
        entities = doc["layers"][-1]["objects"]
        entities.append(dict(type="Spawn", x=80, y=208, width=16, height=16))
        entities.append(dict(type="Orange", gid=526, x=5*16, y=14*16, width=16, height=16))
        self.assertTrue(any("缺少回报" in w for w in inspect(doc).warnings))
        entities[-1]["x"] = 26*16
        self.assertEqual(inspect(doc).warnings, [])

    def test_check_each_fake_wall_separately(self):
        doc = room()
        rect(doc, 2, 8, 12, 1, 1, 1)
        rect(doc, 2, 22, 12, 1, 1, 1)
        doc["layers"][-1]["objects"].append(
            dict(**{"class": "橘子"}, gid=526, x=22*16, y=13*16, width=16, height=16))
        self.assertEqual(inspect(doc).warnings, ["K14 假墙 (8, 12) 附近或墙后缺少回报"])

    def test_dragged_reward_inherits_template_geometry(self):
        doc = room()
        rect(doc, 2, 22, 12, 1, 1, 1)
        orange = dict(template="../../搭图工具箱/06_放补给与收藏/回血红橘子.tj", x=22*16, y=13*16)
        doc["layers"][-1]["objects"].append(orange)
        self.assertEqual(inspect(doc).warnings, [])
        orange["class"] = "尖刺"
        self.assertEqual(inspect(doc).warnings, ["K14 假墙 (22, 12) 附近或墙后缺少回报"])

    def test_reward_across_solid_rock(self):
        doc = room()
        rect(doc, 0, 17, 5, 1, 9, 1)
        rect(doc, 2, 16, 9, 1, 1, 1)
        doc["layers"][-1]["objects"].append(
            dict(type="Orange", gid=526, x=18*16, y=10*16, width=16, height=16))
        self.assertTrue(any("缺少回报" in w for w in inspect(doc).warnings))

    def test_world_ids_overlap_and_touching(self):
        path = FORMAL.with_suffix(".world")
        other = FORMAL.with_name("另一间.tmj")
        entries = [dict(fileName=p.name, x=i*512, y=0, width=512, height=288)
                   for i, p in enumerate((FORMAL, other))]
        docs = {path: {"maps": entries}, FORMAL: room(), other: room()}
        with patch.object(design, "read_json", side_effect=docs.__getitem__):
            self.assertTrue(all(any("id 重复" in e for e in r.errors) for r in design.scan(path)))
            docs[other]["properties"][0]["value"] = "另一间"
            self.assertTrue(all(not r.errors for r in design.scan(path)))
            entries[1]["x"] -= 1
            self.assertTrue(all(any("重叠" in e for e in r.errors) for r in design.scan(path)))
            entries[1].update(fileName=FORMAL.name, x=512)
            self.assertTrue(any("重复注册" in e for e in design.scan(path)[0].errors))

    def test_single_room_compares_ids_in_its_formal_world(self):
        docs = {FORMAL: room(), FORMAL.with_name("另一间.tmj"): room()}
        entries = [dict(fileName=str(p.relative_to(design.DEFAULT_WORLD.parent)),
                        x=i*512, y=0, width=512, height=288) for i, p in enumerate(docs)]
        docs[design.DEFAULT_WORLD] = {"maps": entries}
        with patch.object(design, "read_json", side_effect=docs.__getitem__):
            reports = design.scan(FORMAL)
            self.assertEqual([r.path for r in reports], [FORMAL])
            self.assertTrue(any("id 重复" in e for e in reports[0].errors))

    def test_cli_strict_and_malformed_input(self):
        doc = room()
        doc["properties"][-1]["value"] = "follow"
        def read(path):
            if path.suffix == ".world":
                return {"maps": [dict(fileName=str(FORMAL.relative_to(path.parent)), x=0, y=0, width=512, height=288)]}
            return doc

        with patch.object(design, "read_json", side_effect=read), redirect_stdout(io.StringIO()):
            self.assertEqual(design.main([str(FORMAL)]), 0)
            self.assertEqual(design.main(["--strict", str(FORMAL)]), 1)
            doc["layers"][0]["data"].pop()
            self.assertEqual(design.main([str(FORMAL)]), 1)


if __name__ == "__main__":
    unittest.main()
