#!/usr/bin/env python3
"""验证 16 项反派大星单洞、反无意义空穴、反弱智伪谜题、零穿帮造景硬指标及 dress_room.py 精装器。"""
import copy
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT.parents[1] / ".agents/skills/metroidvania-level-design/scripts"))

import dress_room
import hard_room_metrics as hard
import validate_playthrough_tests as pt_check
import validate_room_design as design
from build_tiled_world import SETS

SHOWCASE = ROOT / "正式关卡/02_第二幕_胃袋/A2_01.tmj"
STUB_PATH = ROOT / "正式关卡/测试/单洞样本.tmj"


def single_chamber():
    # 反例独立构造，正式关卡继续施工也不会改变这组负向断言。
    doc = make_test_doc()
    w, h = doc["width"], doc["height"]
    doc["layers"][0]["data"] = [
        int(x < 2 or x >= w - 2 or y < 2 or y >= h - 2)
        for y in range(h) for x in range(w)
    ]
    return doc


def make_test_doc():
    w, h = 32, 18
    # 构造一间含上下复式实岩隔层 + 中庭分栏墙 + 双腔室的合规骨架房
    data = [1] * (w * h)
    for y in range(3, 8):
        for x in range(4, 15):
            data[y * w + x] = 0
        for x in range(18, 28):
            data[y * w + x] = 0
    for y in range(10, 15):
        for x in range(4, 13):
            data[y * w + x] = 0
        for x in range(16, 28):
            data[y * w + x] = 0
    # 连通竖道与上层单向跳台
    for y in range(7, 11):
        for x in (11, 12, 20, 21):
            data[y * w + x] = 0
    for x in (11, 12):
        data[8 * w + x] = 88  # 单向骨台
    # 打通左右门洞
    for y in (12, 13, 14):
        for x in range(0, 4):
            data[y * w + x] = 0
        for x in range(28, 32):
            data[y * w + x] = 0
    return {
        "width": w, "height": h, "tilewidth": 16, "tileheight": 16,
        "properties": [
            {"name": "id", "type": "string", "value": "T_HARD"},
            {"name": "act", "type": "int", "value": 3},
            {"name": "bgm_track", "type": "string", "value": "act3_lung"},
            {"name": "shader_id", "type": "int", "value": 3},
            {"name": "mirror_y", "type": "int", "value": -1},
            {"name": "camera_mode", "type": "string", "value": "lock"},
        ],
        "tilesets": [{"firstgid": 1 + i * 256, "source": f"../../tilesets/{s}.tsj"} for i, s in enumerate(SETS)],
        "layers": [
            {"id": 1, "name": "地形墙体", "type": "tilelayer", "width": w, "height": h, "data": data},
            {"id": 2, "name": "流体与风道", "type": "tilelayer", "width": w, "height": h, "data": [0] * (w * h)},
            {"id": 3, "name": "机关与实体", "type": "objectgroup", "objects": [
                {"id": 1, "type": "Spawn", "x": 32, "y": 224, "width": 16, "height": 16,
                 "properties": [{"name": "spawn_id", "type": "string", "value": "start"}]},
                {"id": 2, "type": "ExitDoor", "x": 0, "y": 192, "width": 16, "height": 48,
                 "properties": [{"name": "target_room", "type": "string", "value": "A3_01"},
                                {"name": "target_spawn", "type": "string", "value": "s"},
                                {"name": "direction", "type": "string", "value": "left"}]},
                {"id": 3, "type": "ExitDoor", "x": 496, "y": 192, "width": 16, "height": 48,
                 "properties": [{"name": "target_room", "type": "string", "value": "A3_03"},
                                {"name": "target_spawn", "type": "string", "value": "s"},
                                {"name": "direction", "type": "string", "value": "right"}]},
                {"id": 4, "type": "Orange", "x": 96, "y": 112, "width": 16, "height": 16,
                 "properties": [{"name": "orange_id", "type": "string", "value": "o1"}]},
                {"id": 5, "type": "Altar", "x": 400, "y": 96, "width": 32, "height": 32,
                 "properties": [{"name": "ability", "type": "string", "value": ""}, {"name": "act", "type": "int", "value": 3}]},
            ]},
        ],
    }


