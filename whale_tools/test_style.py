"""按幕精装、只读风格复核和受限的前两幕视觉更新。"""
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from copy import deepcopy

from whale import Room, build
from whale_tools import style, checks, sandbox, solve, storage
from whale_tools.tiles import WALL

PLANS = Path(__file__).with_name("examples") / "acts"


class Styles(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        home = patch.object(sandbox, "HOME", self.root)
        home.start()
        self.addCleanup(home.stop)
        sandbox.create("visual")
        self.entered = sandbox.use("visual")
        self.entered.__enter__()
        self.addCleanup(self.entered.__exit__, None, None, None)

    def test_lung_parts_check_the_actual_tiled_instances(self):
        room = Room("A3_07")
        result = style.style(room)
        self.assertEqual(result["scenery"][0]["sacs"], 4)
        self.assertFalse(result["issues"])
        layer = next(l for l in room.data["layers"] if l.get("class") == "Scenery")
        layer["objects"][0]["width"] += 1
        self.assertTrue(any("原始尺寸" in issue for issue in style.style(room)["issues"]))

    def test_frozen_requires_opt_in_and_cannot_change_collision_or_objects(self):
        r = Room("A1_01")
        before = deepcopy(r.tiles.grid)
        r.dress()
        self.assertEqual(r.tiles.grid, before)
        with self.assertRaises(ValueError):
            r.save()
        self.assertTrue(r.save(polish=True, dry_run=True)["dry_run"])
        r.save(polish=True)
        r = Room(r.rid)
        r.dress()
        self.assertFalse(r.save(polish=True)["changes"])
        r.carve(0, 0, 32, 18)
        with self.assertRaisesRegex(ValueError, "保留玩法"):
            r.save(polish=True)
        r = Room("A1_01")
        r.objects[0]["x"] += 16
        with self.assertRaisesRegex(ValueError, "保留玩法"):
            storage.verify_polish(r.file)

    def test_lung_stone_ribs_and_tiled_palette_survive_redress(self):
        from tiled_object_geometry import terrain_tint
        for room in storage.FORMAL.glob("03_*/*.tmj"):
            with self.subTest(room=room.stem):
                r = Room(room.stem)
                self.assertFalse(style.style(r)["issues"])
                if room.stem != "A3_09":
                    continue
                original = deepcopy(r.data)
                r.tiles.layers[WALL].pop("tintcolor")
                self.assertTrue(any("Tiled" in s for s in style.style(r)["issues"]))
                r.dress()
                self.assertEqual(original, r.data)
        for room in storage.FORMAL.glob("02_*/*.tmj"):
            r = Room(room.stem)
            self.assertEqual(r.tiles.layers[WALL]["tintcolor"], terrain_tint({"act": 2}), r.rid)

    def test_tiled_preview_tints_terrain_without_changing_fluid(self):
        from PIL import Image
        from render_rooms import pillow_render_tmj
        r = Room("A3_09")
        wall = r.tiles.layers[WALL]
        flow = deepcopy(r.tiles.grid["流体与风道"])
        first = self.root / "tinted.png"
        second = self.root / "raw.png"
        pillow_render_tmj(r.path, first, scale=1)
        wall.pop("tintcolor")
        r.path.write_bytes(r.file.encode())
        pillow_render_tmj(r.path, second, scale=1)
        with Image.open(first) as a, Image.open(second) as b:
            self.assertNotEqual(a.tobytes(), b.tobytes())
            self.assertIn(2, flow)
            for i, kind in enumerate(flow):
                if kind == 2 and not r.tiles.grid[WALL][i]:
                    point = (i % r.tiles.w * 16 + 8, i // r.tiles.w * 16 + 8)
                    self.assertEqual(a.getpixel(point), b.getpixel(point))

    def test_manual_override_round_trip_and_flips(self):
        r = Room("A2_30")
        original = deepcopy(r.data)
        r.dress()
        self.assertEqual(original, r.data)
        self.assertFalse(style.style(r)["issues"])
        i = r.tiles.grid[WALL].index(1)
        old = style.style(r)["materials"]
        r.tiles.layers[WALL]["data"][i] ^= 0x80000000
        self.assertEqual(style.style(r)["materials"], old)
        next(p for p in r.data["properties"] if p["name"] == "shader_id")["value"] = 4
        self.assertTrue(any("着色器" in s for s in style.style(r)["issues"]))

    def test_auto_preserves_existing_art_and_reports_explicit_rebuild(self):
        r = Room("A2_01")
        wall = r.tiles.layers[WALL]
        i = r.tiles.grid[WALL].index(1)
        wall["data"][i] ^= 0x80000000
        before = deepcopy(r.data)
        result = r.dress()
        self.assertEqual(result["status"], "preserved")
        self.assertEqual(r.data, before)
        self.assertGreater(result["rebuild_changes"][WALL], 0)
        self.assertEqual(r.dress(rebuild=True)["rebuild_changes"], result["rebuild_changes"])
        self.assertNotEqual(r.data, before)
        self.assertEqual(r.tiles.grid, Room(r.rid).tiles.grid)
        self.assertFalse(any(r.dress()["rebuild_changes"].values()))

    def test_temple_keeps_authored_layers_without_adding_invisible_tiles(self):
        from tiled_object_geometry import temple_axis_px
        self.assertEqual(temple_axis_px(dict(act=5, mirror_y=9)), 144)
        self.assertEqual(temple_axis_px(dict(act=5), 112), 112)
        self.assertEqual(temple_axis_px(dict(act=3, mirror_y=144)), -1)
        for rid in ("A5_22", "A5_07"):
            r = Room(rid)
            original = deepcopy(r.data)
            report = style.style(r)
            self.assertEqual(report["scene"], "temple")
            self.assertEqual(bool(report["hidden_layers"]), rid == "A5_22")
            self.assertEqual(r.dress()["status"], "temple")
            self.assertEqual(r.data, original)
            with self.assertRaisesRegex(ValueError, "镜殿"):
                r.dress(rebuild=True)

    def test_heart_keeps_artery_and_valve_clear_on_rebuild(self):
        from whale_tools.intent import revision
        for rid in ("A4_02", "A4_09", "A4_14", "A4_15", "A4_19", "A4_20", "A4_21"):
            with self.subTest(room=rid):
                room = Room(rid)
                before = revision(room)
                room.dress(rebuild=True)
                self.assertEqual(revision(room), before)
                self.assertNotIn("beam", style.style(room)["materials"])
                mid = room.tiles.layers["中景背景墙"]["data"]
                self.assertFalse(any(v for i, v in enumerate(mid) if 13 <= i % 32 <= 18))
                if rid == "A4_02":
                    trim = room.tiles.layers["前景修饰"]["data"]
                    self.assertFalse(any(trim[15*32+14:15*32+17]))
                self.assertEqual(room.dress(rebuild=True)["status"], "unchanged")

    def test_heart_hall_windows_require_full_support(self):
        from dress_room import auto_recipe
        anchors = dict(shrines=[], doors=[(0, 12, 1, 3)])
        grid = [1] * (32 * 18)
        grid[8 * 32 + 8] = 2  # 脆岩也不能重新带入船舱。
        for y in (11, 12, 13):
            grid[32*y:32*y+6] = [0] * 6
        def recipe(act):
            return auto_recipe(32, 18, grid, anchors, act)
        heart = recipe(4)
        self.assertFalse(heart["wood_rects"])
        self.assertEqual({z["theme"] for z in heart["mid_zones"]}, {"temple", "rib_window"})
        self.assertIn("shipwreck", {z["theme"] for z in recipe(2)["mid_zones"]})
        for surface in (0, 5):
            grid[10*32:10*32+6] = [surface] * 6
            self.assertNotIn("rib_window", {z["theme"] for z in recipe(4)["mid_zones"]})

    def test_six_different_recipes_preserve_materials(self):
        from dress_room import dress_document
        from whale_tools.tiles import Tiles
        r = Room("A2_01")
        variants = set()
        for act in range(1, 7):
            data = deepcopy(r.data)
            next(p for p in data["properties"] if p["name"] == "act")["value"] = act
            dress_document(data, r.path, rebuild=True)
            tiles = Tiles(r.path, data)
            self.assertEqual(tiles.grid, r.tiles.grid)
            variants.add(tuple(tiles.layers["中景背景墙"]["data"]))
        self.assertEqual(len(variants), 6)

    def test_registered_samples_and_shortcut_diagnostics(self):
        samples = sorted(PLANS.glob("*.json"))
        self.assertEqual({p.stem for p in samples}, {"A4_81", "A4_82", "A6_81", "A6_82"})
        for path in samples:
            build(path.stem, storage.read(path), dry_run=False)
            r = Room(path.stem)
            r.dress()
            r.save()
            self.assertFalse(style.style(r)["issues"])
            if engine := os.environ.get("WHALE_TEST_GODOT"):
                result = solve.solve(r, spawn="start", target=2, ability="base", attempts=4,
                                     frames=400, godot=engine, out=self.root / "test")
                self.assertTrue(result["passed"], path.stem)
        report = style.audit(2)
        self.assertTrue(all(row["room"].startswith("A2_") for row in report["rooms"]))
        self.assertNotIn(("A2_21", "A2_31"), report["linked_passages"])
        self.assertNotIn("A2_21", report["route_review"])
        self.assertNotIn("A2_31", report["route_review"])
        for act in (4, 6):
            folder = storage.room_path(f"A{act}_01").parent
            reports = {r["room"]: r for r in checks.check(folder)}
            for path in samples:
                if path.stem.startswith(f"A{act}_"):
                    result = reports[path.stem]
                    self.assertFalse(result["errors"] + result["warnings"], result)

    def test_jelly_tank_requires_live_channel_and_countdown(self):
        from hard_room_metrics import evaluate_hard_metrics
        room = Room("A2_92")
        def sealed():
            return [w for w in evaluate_hard_metrics(room.path, room.data, True)["warnings"] if "G06]" in w]
        self.assertFalse(sealed())
        room.objects[:] = [o for o in room.objects if not any(
            f["name"] == "countdown_index" for f in o.get("properties", []))]
        self.assertTrue(sealed())
