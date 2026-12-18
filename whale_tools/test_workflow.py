"""施工意图、差异图和影响面。可选的 Godot 测试只在临时沙盒变更地图。"""
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

from whale import Room, build, register
from whale_tools import changes, checks, intent, sandbox, solve, storage
from whale_tools.test_whale import Fixture
from whale_tools.test_build import EXAMPLE
from whale_tools.world import world


class IntentLifecycle(Fixture):
    def test_one_transaction_and_automatic_draft(self):
        plan = storage.read(EXAMPLE)
        path = storage.room_path("A3_95").with_suffix(".intent.json")
        result = build("A3_95", plan)
        self.assertTrue(any(c["file"].endswith("intent.json") for c in result["changes"]))
        self.assertFalse(path.exists())
        broken = dict(checks=[dict(spawn="start", target=999, ability="base", expect="blocked")])
        with self.assertRaises(ValueError):
            build("A3_95", plan | {"intent":broken}, dry_run=False)
        self.assertEqual(world().data["maps"], [])
        self.assertFalse(path.exists())
        self.assertFalse(path.with_suffix("").with_suffix(".tmj").exists())
        build("A3_95", plan, dry_run=False)
        info = self.cli("intent", "show", "A3_95")
        self.assertEqual(info["intent_state"], "draft")
        self.assertIn("Gate", info["evidence"]["mechanisms"])
        self.assertEqual({e["kind"] for e in info["evidence"]["channels"]["north"]}, {"Gate", "Plate"})
        self.assertIn("purpose", info["missing"])
        self.cli("intent", "confirm", "A3_95", "--write", code=2)

    def test_preserve_authored_intent_and_detect_drift(self):
        room = self.make_room("A3_90")
        self.assertFalse(room.path.with_suffix(".intent.json").exists())
        spec = dict(purpose="骨台高度", expected_route=["向右走"], forbidden_routes=["直接向上"],
                    checks=[dict(spawn="start", target="6,10", ability="base", expect="blocked")])
        room.save(intent=spec)
        self.assertEqual(self.cli("intent", "show", room.rid)["intent_state"], "recorded")
        room.paint("flesh", 22, 3, 2, 1)
        room.save()
        info = self.cli("room", "inspect", room.rid)
        self.assertEqual(info["intent_state"], "stale")
        self.assertEqual(info["intent"]["purpose"], spec["purpose"])
        self.assertTrue(intent.issues(room))
        self.cli("intent", "check", room.rid, code=1)
        self.assertTrue(self.cli("intent", "confirm", room.rid)["dry_run"])
        self.assertTrue(intent.issues(room))
        self.cli("intent", "confirm", room.rid, "--write")
        self.assertEqual(intent.issues(room), [])
        room.remove(1)
        with self.assertRaises(ValueError):
            room.save()
        self.assertEqual(Room(room.rid).file.raw, room.file.raw)

    def test_stale_draft_cannot_overwrite_live(self):
        r = self.make_room("A3_94")
        register(r.rid, 0, 0)
        r.save(intent={"theme":"不随改图丢失"})
        with patch.object(sandbox, "HOME", storage.FORMAL.parent/"home"):
            sandbox.create("draft")
            with sandbox.use("draft"):
                other = Room(r.rid)
                other.paint("hard", 8, 4, 2, 1)
                other.save()
            with self.assertRaisesRegex(ValueError, "玩法布局"):
                sandbox.apply("draft", [r.rid], write=True)
        self.assertEqual(Room(r.rid).file.raw, r.file.raw)

    def test_plan_writes_authored_intent_with_map(self):
        plan = storage.read(EXAMPLE)
        spec = dict(purpose="联动", expected_route=["压板"], forbidden_routes=["穿门"],
                    checks=[dict(spawn="start", target=2, ability="base", expect="blocked")])
        build("A3_95", plan | {"intent":spec}, dry_run=False)
        r = Room("A3_95")
        self.assertEqual(intent.read(r)["purpose"], "联动")
        self.assertEqual(solve.jobs(r)[0]["expect"], "blocked")
        self.assertEqual(solve.jobs(r,"start","2","base")[0]["expect"], "blocked")
        with self.assertRaises(ValueError):
            solve.jobs(r, target="900")


