"""整批白模写入、冲突和验收结果。"""
from io import StringIO
import json
from pathlib import Path
from unittest.mock import patch

from whale import build, Room
from whale_tools import checks, storage
from whale_tools.test_whale import Fixture
from whale_tools.world import world

EXAMPLE = Path(__file__).with_name("examples") / "whitebox.json"


class BuildTests(Fixture):
    def test_deferred_exits_do_not_create_active_routes(self):
        from room_graph_analyzer import analyze_topology
        records = {
            "x": dict(act=3, spawns={"start"}, door_structs=[dict(target_room="y", target_spawn="start")]),
            "y": dict(act=4, spawns={"start"}, door_structs=[], defer_cross_act=True),
        }
        graph = analyze_topology(records)
        self.assertEqual(graph["deferred_edges"], ["x->y"])
        self.assertEqual(graph["components"], 2)
        records["y"]["act"] = 3
        self.assertEqual(analyze_topology(records)["components"], 1)

    def test_preview_and_register(self):
        rid = "A3_95"
        preview = self.cli("room", "build", rid, str(EXAMPLE), "--diff")
        self.assertTrue(preview["dry_run"])
        self.assertFalse(storage.room_path(rid).exists())
        self.assertFalse(world().data["maps"])
        actual = self.cli("room", "build", rid, str(EXAMPLE), "--write", "--diff")
        self.assertEqual(preview["changes"], actual["changes"])
        self.assertEqual(len(world().data["maps"]), 1)
        spawn, gate, plate, *_ = Room(rid).entities()
        self.assertEqual(spawn["fields"]["spawn_id"], "start")
        self.assertEqual(plate["fields"]["linked_gate_id"], gate["id"])
        self.assertEqual(checks.check(Room(rid).path, whitebox=True)[0]["warnings"], [])
        self.cli("room", "build", rid, str(EXAMPLE), "--write", code=2)
        self.cli("room", "build", "A3_96", str(EXAMPLE), "--write", code=2)
        self.assertFalse(storage.room_path("A3_96").exists())

    def test_invalid_last_step_does_not_modify_map(self):
        room = self.make_room("A3_95")
        for last in ({"op":"remove","id":99}, {"op":"carve","rect":[True,1,2,2]},
                     {"op":"stamp","text":"#","offset":[1,1]}, {"op":"save"}):
            plan = {"steps":[{"op":"paint", "rect":[6,5,2,1], "material":"slime"}, last]}
            with self.assertRaisesRegex(ValueError, "第 2 步"):
                build(room.rid, plan, dry_run=False)
            self.assertEqual(room.file.raw, room.path.read_bytes())

    def test_existing_map_stdin_and_frozen_act(self):
        room = self.make_room("A3_95")
        plan = {"steps":[{"op":"update","id":1,"at":[8,14]},
                         {"op":"stamp","text":"#~","at":[9,12]}]}
        with patch("sys.stdin", StringIO(json.dumps(plan))):
            self.cli("room", "build", room.rid, "-", "--write")
        self.assertEqual(next(Room(room.rid).entities())["body_px"]["x"], 128)
        with self.assertRaises(ValueError):
            build("A1_01", {"steps":[{"op":"carve","rect":[1,1,1,1]}]}, dry_run=False)

    def test_write_error_rolls_back_first_file(self):
        original = storage.replace
        def write(path, content):
            if path.suffix == ".world":
                raise OSError("world write failed")
            original(path, content)
        with patch.object(storage, "replace", write), self.assertRaisesRegex(OSError, "world write failed"):
            build("A3_95", storage.read(EXAMPLE), dry_run=False)
        self.assertFalse(world().data["maps"])
        self.assertFalse(storage.room_path("A3_95").exists())

    def test_review_reports_missing_or_failed_playtest(self):
        build("A3_95", storage.read(EXAMPLE), dry_run=False)
        dest = storage.FORMAL.parent
        with patch.object(checks, "render", return_value={"mode":"tiled"}):
            args = ("room", "review", "A3_95", "--out", str(dest), "--whitebox")
            report = self.cli(*args)
            self.assertIsNone(report["playtest"])
            self.assertEqual(storage.read(Path(report["manifest"])), report)
            with patch.object(checks, "playtest", return_value={"passed":False}):
                report = self.cli(*args, "--playtest", code=1)
                self.assertFalse(report["passed"])
