"""只在临时世界造三角回路。中间房隔成上下两舱后，房号图的环不再成立。"""
import json
from unittest.mock import patch

from whale import Room, register
from whale_tools import sandbox, storage
from whale_tools.test_whale import Fixture


class ChamberTests(Fixture):
    def setUp(self):
        super().setUp()
        for i in range(3):
            rid = f"A3_9{i}"
            self.make_room(rid)
            register(rid, i * 32, 0)
        self.make_room("A3_93")  # 未注册，不能参与统计。
        room = Room("A3_91")
        room.paint("hard", 2, 9, 28, 1)
        room.add("Spawn", 3, 4, spawn_id="top")
        room.add("SpecialOrange", 6, 4, variant=88)
        room.save()
        for a, b, y, sid in [(90,91,3,"top"), (91,90,3,"start"),
                             (91,92,12,"start"), (92,90,12,"start")]:
            room = Room(f"A3_{a}")
            room.add("ExitDoor", 27, y, size=(1,3), direction="right",
                     target_room=f"A3_{b}", target_spawn=sid)
            room.save()
        self.args = ("world", "chambers", "--act", "3")

    def test_split_loop_and_leaf_rewards(self):
        result = self.cli(*self.args)
        self.assertEqual(result["warnings"], [])
        self.assertEqual(len(result["doors"]), 4)
        for name, nodes, rank in [("room_graph",3,1), ("chamber_graph",4,0)]:
            graph = result[name]
            self.assertEqual((graph["node_count"], graph["cycle_rank"]), (nodes,rank))
            self.assertEqual(len(graph["one_way"]), 2)
        graph = result["chamber_graph"]
        self.assertCountEqual(graph["leaves"], ["A3_91@2,2", "A3_91@2,10"])
        upper = result["chambers"]["A3_91@2,2"]
        self.assertEqual(upper["spawns"], ["top"])
        self.assertEqual(upper["rewards"][0]["variant"], 88)
        self.assertEqual(result["doors"][0]["to_chamber"], "A3_91@2,2")
        self.cli("world","chambers","--act","5",code=2)

    def test_sandbox_passable_brittle_and_oneway(self):
        with patch.object(sandbox, "HOME", storage.FORMAL.parent / "home"):
            self.cli("sandbox", "create", "split")
            for material in ("brittle", "oneway"):
                self.cli("--sandbox","split","room","paint","A3_91","--material",material,"--rect","5,9,1,1")
                result = self.cli("--sandbox","split",*self.args)
                self.assertEqual(result["chamber_graph"]["cycle_rank"], 1)
                self.assertEqual(result["sandbox"], "split")
            self.assertEqual(self.cli(*self.args)["chamber_graph"]["cycle_rank"], 0)

    def test_trace_needs_adjacent_frames_correct_chamber_and_nearby_door(self):
        root = storage.FORMAL.parent
        args = (*self.args, "--trace-dir", str(root))
        self.cli(*args, code=2)
        def write(room, samples):
            rows = [dict(room=room, frame=f, entry=s, x=x*16, y=4*16) for f,s,x in samples]
            (root / f"{room}-trace.json").write_text(json.dumps(rows), encoding="utf8")
        write("A3_90", [(1,"start",27), (4,"start",27), (7,"start",4), (10,"start",27)])
        write("A3_91", [(3,"top",4), (5,"start",4), (8,"top",4), (11,"top",4)])
        trace = self.cli(*args)["trace"]
        self.assertEqual(trace["candidate_count"], 1)
        self.assertEqual(trace["candidates"][0]["first_frame"], 11)
        self.assertEqual(len(trace["unmatched"]), 3)
        write("A3_91", [(1,"top",4)])
        self.cli(*args, code=2)

    def test_collect_one_run_and_reject_a_mixed_directory(self):
        from types import SimpleNamespace
        from whale_tools import replay
        root = storage.FORMAL.parent
        dest = root / "trace"
        script = root / "test_route.gd"
        def prepare(binary, temp, observe):
            from pathlib import Path
            from shutil import copyfile
            self.assertTrue(observe)
            world = Path(temp) / replay.TILED.name / "正式关卡" / replay.WORLD
            world.parent.mkdir(parents=True)
            copyfile(storage.FORMAL / replay.WORLD, world)
            rows = [dict(room=room, frame=f, entry=entry, x=x*16, y=64, gravity=1, world=str(world))
                    for room, f, entry, x in [("A3_90",1,"start",27), ("A3_91",2,"top",4)]]
            (root / "whale_trace.jsonl").write_text("\n".join(map(json.dumps, rows)), encoding="utf8")
            return root, [binary]
        run = SimpleNamespace(stdout="ROUTE_PASS", stderr="", returncode=0)
        with patch.object(replay, "prepare", prepare), patch.object(replay, "draw_trace"), \
                patch.object(replay.subprocess, "run", return_value=run) as invoke:
            report = replay.record("godot", script, "A3_90", dest, all_rooms=True)
            self.assertTrue(report["passed"])
            self.assertIn("--fixed-fps", invoke.call_args.args[0])
            with self.assertRaisesRegex(ValueError, "已有回放"):
                replay.record("godot", script, "A3_90", dest, all_rooms=True)
            replay.record("godot", script, "A3_90", root / "single")
            self.assertNotIn("--fixed-fps", invoke.call_args.args[0])
            self.assertFalse((root / "single/A3_91-trace.json").exists())
        self.assertEqual(self.cli(*self.args, "--trace-dir", str(dest))["trace"]["candidate_count"], 1)
