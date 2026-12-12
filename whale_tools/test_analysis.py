"""入口、能力、单向台、沙盒隔离和意图回归。所有施工仅在临时目录中。"""
import json
import shutil
from unittest.mock import patch

from whale import Room, register
from whale_tools import intent, regression, sandbox, storage
from whale_tools.reach import analyze
from whale_tools.test_whale import Fixture


def reachable(room, ability, target, spawn="start"):
    return analyze(room, ability, spawn, target, False)["reachable"][target]


class ReachTests(Fixture):
    def test_no_cross_wall_or_other_spawn(self):
        r = Room.create("A3_90")
        r.carve(1, 2, 12, 12)
        r.carve(14, 2, 12, 12)
        r.add("Spawn", 10, 13)
        r.add("Spawn", 16, 13, spawn_id="east")
        self.assertFalse(reachable(r, "all", "16,13"))
        self.assertTrue(reachable(r, "base", "16,13", "east"))
        self.assertRaises(ValueError, reachable, r, "base", "1,1", "missing")
        r.carve(13, 11, 1, 3)
        gate = r.add("Gate", 13, 11)
        self.assertFalse(reachable(r, "all", "16,13"))
        r.remove(gate)
        # 缓归闸按关闭时的原生矩形阻挡，实际开门时序由 Godot 回放验证。
        r.objects.append(dict(id=gate, type="Act3SlowGate", x=13*16, y=11*16, width=16, height=48))
        self.assertFalse(reachable(r, "all", "16,13"))
        r.objects.pop()
        self.assertTrue(reachable(r, "base", "16,13"))

    def test_jump_and_one_way(self):
        r = self.make_room("A3_90")
        r.paint("oneway", 2, 12, 28, 1)
        r.add("Spawn", 6, 11, spawn_id="upper")
        self.assertFalse(reachable(r, "base", "6,11"))
        self.assertTrue(reachable(r, "shrimp", "6,11"))
        self.assertFalse(reachable(r, "all", "6,15", "upper"))
        r.carve(8, 12, 1, 1)
        self.assertTrue(reachable(r, "base", "6,15", "upper"))

    def test_platform_comparison(self):
        from whale_tools.platforms import compare
        r = self.make_room("A3_90")
        r.paint("oneway", 2, 12, 28, 1)
        r.add("Spawn", 6, 11, spawn_id="upper")
        r.add("SpecialOrange", 6, 15, variant=77)
        locked = compare(r, "upper", frozenset())
        self.assertEqual(locked["blocked_by_oneway"][0]["target"], 77)
        self.assertFalse(locked["requires_drop"])
        r.paint("membrane", 5, 12, 3, 1)
        opened = compare(r, "upper", frozenset())
        self.assertFalse(opened["blocked_by_oneway"])
        self.assertEqual(opened["requires_drop"][0]["drops"], [(6, 12)])
        self.assertFalse(compare(r, "start", frozenset())["requires_drop"])

    def test_explicit_membrane(self):
        r = self.make_room("A3_90")
        r.paint("oneway", 2, 12, 28, 1)
        r.add("Spawn", 6, 11, spawn_id="upper")
        before = intent.revision(r)
        r.stamp("vv", 6, 12)
        r.paint("membrane", 8, 12, 1, 1)
        self.assertNotEqual(before, intent.revision(r))
        self.assertTrue(reachable(r, "base", "6,15", "upper"))
        self.assertEqual([p["width"] for p in r.tiles.platforms()], [4, 3, 21])
        r.dress()
        self.assertEqual([p["material"] for p in r.tiles.platforms()], ["oneway", "membrane", "oneway"])
        self.assertEqual(sum(t["source"].endswith("双向瓣膜.tsj") for t in r.data["tilesets"]), 1)
        r.paint("oneway", 6, 12, 3, 1)
        self.assertEqual(before, intent.revision(r))
        self.assertFalse(reachable(r, "all", "6,15", "upper"))

    def test_ability_profiles(self):
        r = Room.create("A3_90")
        r.carve(8, 2, 3, 14)
        r.add("Spawn", 9, 15)
        self.assertFalse(reachable(r, "shrimp", "9,3"))
        self.assertTrue(reachable(r, "octopus", "8,3"))
        r.paint("slime", 7, 1, 1, 15)
        r.paint("hard_smooth", 11, 1, 1, 15)
        self.assertFalse(reachable(r, "octopus", "8,3"))
        r.water(8, 2, 3, 14, "up")
        self.assertTrue(reachable(r, "puffer", "9,3"))
        self.assertFalse(reachable(r, "base", "9,3"))

    def test_hard_and_soft(self):
        r = self.make_room("A3_90")
        self.assertTrue(reachable(r, "shrimp", "6,8"))
        r.paint("flesh", 2, 16, 28, 1)
        self.assertFalse(reachable(r, "shrimp", "6,8"))
        self.assertTrue(reachable(r, "shrimp", "6,10"))

    def test_brittle_and_acid(self):
        r = Room.create("A3_90")
        r.carve(3, 13, 9, 3)
        r.add("Spawn", 4, 15)
        r.paint("brittle", 6, 13, 1, 3)
        self.assertFalse(reachable(r, "base", "10,15"))
        self.assertTrue(reachable(r, "shrimp", "10,15"))
        r.water(7, 13, 1, 3, "acid")
        self.assertFalse(reachable(r, "all", "10,15"))

    def test_puffer_acid_clearance(self):
        r = Room.create("A3_90")
        r.carve(2, 11, 28, 5)
        r.water(5, 14, 22, 2, "acid")
        r.add("Spawn", 3, 13)
        self.assertFalse(reachable(r,"shrimp","28,13"))
        self.assertTrue(reachable(r,"puffer","28,13"))
        r.paint("hard",12,11,3,2)
        self.assertFalse(reachable(r,"puffer","28,13"))

    def test_spawn_marker_is_feet_and_fallback_is_visible(self):
        r = self.make_room("A3_90")
        r.objects[0]["y"] = 248  # 脚底 y=256，身体中心 y=248
        report = analyze(r, "base", out=False)
        self.assertEqual(report["authored_cell"], (6, 15))
        self.assertEqual(report["start_cell"], (6, 15))
        r.paint("hard", 6, 15, 1, 1)
        report = analyze(r, "base", out=False)
        self.assertEqual(report["start_cell"], (6, 14))

    def test_intent_cli(self):
        r = self.make_room("A3_90")
        self.cli("intent","init",r.rid)
        self.cli("intent","init",r.rid,code=2)
        data = intent.read(r)
        aim = dict(spawn="start", target="6,10", ability="base", expect="blocked")
        data["checks"] = [aim, aim | {"ability":"shrimp","expect":"reachable"}]
        path = storage.FORMAL.parent / "example.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        self.cli("intent","set",r.rid,str(path))
        result = self.cli("room","cheese",r.rid)
        self.assertTrue(result["passed"])
        result = self.cli("room","cheese",r.rid,"--target","6,10","--ability","shrimp",code=1)
        self.assertTrue(result["checks"][0]["candidate"])
        aim["spawn"] = "unknown"
        self.assertRaises(ValueError,intent.validate,r,data)
        out = self.cli("room","reachability",r.rid,"--target","6,10","--out",str(path.parent))
        self.assertTrue((path.parent / "A3_90-reach.png").is_file())
        self.assertTrue(out["reachable"]["6,10"])