class HardRoomMetricsTests(unittest.TestCase):
    def test_decorative_and_controlled_chambers_still_require_their_mechanism(self):
        # 删除鲸眼、压板、风车目标或水母，原有轮廓不能单独证明封舱有用途。
        for rid, oid in (("A1_04", 1), ("A1_05", 50), ("A3_05", 14), ("A3_06", 3)):
            with self.subTest(room=rid):
                path = next((ROOT / "正式关卡").glob(f"*/{rid}.tmj"))
                doc = json.loads(path.read_text(encoding="utf-8"))
                objects = next(l for l in doc["layers"] if l["name"] == "机关与实体")["objects"]

                def sealed():
                    return [w for w in hard.evaluate_hard_metrics(path, doc, True)["warnings"] if "G06" in w]

                self.assertFalse(sealed())
                removed = next(o for o in objects if o["id"] == oid)
                objects.remove(removed)
                self.assertTrue(sealed())

    def test_inaccessible_reward_in_sculpture_is_an_error(self):
        path = next((ROOT / "正式关卡").glob("*/A1_04.tmj"))
        doc = json.loads(path.read_text(encoding="utf-8"))
        objects = next(l for l in doc["layers"] if l["name"] == "机关与实体")["objects"]
        objects.append(dict(id=999, type="Orange", x=20*16, y=2*16, width=16, height=16))
        result = hard.evaluate_hard_metrics(path, doc, True)
        self.assertTrue(any("G06" in w and "(20, 2)" in w for w in result["warnings"]))

    def test_dark_sections_must_connect_by_edge_or_overlap(self):
        cells = [{(1, 1), (2, 1)}, {(4, 1)}, {(2, 1), (3, 1)}, {(5, 2)}]
        self.assertCountEqual(hard._dark_passages(cells), [{(x, 1) for x in range(1, 5)}, {(5, 2)}])

    def test_offscreen_rewards_are_not_clamped_to_the_origin(self):
        doc = make_test_doc()
        for oid, kind, x, y in [(101, "Orange", -16, 20), (102, "Altar", 10, -55), (103, "Orange", -4, 10)]:
            doc["layers"][2]["objects"].append(dict(id=oid, type=kind, x=x, y=y, width=16, height=16))
        warnings = " ".join(hard.evaluate_hard_metrics(SHOWCASE, doc, True)["warnings"])
        self.assertIn("Orange#101", warnings)
        self.assertIn("Altar#102", warnings)
        self.assertNotIn("Orange#103 回报未覆盖", warnings)
        self.assertIn("Orange#103 物理体嵌入", warnings)

    def test_reviewed_ledge_does_not_cover_other_jumps(self):
        path = next((ROOT / "正式关卡").glob("*/A1_06.tmj"))
        doc = json.loads(path.read_text(encoding="utf-8"))
        rules = next(p for p in doc["properties"] if p["name"] == "design_exemptions")
        report = design.Report(path)
        design.inspect_room(doc, report, force_hard=True)
        self.assertFalse(any("临界台" in w for w in report.warnings))
        rules["value"] = rules["value"].replace("28,9>29,6", "27,9>29,6")
        report = design.Report(path)
        design.inspect_room(doc, report, force_hard=True)
        self.assertTrue(any("临界台 (28, 9) → (29, 6)" in w for w in report.warnings))
        for rule in ("critical_step[*]", "G06[1,1>2,4]", "critical_step[1,1>2]"):
            self.assertTrue(hard.parse_design_exemptions(rule + ":刻意保留外形")[1])

    def test_reviews_are_specific_to_dead_end_or_trigger_and_gate(self):
        for rid, tag, original, different in [
            ("A1_04", "G08", "19,6", "19,7"),
            ("A1_05", "G09", "23,11>20,11", "23,11>21,11"),
        ]:
            with self.subTest(room=rid):
                path = next((ROOT / "正式关卡").glob(f"*/{rid}.tmj"))
                doc = json.loads(path.read_text(encoding="utf-8"))
                rules = next(p for p in doc["properties"] if p["name"] == "design_exemptions")
                self.assertFalse(any(tag in w for w in hard.evaluate_hard_metrics(path, doc, True)["warnings"]))
                rules["value"] = rules["value"].replace(original, different)
                self.assertTrue(any(tag in w for w in hard.evaluate_hard_metrics(path, doc, True)["warnings"]))

    def test_grounded_object_outside_room_has_actionable_warning(self):
        doc = make_test_doc()
        doc["layers"][2]["objects"].append(
            dict(id=101, type="KeyChest", x=384, y=448, width=16, height=16))
        result = hard.evaluate_hard_metrics(SHOWCASE, doc, force_hard=True)
        self.assertTrue(any("G12" in msg and "KeyChest#101" in msg and "384, 448" in msg
                            for msg in result["warnings"]))

    def test_mirror_role_distinguishes_template_levers_from_ordinary_water(self):
        raw = {"mirror_y": 9}
        lever = dict(kind="鲸脑翻面拉杆", props={"lever_mode": "mirror_flip"},
                     geom=dict(x=80, y=96, w=16, h=16))
        self.assertIsNone(hard.mirror_axis(raw, []))
        self.assertEqual(hard.mirror_axis(raw, [lever]), 144)
        phys = [0] * (32 * 18)
        phys[7*32 + 5] = 1
        links, _ = hard._mirror_geometry(144, [lever], phys, 32, 18)
        self.assertEqual(links, {(5, 6): {(5, 11)}})
        allowed = {(5, 6), (5, 11), (5, 12)}
        self.assertEqual(hard._flood([(5, 6)], allowed, links), allowed)
        self.assertNotIn((5, 6), hard._flood([(5, 11)], allowed, links))
        self.assertEqual(hard._flood([(5, 6)], allowed - {(5, 11)}, links), {(5, 6)})
        self.assertFalse(hard._mirror_geometry(144, [lever], [0]*576, 32, 18)[0])

    def test_dynamic_bridge_is_not_a_wall_and_red_line_support_is_specific(self):
        bridge = dict(kind="MirrorBridge", props={"move_dx": 96}, geom=dict(x=32, y=192, w=32, h=16))
        _, spans = hard._mirror_geometry(144, [bridge], [0]*576, 32, 18)
        self.assertEqual(spans, {(2, 5), (3, 5), (2, 12), (3, 12)})
        for kind, y, warn in [("Altar", 9, True), ("Crate", 9, False), ("Crate", 10, True)]:
            entity = dict(id=1, kind=kind, props={}, cells={(5, y)}, center=(5, y),
                          geom=dict(x=80, y=y*16, w=16, h=16))
            messages = hard._check_puzzles_and_flow(32, 18, [0]*576, {},
                      dict(mirror_y=9, brain_mirror=True), [entity], set(), set())
            self.assertEqual(any("G12" in m for m in messages), warn)

    def test_crate_stack_requires_unbroken_ground_contact(self):
        def crate(x, y, offset=0):
            return dict(id=y, kind="Crate", props={}, cells={(x, y)}, center=(x, y),
                        geom=dict(x=x*16, y=y*16 + offset, w=16, h=16))

        def warnings(boxes):
            phys = [0]*576
            phys[10*32+5] = 1
            messages = hard._check_puzzles_and_flow(32, 18, phys, {}, {}, boxes, set(), set())
            return sum("G12" in msg for msg in messages)

        stack = [crate(5, y) for y in (7, 8, 9)]
        self.assertEqual(warnings(stack), 0)
        self.assertEqual(warnings(stack[:-1]), 2)
        self.assertEqual(warnings([crate(6, 8), stack[-1]]), 1)
        self.assertEqual(warnings([crate(5, 8, -1), stack[-1]]), 1)

    def test_steps_use_local_gravity(self):
        solid = {(4, 6), (5, 12), (12, 11), (13, 14)}
        ordinary = set(design.gravity_steps(solid, 32, 18, set(), None))
        mirror = set(design.gravity_steps(solid, 32, 18, set(), 144))
        self.assertIn(((4, 6), (5, 12)), ordinary)
        self.assertNotIn(((4, 6), (5, 12)), mirror)
        self.assertIn(((13, 14), (12, 11)), mirror)

    def test_indicator_requires_world_source_and_does_not_count_as_three_tasks(self):
        with tempfile.TemporaryDirectory(dir=ROOT / "正式关卡") as tmp:
            root = Path(tmp)
            sample = ROOT / "正式关卡/05_第五幕_鲸脑/A5_21.tmj"
            doc = json.loads(sample.read_text(encoding="utf-8"))
            objects = next(l for l in doc["layers"] if l["name"] == "机关与实体")["objects"]
            lamps = [o for o in objects if hard.properties(o).get("indicator_only")]
            self.assertEqual(len(lamps), 3)
            world = root / "sample.world"
            world.write_text(json.dumps({"maps":[dict(fileName=sample.name, x=0, y=0, width=512, height=288)]}))
            def review():
                (root / sample.name).write_text(json.dumps(doc))
                return design.scan(world)[0]
            report = review()
            self.assertEqual(sum("同步源" in msg for msg in report.errors), 3)
            self.assertFalse(any(tag in msg for msg in report.warnings for tag in ("G06", "G11", "G16")))
            for lamp in lamps:
                next(f for f in lamp["properties"] if f["name"] == "indicator_only")["value"] = False
            report = review()
            self.assertFalse(report.errors)
            for tag in ("G06", "G11"):
                self.assertTrue(any(tag in msg for msg in report.warnings))

    def test_ceiling_merges_only_matching_solids(self):
        self.assertEqual(list(hard._ceiling_edges([1, 1, 0, 1, 1, 0, 2, 2, 8], 3)),
                         [(0, 32, 32), (0, 16, 48), (16, 32, 48), (32, 48, 45)])

    def test_support_follows_mirror_gravity_only_in_mirror_rooms(self):
        def floating(kind, walls, **settings):
            phys = [0] * (32 * 18)
            for y in walls:
                phys[y * 32 + 5] = 1
            obj = dict(id=1, kind=kind, props={}, cells={(5, 11)}, center=(5, 11),
                       geom=dict(x=80, y=176, w=16, h=16))
            issues = hard._check_puzzles_and_flow(32, 18, phys, {}, settings, [obj], set(), set())
            return any("G12" in issue for issue in issues)

        for kind in ("祭坛", "Plate", "Crate", "KeyChest"):
            self.assertTrue(floating(kind, [10], mirror_y=9))
            self.assertFalse(floating(kind, [12], mirror_y=9))
            for axis in (9, 144):
                self.assertFalse(floating(kind, [10], mirror_y=axis, brain_mirror=True))
                self.assertTrue(floating(kind, [12], mirror_y=axis, brain_mirror=True))
                self.assertTrue(floating(kind, [], mirror_y=axis, brain_mirror=True))

    def test_showcase_a2_01_passes_all_hard_gates(self):
        reports = design.scan(SHOWCASE, force_hard=True)
        self.assertEqual(len(reports), 1)
        self.assertEqual(reports[0].errors, [])
        self.assertEqual(reports[0].warnings, [])

    def test_patrick_star_stub_fails_spatial_and_visual_gates_under_hard(self):
        doc = single_chamber()
        res = hard.evaluate_hard_metrics(STUB_PATH, doc, force_hard=True)
        joined = "\n".join(res["warnings"])
        for tag in ("G01", "G02", "G03", "G15", "G16"):
            self.assertIn(tag, joined)

    def test_catches_sealed_bubble_fake_puzzles_and_floating_props(self):
        doc = make_test_doc()
        w = doc["width"]
        # 挖一个 2x2 墙内封闭气泡 (G06)
        for dx, dy in ((1, 1), (2, 1), (1, 2), (2, 2)):
            doc["layers"][0]["data"][dy * w + dx] = 0
        objs = doc["layers"][2]["objects"]
        # 门把手伪谜题：拉杆/开关紧贴闸门平地白送 (G09)
        objs.append({"id": 10, "type": "Gate", "x": 288, "y": 192, "width": 16, "height": 48,
                     "properties": [{"name": "channel", "type": "string", "value": "ez"},
                                    {"name": "requires_plates", "type": "int", "value": 0}]})
        objs.append({"id": 11, "type": "ToggleSwitch", "x": 304, "y": 224, "width": 16, "height": 16,
                     "properties": [{"name": "channel", "type": "string", "value": "ez"}]})
        # 平地直推弱智推箱 (G10) + 悬空祭坛 (G12)
        objs.append({"id": 14, "type": "Plate", "x": 320, "y": 232, "width": 16, "height": 8,
                     "properties": [{"name": "channel", "type": "string", "value": "box_ez"}]})
        objs.append({"id": 12, "type": "Crate", "x": 368, "y": 224, "width": 16, "height": 16,
                     "properties": [{"name": "channel", "type": "string", "value": ""}]})
        objs.append({"id": 13, "type": "Altar", "x": 304, "y": 160, "width": 32, "height": 32,
                     "properties": [{"name": "ability", "type": "string", "value": ""}, {"name": "act", "type": "int", "value": 3}]})
        res = hard.evaluate_hard_metrics(SHOWCASE, doc, force_hard=True)
        joined = "\n".join(res["warnings"])
        for tag in ("G06", "G09", "G10", "G12"):
            self.assertIn(tag, joined)

    def test_single_realm_temple_material_and_gravity(self):
        for rid, axis in (("A5_24", None), ("A5_25", 0)):
            path = ROOT / "正式关卡/05_第五幕_鲸脑" / (rid + ".tmj")
            doc = json.loads(path.read_text(encoding="utf-8"))
            original = copy.deepcopy(doc)
            self.assertEqual(dress_room.dress_document(doc, path)["status"], "temple")
            self.assertEqual(doc, original)
            result = hard.evaluate_hard_metrics(path, doc, force_hard=True)
            self.assertEqual(result["axis"], axis)
            self.assertFalse(any("G15" in w or "G16" in w for w in result["warnings"]))
            realm = next(p for p in doc["properties"] if p["name"] == "act5_realm")
            realm["value"] = "upper" if axis == 0 else "lower"
            self.assertTrue(any("G15" in w for w in hard.evaluate_hard_metrics(path, doc, True)["warnings"]))

    def test_dress_room_preserves_physics_and_eliminates_glitches(self):
        with tempfile.TemporaryDirectory(dir=ROOT / "正式关卡/03_第三幕_肺腔") as tmp:
            p = Path(tmp) / "tmp_room.tmj"
            # tmp 位于 3 层深，调整瓦片相对路径为 ../../../tilesets/
            doc = copy.deepcopy(make_test_doc())
            for ref in doc["tilesets"]:
                ref["source"] = "../" + ref["source"]
            p.write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")
            before_phys = dress_room.decode_physics_grid(doc, p)
            info = dress_room.dress_tmj(p)
            after_doc = json.loads(p.read_text(encoding="utf-8"))
            for ref in after_doc["tilesets"]:
                if ref["source"].startswith("../../tilesets/"):
                    ref["source"] = "../" + ref["source"]
            p.write_text(json.dumps(after_doc, ensure_ascii=False), encoding="utf-8")
            self.assertEqual(dress_room.decode_physics_grid(after_doc, p), before_phys)
            self.assertGreaterEqual(info["distinct_tiles"], 28)
            res = hard.evaluate_hard_metrics(p, after_doc, force_hard=True)
            self.assertEqual(res["errors"], [])
            # 再人为塞入一格悬空斜撑与断头铁链，验证 G13/G14 ERROR 硬拦截
            arch_first = next(r["firstgid"] for r in after_doc["tilesets"] if "鲸腔建筑与中景" in r["source"])
            trim_l = next(l for l in after_doc["layers"] if l["name"] == "前景修饰")
            mid_l = next(l for l in after_doc["layers"] if l["name"] == "中景背景墙")
            trim_l["data"][11 * 32 + 20] = arch_first + 7 * 20 + 6  # 半空无左墙斜撑
            mid_l["data"][11 * 32 + 21] = arch_first + 8 * 20 + 6   # 半空断头铁链
            res_bad = hard.evaluate_hard_metrics(p, after_doc, force_hard=True)
            self.assertGreaterEqual(len(res_bad["errors"]), 2)

    def test_duplicate_doors_spawns_and_design_exemptions(self):
        doc = make_test_doc()
        # 叠加重复 ExitDoor 与重复 Spawn 必须报 ERROR
        objs = doc["layers"][2]["objects"]
        objs.append(copy.deepcopy(objs[0]))
        objs[-1]["id"] = 98
        objs.append(copy.deepcopy(objs[1]))
        objs[-1]["id"] = 99
        rep = design.Report(SHOWCASE)
        design.inspect_room(doc, rep, force_hard=True, whitebox=True)
        err_text = "\n".join(rep.errors)
        self.assertIn("重复堆叠的出口", err_text)
        self.assertIn("重复的出生点", err_text)

        # 校验 design_exemptions：合法中文理由可豁免经验指标，敷衍理由或试图豁免 G12 硬伤必报 ERROR
        stub = single_chamber()
        stub["properties"].append({"name": "design_exemptions", "type": "string",
                                   "value": "G01:章鱼专属大竖井空间锁; G02:全柔肉章鱼井禁放单向台"})
        res_ok = hard.evaluate_hard_metrics(STUB_PATH, stub, force_hard=True, whitebox=True)
        self.assertEqual(res_ok["errors"], [])
        w_ok = "\n".join(res_ok["warnings"])
        self.assertNotIn("G01]", w_ok)
        self.assertNotIn("G02]", w_ok)
        self.assertNotIn("G15]", w_ok)  # whitebox=True 跳过视觉精装检查
        self.assertIn("G03]", w_ok)     # 未声明豁免的指标照常生效

        stub["properties"][-1]["value"] = "G02:太短; G12:企图豁免悬空机关硬伤"
        res_abuse = hard.evaluate_hard_metrics(STUB_PATH, stub, force_hard=True)
        self.assertEqual(len(res_abuse["errors"]), 2)

    def test_playthrough_anti_teleport_checker(self):
        stomach = ROOT.parent / "Godot4_LDtk实时热重载无字主工程/scripts/test_stomach_loop.gd"
        self.assertEqual(pt_check.check_test_file(stomach, require_tag=True), [])
        with tempfile.NamedTemporaryFile("w", suffix=".gd", delete=False, encoding="utf-8") as tf:
            tf.write("## @playthrough_test\nfunc run():\n\thero._respawn_at(Vector2(10, 20))\n\tcrate.global_position = Vector2.ZERO\n")
            bad_p = Path(tf.name)
        try:
            issues = pt_check.check_test_file(bad_p, require_tag=True)
            joined = "\n".join(issues)
            self.assertIn("_respawn_at", joined)
            self.assertIn("修改角色/箱子", joined)
            self.assertIn("反向防偷鸡证明", joined)
        finally:
            bad_p.unlink(missing_ok=True)


if __name__ == "__main__":
    unittest.main()
