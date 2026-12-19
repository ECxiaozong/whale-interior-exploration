"""在临时正式区测试，绝不把测试房登记进实际工程。"""
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

from whale import Room, connect, register
from whale_tools import storage, checks, TILED
from whale_tools.cli import main
from whale_tools.tiles import WALL, FLOW
from whale_tools.world import world


class Fixture(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        formal = root / "正式关卡"
        for sample_id in ("A1_01", "A3_01", "A5_02"):
            source = storage.room_path(sample_id)
            folder = formal / source.parent.name
            folder.mkdir(parents=True)
            shutil.copy(source, folder)
            # 临时地图仍通过相对路径继承工具箱模板，保留与正式工程相同的目录层级。
            for layer in storage.read(source)["layers"]:
                for obj in layer.get("objects", []):
                    if obj.get("template"):
                        template = (source.parent / obj["template"]).resolve()
                        target = root / template.relative_to(TILED)
                        target.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copy(template, target)
        for tsj in (TILED / "tilesets").glob("*.tsj"):
            (root / "tilesets").mkdir(exist_ok=True)
            shutil.copy(tsj, root / "tilesets")
        (formal / "正式大世界.world").write_text('{"maps":[],"type":"world"}', encoding="utf-8")
        changed = patch.object(storage, "FORMAL", formal)
        changed.start()
        self.addCleanup(changed.stop)

    def cli(self, *args, code=0):
        stream = StringIO()
        with redirect_stdout(stream):
            result = main([*args, "--json"])
        self.assertEqual(result, code, stream.getvalue())
        return json.loads(stream.getvalue())

    def make_room(self, rid):
        r = Room.create(rid)
        r.carve(2, 2, 28, 14)
        r.add("Spawn", 6, 15)
        r.save()
        return r


class WhaleTests(Fixture):
    def test_cli_dry_run_and_errors(self):
        self.cli("room", "create", "A3_90", "--dry-run")
        self.assertFalse(storage.room_path("A3_90").exists())
        self.cli("room", "create", "A3_90")
        self.cli("room", "create", "A3_90", code=2)
        self.cli("room", "inspect", "../A3_01", code=2)
        self.cli("room", "paint", "A3_90", "--rect", "1,1,2,2", code=2)
        self.cli("room", "carve", "A1_01", "--rect", "2,2,2,2", code=2)
        old = Room("A3_90").file.raw
        diff = self.cli("room", "carve", "A3_90", "--rect", "4,4,2,2", "--dry-run", "--diff")
        self.assertIn([4, 4, 22, 0], diff["changes"][0][WALL])
        self.assertEqual(old, Room("A3_90").file.raw)

    def test_expanded_mechanism_sheet_keeps_old_map_references(self):
        r = self.make_room("A3_90")
        oid = r.add("Orange", 8, 12)
        orange = r.objects[r.index(oid)]
        orange["gid"] |= 0x40000000
        before = r.resolve(orange)[2]
        ref = next(t for t in r.data["tilesets"] if t["source"].endswith("/常用机关.tsj"))
        first = ref["firstgid"]
        # 旧地图仅给常用机关预留了 220 格，下一套图集已占用后续编号。
        stop = first + 220
        r.data["tilesets"].append(dict(firstgid=stop, source="../../tilesets/双向瓣膜.tsj"))
        layer = dict(type="tilelayer", data=[0, first, 0x80000000 | (stop - 1), stop])
        r.data["layers"].append(layer)
        r.add("Orange", 9, 12)
        self.assertEqual(ref["firstgid"], first)
        special = r.add("SpecialOrange", 10, 12, variant=55)
        new = ref["firstgid"]
        self.assertGreater(new, stop)
        self.assertEqual(layer["data"], [0, new, 0x80000000 | (new + 219), stop])
        self.assertTrue(orange["gid"] & 0x40000000)
        self.assertEqual(r.resolve(orange)[2], before)
        from build_tiled_mechanisms import tile_sample
        self.assertEqual(tile_sample(r.resolve(r.objects[r.index(special)])[2])[:2], ("SpecialOrange", "55"))

    def test_ascii_and_locality(self):
        r = Room.create("A3_90")
        r.stamp("BFM=TS_\n~a^<>m.", 2, 2)
        r.water(2, 4, 2, 2)
        r.save()
        r = Room(r.rid)
        self.assertEqual(r.tiles.grid[WALL][66:73], [2,3,4,5,6,7,8])
        self.assertEqual(r.tiles.grid[FLOW][98:105], [1,2,3,4,5,6,0])
        self.assertEqual(r.tiles.layers[FLOW]["data"][130:132], [261,257])
        self.assertRaises(ValueError, r.stamp, "x")
        self.assertRaises(ValueError, r.stamp, "...\n..")
        self.assertRaises(ValueError, r.carve, 31, 2, 2, 1)
        r.data["custom"] = {"manual": True}
        r.tiles.layers[WALL]["data"][0] |= 0x80000000
        r.save()
        self.cli("room", "carve", r.rid, "--rect", "10,10,2,2")
        again = Room(r.rid)
        self.assertTrue(again.data["custom"]["manual"])
        self.assertEqual(again.tiles.layers[WALL]["data"][0], 0x80000000 | 22)

    def test_objects(self):
        r = self.make_room("A3_90")
        gate = r.add("Gate", 12, 13, channel="bridge")
        plate = r.add("PressurePlate", 5, 15, channel="bridge", linked_gate_id=gate)
        r.save()
        self.cli("entity", "update", r.rid, str(plate), "--at", "7,15", "--set", "hold_seconds=2.5")
        ents = self.cli("entity", "list", r.rid)
        self.assertEqual(ents[-1]["body_px"], dict(x=112,y=240,width=16,height=16))
        self.assertEqual(ents[-1]["fields"]["hold_seconds"], 2.5)
        self.assertEqual(ents[-2]["body_px"]["height"], 48)
        self.cli("entity", "remove", r.rid, str(gate), code=2)
        self.cli("entity", "add", r.rid, "Crate", "--at", "3,15", "--set", "typo=true", code=2)
        self.cli("entity", "remove", r.rid, str(plate))
        self.cli("entity", "remove", r.rid, str(gate))
        self.assertEqual(len(Room(r.rid).objects), 1)

    def test_dress(self):
        r = self.make_room("A3_90")
        r.paint("flesh", 2, 2, 3, 4)
        r.water(6, 13, 3, 3)
        r.add("Crate", 9, 15)
        before = r.tiles.grid
        r.dress()
        r.save()
        self.assertEqual(Room(r.rid).tiles.grid, before)
        register(r.rid, -32, -18)
        self.assertIn("verified", checks.check_world()["result"])

    def test_connect_and_register(self):
        for rid in ("A3_90", "A3_91"):
            self.make_room(rid)
        register("A3_90", 0, 0)
        self.assertRaises(ValueError, register, "A3_91", 31, 0)
        register("A3_91", 32, 2)
        connect("A3_90", "A3_91", "right", 10, dry_run=True)
        self.assertEqual(len(Room("A3_90").objects), 1)
        connect("A3_90", "A3_91", "right", 10)
        self.assertRaises(ValueError, connect, "A3_90", "A3_91", "right", 10)
        self.assertEqual(Room("A3_91").objects[-1]["y"], 8*16)
        self.assertIn("verified", checks.check_world(True)["result"])
        self.assertFalse(checks.graph()["broken_links"])

    def test_vertical(self):
        for rid, x, y in (("A3_90",0,0), ("A3_91",3,18)):
            self.make_room(rid)
            register(rid, x, y)
        connect("A3_90","A3_91","down",10)
        self.assertEqual(Room("A3_91").objects[-1]["x"], 7*16)
        self.assertIn("verified", checks.check_world(True)["result"])

    def test_concurrent_edit(self):
        a = self.make_room("A3_90")
        b = self.make_room("A3_91")
        a.carve(2, 1, 1, 1)
        b.carve(2, 1, 1, 1)
        b.path.write_bytes(b.file.raw + b" ")
        self.assertRaises(ValueError, storage.save_all, a.file, b.file)
        self.assertEqual(a.path.read_bytes(), a.file.raw)
        self.assertEqual(b.path.read_bytes(), b.file.raw + b" ")

    def test_bad_connections_do_not_write(self):
        self.make_room("A3_90")
        b = Room.create("A3_91")
        b.save()
        self.assertRaises(ValueError, register, b.rid, 32, 0)
        b.carve(3, 3, 2, 2)
        b.add("Spawn", 3, 3)
        b.save()
        register("A3_90", 0, 0)
        register(b.rid, 32, 0)
        self.assertRaises(ValueError, connect, "A3_90", b.rid, "right", 8)
        self.assertEqual(len(Room("A3_90").objects), 1)
        self.assertEqual(len(world().data["maps"]), 2)

    def test_plate_first_and_duplicate_collectible(self):
        r = self.make_room("A3_90")
        r.add("PressurePlate", 8, 15, channel="north")
        gate = r.add("Gate", 19, 13, channel="north")
        r.add("SpecialOrange", 9, 15, variant=500)
        r.save()
        self.assertEqual(list(Room(r.rid).entities())[1]["fields"]["linked_gate_id"], gate)
        other = self.make_room("A3_91")
        self.assertRaises(ValueError, other.add, "SpecialOrange", 12, 15, variant=500)
        self.assertRaises(ValueError, other.add, "Gate", 12, 17)

    def test_referenced_spawn_cannot_be_removed(self):
        for rid, x in (("A3_90", 0), ("A3_91", 32)):
            self.make_room(rid)
            register(rid, x, 0)
        connect("A3_90", "A3_91", "right", 10)
        r = Room("A3_91")
        r.remove(r.objects[-2]["id"])
        self.assertRaises(ValueError, r.save)
        self.assertEqual(r.path.read_bytes(), r.file.raw)

    def test_template_override_keeps_reference(self):
        from whale_tools.entities import catalog
        r = self.make_room("A3_90")
        template = next(iter(catalog()["Orange"].values()))
        shutil.copy(template, r.path.parent / "orange.tj")
        r.objects.append(dict(id=99, template="orange.tj", x=80, y=128))
        r.update(99, at=(3, 4), orange_id="my_orange")
        r.save()
        reloaded = Room(r.rid)
        self.assertEqual(reloaded.objects[-1]["template"], "orange.tj")
        obj = list(reloaded.entities())[-1]
        self.assertEqual(obj["body_px"]["y"], 64)
        self.assertEqual(obj["fields"]["orange_id"], "my_orange")

    def test_blocked_spawn_and_partial_stamp(self):
        r = Room.create("A3_90")
        r.add("Spawn", 3, 3)
        r.save()
        self.assertRaises(ValueError, register, r.rid, 0, 0)
        r.stamp(" . ", 2, 3)
        r.save()
        register(r.rid, 0, 0)
        self.assertEqual(r.tiles.grid[WALL][98:101], [1, 0, 1])

    def test_failed_second_write_rolls_back_first(self):
        a = self.make_room("A3_90")
        b = self.make_room("A3_91")
        a.carve(2, 1, 1, 1)
        b.carve(2, 1, 1, 1)
        replace = storage.replace

        def fail_second(path, content):
            if path == b.path:
                raise OSError("simulated failure")
            replace(path, content)

        with patch.object(storage, "replace", fail_second):
            self.assertRaises(OSError, storage.save_all, a.file, b.file)
        for room in (a, b):
            self.assertEqual(room.path.read_bytes(), room.file.raw)