class SandboxTests(Fixture):
    def setUp(self):
        super().setUp()
        home = patch.object(sandbox, "HOME", storage.FORMAL.parent / "home")
        home.start()
        self.addCleanup(home.stop)
        self.make_room("A3_90")
        register("A3_90", 0, 0)
        self.cli("sandbox","create","trial")

    def test_snapshot_does_not_write_through(self):
        original = Room("A3_90")
        self.cli("--sandbox","trial","room","paint","A3_90","--material","flesh","--rect","4,2,1,1")
        with sandbox.use("trial"):
            draft = Room("A3_90")
            self.assertNotEqual(original.file.raw, draft.file.raw)
        self.assertEqual(original.file.raw, original.path.read_bytes())
        self.assertRaises(ValueError, draft.save)
        self.assertRaises(ValueError, sandbox.apply, "trial", ["A3_90"], True)
        self.assertEqual(original.file.raw, original.path.read_bytes())
        self.assertRaises(ValueError, sandbox.create, "../escape")
        self.assertRaises(FileExistsError, sandbox.create, "trial")

    def test_concurrent_formal_edit(self):
        with sandbox.use("trial"):
            r = Room("A3_90")
            r.paint("slime", 8, 9, 3, 3)
            r.save()
        original = Room("A3_90")
        original.paint("flesh", 8, 9, 3, 3)
        original.save()
        self.assertEqual(len(sandbox.status("trial")["conflicts"]),1)
        with self.assertRaisesRegex(ValueError,"拒绝覆盖"):
            sandbox.apply("trial",["A3_90"],True)

    def test_dry_run_then_explicit_apply(self):
        # 用真实通过严格校验的地图做样本，移除对未复制房间的出口。
        from whale_tools import TILED
        source = next((TILED / "正式关卡").glob("03_*/A3_02.tmj"))
        doc = storage.read(source)
        # 临时正式区也需要样本房的场景图集和原尺寸 PNG，供合入前的严格检查读取。
        for folder in {(source.parent / ref["source"]).resolve().parent for ref in doc["tilesets"]}:
            if folder != TILED / "tilesets":
                shutil.copytree(folder, storage.FORMAL.parent / folder.relative_to(TILED))
        for layer in doc["layers"]:
            if "objects" in layer:
                layer["objects"] = [o for o in layer["objects"] if o.get("type") != "ExitDoor"]
        with sandbox.use("trial"):
            r = Room("A3_02", doc)
            r.save()
            register("A3_02", 32, 0)
        pending = sandbox.apply("trial",["A3_02"])
        self.assertTrue(pending["dry_run"])
        self.assertFalse(storage.room_path("A3_02").exists())
        sandbox.apply("trial",["A3_02"],True)
        self.assertEqual(Room("A3_02").data,doc)

    def test_baseline_counts_duplicates(self):
        with patch.object(regression,"issues",return_value=["a","a","b"]), patch.object(
                regression.storage,"read",return_value=["a","c"]):
            self.assertEqual(regression.compare(),dict(passed=False,existing=1,added=["a","b"],resolved=["c"]))
