"""验证范围和证据链。只在临时副本中回放历史坏落点。"""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from whale import Room
from whale_tools import intent, regression, sandbox, scope, transitions, verify
from whale_tools.cli import parser


class Verification(unittest.TestCase):
    def test_git_paths(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(scope, "ROOT", Path(temp)):
            def git(*args):
                return subprocess.check_output(["git", "-C", temp, *args])
            git("init", "-q")
            paths = [Path(temp) / name for name in ("旧房", "修改", "新增", "未跟踪")]
            for p in paths[:2]:
                p.write_text("{}")
            git("add", ".")
            git("-c", "user.name=unit", "-c", "user.email=unit@example.org", "commit", "-qm", "base")
            paths[0].unlink()
            paths[2].write_text("{}")
            git("add", ".")
            paths[1].write_text("[]")
            paths[3].write_text("{}")
            changed, prior = scope.delta("HEAD")
            self.assertEqual(set(changed), set(paths))
            self.assertEqual(prior(paths[0]), {})
            self.assertIsNone(prior(paths[2]))
            self.assertRaises(ValueError, scope.delta, "--help")

    def test_impact_and_deduplication(self):
        path = Room("A3_13").path
        with patch.object(scope, "delta", return_value=([path], lambda _: None)):
            plan, rooms, edges = scope.select(parser().parse_args(["verify", "--changed"]))
        self.assertEqual(plan["direct"], ["A3_13"])
        self.assertIn("A3_12", rooms)
        self.assertIn("A3_14", rooms)
        self.assertEqual(plan["scripts"].count("test_act3_macro_loops.gd"), 1)
        self.assertTrue(any(e["source"] == "A3_14" and e["target"] == "A3_13" for e in edges))

    def test_world_only_change_and_no_matching_changes(self):
        old = scope.world().data
        moved = next(m for m in old["maps"] if m["fileName"].endswith("/A3_13.tmj"))
        moved["x"] += 16
        args = parser().parse_args(["verify", "--since", "HEAD", "--plan"])
        with patch.object(scope, "delta", return_value=([scope.FORMAL / sandbox.WORLD], lambda _: old)):
            plan = verify.verify(args)
        self.assertEqual(plan["scope"]["direct"], ["A3_13"])
        self.assertEqual(plan["mode"], "plan")
        args.plan = False
        with patch.object(scope, "delta", return_value=([], None)):
            result = verify.verify(args)
        self.assertFalse(result["executed"])
        self.assertNotIn("passed", result)

    def test_static_report_does_not_claim_playthrough(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(transitions, "run") as engine:
            args = parser().parse_args(["verify", "--room", "A3_13", "--static-only", "--out", temp])
            # The static-only report has a distinct status on a clean baseline.
            clean = dict(passed=True, added=[], resolved=[], existing=0, by_category={})
            with patch.object(regression, "compare", return_value=clean):
                result = verify.verify(args)
            engine.assert_not_called()
            self.assertEqual(result["status"], "static_only")
            self.assertEqual(result["coverage"]["counts"]["observed"], 0)
            self.assertFalse(result["coverage"]["runtime_executed"])
            self.assertIn("仅静态检查", Path(result["html"]).read_text())

    def test_real_room_baseline(self):
        result = verify.verify(parser().parse_args(["verify", "--room", "A3_13", "--static-only"]))
        issues = result["regressions"]
        self.assertEqual(issues["room_added"], [])
        self.assertEqual(result["failures"], issues["added"])
        self.assertEqual(sum(issues["by_category"].values()), issues["existing"])
        self.assertEqual(regression.category("room | warning | [空穴硬指标 G08]"), "G08")

    def test_room_regressions_are_not_world_clearance(self):
        here = "A3_13 | warning | 示例"
        elsewhere = "A3_11 | warning | 示例"
        with patch.object(regression, "compare", return_value=dict(
                added=[here, elsewhere], passed=False)):
            scoped = verify.verify(parser().parse_args(["verify", "--room", "A3_13", "--static-only"]))
            self.assertEqual(scoped["status"], "failed")
            self.assertIn(here, scoped["failures"])
            self.assertIn(elsewhere, scoped["failures"])
            self.assertEqual(scoped["regressions"]["room_added"], [here])
            self.assertFalse(scoped["regressions"]["passed"])
            full = verify.verify(parser().parse_args(["verify", "--all", "--static-only"]))
            self.assertIn(here, full["failures"])
            self.assertIn(elsewhere, full["failures"])

    def test_signal_direction_and_unlocks(self):
        design = dict(crossings=[dict(door=1, script="route", orders=[["a", "b"], ["b", "a"]])])
        door = dict(door=1, source="x", target="y", spawn="entrance", mode="authored", direction="left")
        edges = [door, door | dict(door=2, mode="seam")]
        event = dict(source="x", target="y", spawn="entrance", direction=[0, 0], unlocked=["a","b"])
        test = dict(script="route", passed=True, crossings=[event])
        def ok():
            transitions.summarize(edges, [test])
            return verify.evaluate("x", design, edges, [test])[0]["passed"]
        self.assertFalse(ok())
        self.assertFalse(edges[1]["crossed"])
        test["crossings"].append(event | dict(unlocked=["b","other","a"]))
        self.assertTrue(ok())
        test["crossings"].append(event | dict(unlocked=["a"]))
        self.assertFalse(ok())
        test.update(passed=False, crossings=[event])
        self.assertFalse(ok())

    def test_invalid_contract(self):
        r = Room("A3_13")
        data = intent.read(r)
        for field, bad in (("arrivals", dict(spawn="missing")), ("crossings", dict(door=99999)),
                           ("crossings", dict(orders=[["a"], ["a","b"]]))):
            with self.assertRaises(ValueError):
                intent.validate(r, data | {field:[data[field][0] | bad]})

    @unittest.skipUnless(os.environ.get("WHALE_TEST_GODOT"), "需 WHALE_TEST_GODOT")
    def test_return_wind(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(sandbox, "HOME", Path(temp)):
            sandbox.create("wind")
            args = parser().parse_args(["world", "transitions", "--from", "A3_02", "--to", "A3_01",
                                        "--godot", os.environ["WHALE_TEST_GODOT"]])
            with sandbox.use("wind"):
                result = verify.verify(args)
                edge, = result["edges"]
                self.assertEqual(edge["landing"]["form"], "puffer")
                self.assertEqual(edge["landing"]["status"], "wind_supported")
                self.assertEqual(edge["base_landing"]["form"], "base")
                self.assertEqual(result["status"], "passed")
                # The new mouth also has a one-way catch platform. Remove both
                # supports in the sandbox to reproduce the old bounce loop.
                r = Room("A3_01")
                r.water(1, 8, 3, 10, "none")
                r.carve(1, 16, 3, 1)
                r.path.write_bytes(r.file.encode())
                result = verify.verify(args)
                self.assertEqual(result["summary"]["landings"], {"bounce_loop": 1})
                self.assertFalse(result["passed"])

    def test_act3_physical_links(self):
        """水母厅左接拱廊、右接第四幕，余音井直达上画廊，三个门洞双向对齐。"""
        from collections import Counter
        from validate_tiled_world import check_open_seam
        from whale_tools.tiles import WALL

        maps = scope.entries(scope.world().data)
        rooms = {rid: Room(rid) for rid in maps}
        links = {("A3_13", "A3_14"): 1, ("A3_14", "A3_13"): 1,
                 ("A3_13", "A4_01"): 1, ("A4_01", "A3_13"): 1,
                 ("A4_21", "A5_24"): 1, ("A5_24", "A4_21"): 1}
        geometry = {}
        for rid in {rid for pair in links for rid in pair}:
            m, t = maps[rid], rooms[rid].tiles
            origin = m["x"], m["y"]
            air = {(m["x"]+16*(i % t.w), m["y"]+16*(i // t.w))
                   for i, tile in enumerate(t.grid[WALL]) if not tile}
            geometry[rid] = origin, (m["width"], m["height"]), air
        found = Counter()
        passages = {}
        for rid, room in rooms.items():
            for door in room.entities():
                if door["kind"] != "ExitDoor":
                    continue
                f = door["fields"]
                pair = rid, f["target_room"]
                if pair not in links and "A3_14" not in pair:
                    continue
                found[pair] += 1
                self.assertIn(pair, links)
                if pair == ("A3_13", "A4_01"):
                    self.assertTrue(f["use_authored_spawn"])
                    self.assertEqual(f["target_spawn"], "start")
                else:
                    self.assertFalse(f.get("use_authored_spawn", False))
                body = tuple(door["body_px"][k] for k in ("x", "y", "width", "height"))
                check_open_seam(geometry[rid], geometry[pair[1]], body, f["direction"], str(pair))
                passages[pair] = (maps[rid]["y"] + body[1], body[3])
        self.assertEqual(found, links)
        for src, dst in links:
            self.assertEqual(passages[src, dst], passages[dst, src], (src, dst))

        self.assertTrue(intent.audit(rooms["A3_14"])["passed"])

    @unittest.skipUnless(os.environ.get("WHALE_TEST_GODOT"), "需 WHALE_TEST_GODOT")
    def test_bad_return_spawn(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(sandbox, "HOME", Path(temp)):
            sandbox.create("test")
            args = parser().parse_args(["world", "transitions", "--from", "A3_14", "--to", "A3_13",
                                        "--godot", os.environ["WHALE_TEST_GODOT"]])
            with sandbox.use("test"):
                result = verify.verify(args)
                self.assertTrue(result["passed"])
                self.assertEqual(result["summary"]["landings"], {"stable": 1})
                # The live return is a seam. Exercise a broken authored spawn
                # in the sandbox only, above a gap in the receiving floor.
                source = Room("A3_14")
                door = source.objects[source.index(12)]
                self.assertEqual(door["type"], "ExitDoor")
                door["properties"].append(dict(name="use_authored_spawn", type="bool", value=True))
                source.path.write_bytes(source.file.encode())
                r = Room("A3_13")
                r.update(36, at=(27, 15))
                r.carve(26, 15, 4, 3)
                r.path.write_bytes(r.file.encode())
                result = verify.verify(args)
                self.assertFalse(result["passed"])
                self.assertEqual(result["summary"]["landings"], {"fall_reset": 1})
