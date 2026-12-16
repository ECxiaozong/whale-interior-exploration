#!/usr/bin/env python3
"""离线验收。所有 Git 操作和资源写入均在临时目录。"""
import concurrent.futures
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
TOOL = HERE / "team_sync.py"
TILED_ROOMS = Path("01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡")
FIRST_ACT = TILED_ROOMS / "01_第一幕_口腔"
FORMAL_WORLD = TILED_ROOMS / "正式大世界.world"
ROOMS = Path("99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程/whale_requiem")
ENGINE = Path("01_正式开发/Godot4_LDtk实时热重载无字主工程")
CI = Path("05_工程化CI与规范/工程化CI与团队开发规范")


class TeamTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name).resolve()
        self.env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
                        GIT_ALLOW_PROTOCOL="file", GIT_TERMINAL_PROMPT="0", LC_ALL="C",
                        PYTHONDONTWRITEBYTECODE="1")
        self.remote = self.base / "team.git"
        self.alice = self.base / "Alice"
        self.bob = self.base / "Bob"
        self.git(self.base, "init", "--bare", "--initial-branch=main", self.remote)
        self.git(self.base, "clone", self.remote, self.alice)
        self.identity(self.alice)
        for room in ("R01", "R02"):
            self.write(self.alice, ROOMS / (room + ".ldtkl"), '{"floor":0}\n')
        entries = []
        for x, room in enumerate(("A1_01", "A1_02")):
            path = FIRST_ACT / (room + ".tmj")
            props = dict(id=room, act=1, bgm_track="act1_mouth", shader_id=1, mirror_y=-1)
            layers = [dict(name=name, type="tilelayer", data=[0]) for name in ("地形墙体", "流体与风道")]
            spawn = dict(id=1, type="Spawn", x=0, y=0, width=16, height=16,
                         properties=[dict(name="spawn_id", value="start")])
            layers.append(dict(name="机关与实体", type="objectgroup", objects=[spawn]))
            self.write(self.alice, path, json.dumps(dict(width=1, height=1, tilewidth=16, tileheight=16,
                       tilesets=[], layers=layers, properties=[dict(name=k, value=v) for k, v in props.items()])))
            entries.append(dict(fileName=path.relative_to(TILED_ROOMS).as_posix(), x=x*16, y=0, width=16, height=16))
        self.write(self.alice, FORMAL_WORLD, json.dumps(dict(maps=entries)))
        # Use the real world checker without requiring the complete game's assets in each clone.
        checker = HERE.parent.parent / ENGINE / "validate_ldtk_godot.py"
        self.world_checker = (f"import runpy\ncheck = runpy.run_path({str(checker)!r})['check_tiled_world']\n"
                              "def check_tiled_world(path, *, required_rooms):\n"
                              "    assert required_rooms is False\n    check(path, required_rooms=required_rooms)\n")
        self.write(self.alice, ENGINE / "validate_ldtk_godot.py", self.world_checker)
        self.write(self.alice, ENGINE / "scripts/play.gd", "# initial\n")
        self.write(self.alice, ENGINE / "scripts/old.gd", "# retired\n")
        self.git(self.alice, "add", ".")
        self.git(self.alice, "commit", "-m", "初始世界")
        self.git(self.alice, "push", "-u", "origin", "main")
        self.git(self.base, "clone", self.remote, self.bob)
        self.identity(self.bob)

    def invoke(self, root, *cmd, ok=True):
        result = subprocess.run(cmd, cwd=root, env=self.env, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=40)
        if ok:
            self.assertEqual(result.returncode, 0, result.stdout)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout)
        return result.stdout

    def git(self, root, *args):
        return self.invoke(root, "git", *args).strip()

    def tool(self, root, *args, ok=True):
        return self.invoke(root, sys.executable, TOOL, *args, ok=ok)

    def identity(self, root):
        self.git(root, "config", "user.name", root.name)
        self.git(root, "config", "user.email", root.name.lower() + "@example.test")

    @staticmethod
    def write(root, relative, text):
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def head(self):
        return self.git(self.remote, "rev-parse", "main")

    def test_concurrent_ldtk_rooms(self):
        self.concurrent_rooms(ROOMS, ".ldtkl", ("R01", "R02"))

    def test_concurrent_tiled_rooms(self):
        self.concurrent_rooms(FIRST_ACT, ".tmj", ("A1_01", "A1_02"))

    def concurrent_rooms(self, directory, suffix, rooms):
        original = self.head()
        for person, room, other in ((self.alice, rooms[0], self.bob), (self.bob, rooms[1], self.alice)):
            path = directory / (room + suffix)
            data = json.loads((person / path).read_text())
            data["by"] = person.name
            self.write(person, path, json.dumps(data))
            # Force both first pushes to reach the same remote tip before either publishes.
            hook = person / ".git/hooks/pre-push"
            hook.write_text(f'#!/bin/sh\ntouch "../ready-{person.name}"\n'
                            f'i=0\nwhile [ ! -f "../ready-{other.name}" ]; do\n'
                            '  i=$((i+1)); [ "$i" -lt 100 ] || exit 1; sleep 0.05\ndone\n')
            hook.chmod(0o755)
            preview = self.tool(person, "push", "--role", "designer", "--dry-run")
            self.assertIn(f"level({room}):", preview)
            self.assertIn("关卡房间：" + room, preview)
            self.assertEqual(self.git(person, "diff", "--cached", "--name-only"), "")
            self.assertEqual(self.git(person, "rev-parse", "HEAD"), original)
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            jobs = [pool.submit(self.tool, person, "push", "--role", "designer") for person in (self.alice, self.bob)]
            for job in jobs:
                self.assertIn("已同步到团队仓库", job.result())
        for person in (self.alice, self.bob):
            self.tool(person, "pull")
            self.assertEqual(self.git(person, "status", "--porcelain"), "")
            self.assertEqual(self.git(person, "rev-parse", "HEAD"), self.head())
            for room, author in zip(rooms, ("Alice", "Bob")):
                self.assertEqual(json.loads((person / directory / (room + suffix)).read_text())["by"], author)
        self.assertEqual(self.git(self.remote, "rev-list", "--count", "main"), "3")

    def test_broken_room_and_staged_cache(self):
        tip = self.head()
        self.write(self.alice, ROOMS / "R02.ldtkl", '{"layerInstances":[')
        error = self.tool(self.alice, "push", "--role", "designer", "--force", "--skip-checks", ok=False)
        self.assertIn("JSON 不完整", error)
        self.assertEqual(self.git(self.alice, "diff", "--cached", "--name-only"), "")
        self.write(self.alice, ROOMS / "R02.ldtkl", '{"fixed":true}')
        self.write(self.alice, ".godot/imported/cache", "cache")
        self.git(self.alice, "add", "-f", ".godot/imported/cache")
        self.assertIn("缓存或临时", self.tool(self.alice, "push", ok=False))
        self.assertEqual(self.git(self.alice, "rev-parse", "HEAD"), tip)
        self.assertEqual(self.head(), tip)

    def test_broken_tiled_json(self):
        for relative in ("正式关卡/01_第一幕_口腔/A1_03.tmj", "tilesets/地形.tsj", "正式关卡/正式大世界.world"):
            path = TILED_ROOMS.parent / relative
            self.write(self.alice, path, '{"unfinished":')
            self.assertIn("JSON 不完整", self.tool(self.alice, "push", "--role", "designer", "--skip-checks", ok=False))
            self.write(self.alice, path, '{}')

    def test_formal_world_guard(self):
        tip = self.head()
        world = json.loads((self.alice / FORMAL_WORLD).read_text())
        world["maps"][0]["width"] += 16
        self.write(self.alice, FORMAL_WORLD, json.dumps(world))
        for args in (("--dry-run",), ("--skip-checks", "--force")):
            report = self.tool(self.alice, "push", *args, ok=False)
            self.assertIn("正式大世界.world 检查未通过", report)
            self.assertIn("room dimensions", report)
        (self.alice / FORMAL_WORLD).unlink()
        self.assertIn("正式大世界.world 检查未通过", self.tool(self.alice, "push", "--dry-run", ok=False))
        self.assertEqual(self.git(self.alice, "rev-parse", "HEAD"), tip)
        self.assertEqual(self.head(), tip)

    def test_audio_commit_message(self):
        self.write(self.alice, "02_权威美术与音频资产/音频与原声带包/sfx/swim.wav", "sample")
        preview = self.tool(self.alice, "push", "--role", "audio", "--dry-run")
        self.assertIn("提交说明：art(02_权威美术与音频资产): 更新音频", preview)
        for message in ("audio(sfx): 更新音频", "art(音频): update sounds", "更新音频"):
            self.assertIn("中文说明", self.tool(self.alice, "push", "-m", message, "--dry-run", ok=False))

    def test_role_guards_include_deletions(self):
        path = ENGINE / "scripts/play.gd"
        self.write(self.alice, path, "# changed by designer\n")
        (self.alice / ENGINE / "scripts/old.gd").unlink()
        self.write(self.alice, ROOMS / "R01.ldtkl", '{"changed":true}')
        tip = self.head()
        for role in ("designer", "art"):
            report = self.tool(self.alice, "status", "--role", role)
            self.assertIn("其他分工", report)
            self.assertIn(str(path), report)
            self.assertIn("跨角色", self.tool(self.alice, "push", "--role", role, "--skip-checks", ok=False))
        self.assertEqual(self.head(), tip)
        self.tool(self.alice, "push", "--role", "designer", "--force", "-m", "chore: 联合更新")
        self.assertEqual(self.git(self.remote, "log", "-1", "--format=%s"), "chore: 联合更新")

    def test_true_conflict_preserves_commits(self):
        room = ROOMS / "R01.ldtkl"
        for person in (self.alice, self.bob):
            self.write(person, room, json.dumps({"by": person.name}))
        self.tool(self.alice, "push")
        tip = self.head()
        error = self.tool(self.bob, "push", ok=False)
        self.assertIn("与队友", error)
        self.assertIn("git rebase --abort", error)
        self.assertEqual(self.head(), tip)
        self.assertTrue(self.git(self.bob, "ls-files", "-u"))
        self.git(self.bob, "rebase", "--abort")
        self.assertEqual(json.loads((self.bob / room).read_text()), {"by": "Bob"})

    def test_autostash_conflict(self):
        room = ROOMS / "R02.ldtkl"
        self.write(self.alice, room, '{"draw":"Alice"}')
        self.write(self.bob, room, '{"draw":"Bob"}')
        self.tool(self.alice, "push")
        self.assertIn("stash", self.tool(self.bob, "pull", ok=False))
        self.assertTrue(self.git(self.bob, "stash", "list"))
        self.assertTrue(self.git(self.bob, "ls-files", "-u"))

    def test_room_intent_belongs_to_designer(self):
        intent = TILED_ROOMS / "03_第三幕_肺腔/A3_09.intent.json"
        self.write(self.alice, intent, "{")
        self.assertIn("JSON 不完整", self.tool(self.alice, "push", "--role", "designer", "--dry-run", ok=False))
        self.write(self.alice, intent, "{}")
        preview = self.tool(self.alice, "push", "--role", "designer", "--dry-run")
        self.assertIn("第三幕关卡设计（肺腔）：A3_09", preview)
        self.assertIn("其他分工", self.tool(self.alice, "push", "--role", "code", "--dry-run", ok=False))

    def test_validators(self):
        tip = self.head()
        scripts = [TILED_ROOMS.parent / "validate_tiled_world.py", Path("whale.py"), ROOMS.parent / "validate_ldtk_world.py", ENGINE / "validate_ldtk_godot.py",
                   CI / "sync_assets_to_builds.py"]
        for script in scripts:
            content = self.world_checker if script.parent == ENGINE else ""
            self.write(self.alice, script, content + "if __name__ == '__main__': raise SystemExit('验收不通过')\n")
        for script in scripts:
            self.assertIn(script.name + " 检查未通过", self.tool(self.alice, "push", ok=False))
            self.write(self.alice, script, self.world_checker if script.parent == ENGINE else "pass\n")
        self.assertEqual(self.head(), tip)
        self.tool(self.alice, "push", "--dry-run")

    def test_save_during_validation(self):
        tip = self.head()
        room = ROOMS / "R01.ldtkl"
        self.write(self.alice, room, '{"floor":1}')
        self.write(self.alice, ENGINE / "validate_ldtk_godot.py",
                   self.world_checker + f"from pathlib import Path\nif __name__ == '__main__':\n"
                   f"    Path({room.as_posix()!r}).write_text('{{')\n")
        self.assertIn("检查期间文件又有改动", self.tool(self.alice, "push", ok=False))
        self.assertEqual(self.git(self.alice, "rev-parse", "HEAD"), tip)
        self.assertEqual(self.head(), tip)

    def test_sync_art(self):
        (self.alice / ENGINE / "assets").mkdir()
        (self.alice / ROOMS.parent / "assets").mkdir()
        records = [
            ("02_权威美术与音频资产/场景瓦片与视差背景包/tilesets/wall_2x2_autotile_sheet.png", "environment/tilesets/wall_2x2_autotile_sheet.png"),
            ("02_权威美术与音频资产/场景瓦片与视差背景包/props/props_sheet.png", "environment/props/props_sheet.png"),
            ("02_权威美术与音频资产/美术精灵动画帧包/hero_sheet.png", "sprites/hero_sheet.png"),
            ("02_权威美术与音频资产/音频与原声带包/sfx/swim.wav", "audio/sfx/swim.wav"),
            ("02_权威美术与音频资产/Godot4_像素着色器与氛围特效库/shaders/wave.gdshader", "shaders/wave.gdshader")]
        for source, dest in records:
            self.write(self.alice, source, dest)
        chime = "02_权威美术与音频资产/音频与原声带包/sfx/worldline_chime.mp3"
        clip = "assets/audio/sfx/worldline_chime.mp3"
        self.write(self.alice, chime, "glass")
        for mode in ("--sync", "--apply"):
            self.write(self.alice, CI / "sync_assets_to_builds.py",
                       f'import argparse\np = argparse.ArgumentParser()\np.add_argument("{mode}", action="store_true")\n'
                       f'assert p.parse_args().{mode[2:]}\n')
            self.write(self.alice, records[0][0], mode)
            self.assertIn("0 处漂移", self.tool(self.alice, "sync-art"))
            self.assertEqual((self.alice / ENGINE / clip).read_text(), "glass")
            self.assertFalse((self.alice / ROOMS.parent / clip).exists())
            for source, dest in records:
                for engine in (ENGINE, ROOMS.parent):
                    self.assertEqual((self.alice / source).read_bytes(), (self.alice / engine / "assets" / dest).read_bytes())
            for source, _ in records[:2]:
                self.assertEqual((self.alice / TILED_ROOMS.parent / "assets" / Path(source).name).read_bytes(),
                                 (self.alice / source).read_bytes())
            self.assertEqual((self.alice / ROOMS.parent / "assets/wall_2x2_autotile_sheet.png").read_text(), mode)
            self.assertIn("更新 0 份副本", self.tool(self.alice, "sync-art"))

    def test_launchers_claims_and_doctor(self):
        launchers = sorted(HERE.glob("*.command"))
        numbered = [p for p in launchers if p.name[:2].isdigit()]
        self.assertEqual([p.name[:2] for p in numbered], ["01", "02", "03", "04"])
        self.assertGreaterEqual(len(launchers), 7)
        for path in launchers:
            self.assertTrue(os.access(path, os.X_OK), path)
            self.invoke(self.base, "zsh", "-n", path)
        manifest = json.loads((HERE / "团队领地与防撞车分工表.json").read_text())
        self.assertEqual([act["act"] for act in manifest["acts"]], list(range(1, 7)))
        for act, folder in zip(manifest["acts"], ("01_第一幕_口腔", "02_第二幕_胃袋", "03_第三幕_肺腔",
                                                "04_第四幕_心脏", "05_第五幕_鲸脑", "06_第六幕_逃亡与海面")):
            room = f"A{act['act']}_99"
            self.write(self.alice, TILED_ROOMS / folder / (room + ".tmj"), "{}")
            self.assertIn(act["claim"] + "（" + act["area"] + "）：" + room, self.tool(self.alice, "status"))
        sample = TILED_ROOMS.parent / "示例/01_14房精选示范大世界/01_第一幕_口腔"
        self.write(self.bob, sample / "R01.tmj", "{}")
        self.write(self.bob, sample / "A1_99.tmj", "{}")
        report = self.tool(self.bob, "status", "--role", "designer")
        self.assertIn("关卡设计（2）", report)
        self.assertNotIn("第一幕关卡设计", report)
        self.write(self.bob, FORMAL_WORLD, "{}")
        self.assertIn("公共关卡文件有改动", self.tool(self.bob, "status"))
        report = self.tool(self.alice, "doctor")
        self.assertIn("🟢 团队远端 origin", report)
        self.assertIn("🟡 .gitattributes", report)
        self.assertIn("Tiled.app", report)
        self.write(self.alice, ".gitattributes", (HERE.parent.parent / ".gitattributes").read_text())
        report = self.tool(self.alice, "doctor")
        for label in ("房间", "图块集", "世界"):
            self.assertIn(f"🟢 Tiled {label}换行 LF", report)


if __name__ == "__main__":
    result = unittest.main(exit=False, verbosity=2).result
    if result.wasSuccessful():
        print("TEAM_SYNC_PASS")
    sys.exit(0 if result.wasSuccessful() else 1)