class SandboxWorkflow(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dest = Path(folder.name)
        change = patch.object(sandbox, "HOME", self.dest)
        change.start()
        self.addCleanup(change.stop)
        sandbox.create("sandbox")

    def test_checkpoint_and_remote_rooms(self):
        original = Room("A5_06").file.raw
        with sandbox.use("sandbox"):
            r = Room("A5_06")
            # 倒挂祭坛的翻转位和贴图锚点必须保留。先核对 API 保护，再模拟 Tiled 水平平移一格。
            with self.assertRaisesRegex(ValueError, "翻转或旋转对象"):
                r.update(31, at=(16, 13))
            altar = r.objects[r.index(31)]
            self.assertTrue(altar["gid"] & 0x40000000)
            altar["x"] += 16
            r.save()
            report = changes.report(r, visual=True, out=self.dest)
            self.assertIn(31, report["objects"])
            self.assertIn("checkpoint_spawn", report["impact"]["save_fields"])
            self.assertIn("A5_18", report["impact"]["incoming"])
            self.assertIn("test_act5_mirror_routes.gd", report["impact"]["candidate_tests"][r.rid])
            with Image.open(report["png"]) as img:
                img.verify()
            sync = changes.report(Room("A5_21"))["impact"]["shared"]
            self.assertIn("A5_22", sync["a5_21_from_a5_22"])
        self.assertEqual(original, Room("A5_06").file.raw)

    def test_detect_accidental_shortcut_and_report(self):
        with sandbox.use("sandbox"):
            room = Room("A3_09")
            self.assertEqual(intent.issues(room), [])
            self.assertTrue(intent.audit(room)["passed"])
            room.paint("hard", 5, 14, 22, 1)
            room.save()
            self.assertFalse(intent.audit(room)["passed"])
            self.assertEqual(len(intent.issues(room)), 2)
            self.assertRaises(ValueError, intent.confirm, room, True)
            with patch.object(checks, "render", return_value={"mode":"tiled"}):
                result = checks.review(room, out=self.dest)
            self.assertFalse(result["passed"])
            diff = storage.read(result["diff"])
            self.assertEqual(sum(c["physics"] for c in diff["cells"]), 22)
            self.assertEqual([r["before"]["matched"] for r in diff["static_routes"]], [True]*3)
            self.assertEqual([r["after"]["matched"] for r in diff["static_routes"]], [False, False, True])
            self.assertEqual(diff["impact"]["intent_state"], "stale")

    @unittest.skipUnless(os.environ.get("WHALE_TEST_GODOT"), "设置 WHALE_TEST_GODOT 运行引擎探索回归")
    def test_real_search_replay_and_bypass(self):
        with sandbox.use("sandbox"):
            r = Room("A3_09")
            opts = dict(attempts=3, godot=os.environ["WHALE_TEST_GODOT"])
            # The entrance wind lifts a puffer that inflates immediately.
            # Include the delayed inflation strategy after the approach.
            report = solve.solve(r, out=self.dest/"original", attempts=10, godot=opts["godot"])
            self.assertEqual([t["outcome"] for t in report["routes"]], ["unknown", "unknown", "reached"])
            success = report["routes"][-1]
            self.assertTrue(success["verified"])
            self.assertEqual(success["destination"], ["A3_10", "from_A3_09"])
            self.assertTrue(any("shoot" in s.get("next_inputs", []) for s in storage.read(success["trace"])))
            r.paint("hard", 5, 14, 22, 1)
            r.save()
            changed = solve.solve(r, out=self.dest/"after", spawn="from_A3_08", target="17", ability="base", **opts)
            self.assertEqual(changed["routes"][0]["outcome"], "bypass")
            self.assertFalse(changed["passed"])
            build("A3_95", storage.read(EXAMPLE), dry_run=False)
            result = solve.solve(Room("A3_95"), out=self.dest/"new", target="10,7", ability="base", **opts)
            self.assertTrue(result["passed"])
