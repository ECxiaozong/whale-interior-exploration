#!/usr/bin/env python3
"""在独立的临时工程中，通过命令行验收入库与回滚。"""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

sys.dont_write_bytecode = True
from PIL import Image

ART = Path(__file__).resolve().parent
REPO = ART.parent
GODOT = Path("01_正式开发/Godot4_LDtk实时热重载无字主工程")
TILED = Path("01_正式开发/Tiled_鲸魂曲大世界关卡工程")
SYNC = Path("01_正式开发/团队多人协作工具箱/team_sync.py")
PROTOTYPE = Path("99_历史归档与废弃原型/Godot4_鲸魂曲原型工程")
ENV = Path("场景瓦片与视差背景包")
NAME = "extra_props_decor_sheet.png"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def snapshot(root):
    """列出所有文件和目录，亦检测同内容重写、意外备份或缓存目录。"""
    return {p.relative_to(root): (p.stat().st_mtime_ns, digest(p.read_bytes()) if p.is_file() else None)
            for p in root.rglob("*")}


class ArtImportTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.temp = Path(temp.name).resolve()
        self.repo = self.temp / "工程副本"
        self.art = self.repo / ART.name
        self.game = self.repo / GODOT
        self.tool = self.art / "import_art_asset.py"
        self.catalogue = self.game / "assets/source_sha256.json"
        self.history = self.art / "_历史替换备份"
        self.delivery = self.temp / "交付"
        self.delivery.mkdir()
        for path in (Path(ART.name) / self.tool.name, Path(ART.name) / "verify_art_delivery.py",
                     GODOT / "validate_ldtk_godot.py", SYNC):
            self.copy(path)
        self.master = self.copy(Path(ART.name) / ENV / "props" / NAME)
        self.mirror = self.copy(GODOT / "assets/environment/props" / NAME)
        self.copy(GODOT / "assets/source_sha256.json")
        self.tiled = self.repo / TILED / "assets" / NAME
        self.tiled.parent.mkdir(parents=True)
        # 镜像可以带有历史漂移，必须逐份备份才能精确还原。
        self.png(self.tiled, color="red")
        self.new = self.png(self.delivery / NAME)

    def copy(self, relative):
        dest = self.repo / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(REPO / relative, dest)
        return dest

    def png(self, path, size=(160, 96), mode="RGBA", background=None, color="orange"):
        path.parent.mkdir(parents=True, exist_ok=True)
        img = Image.new(mode, size, background)
        img.putpixel((2, 2), Image.new(mode, (1, 1), color).getpixel((0, 0)))
        img.save(path, format="PNG")
        return path

    def cli(self, *args, code=0):
        # 不传 -B，覆盖普通用户直接执行 --dry-run 时的字节码缓存行为。
        env = os.environ.copy()
        env.pop("PYTHONDONTWRITEBYTECODE", None)
        result = subprocess.run([sys.executable, self.tool, *args], cwd=self.temp,
                                text=True, capture_output=True, timeout=30, env=env)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, code, output)
        self.assertNotIn("Traceback", output)
        return output

    def complete_assets(self):
        # 保留完整镜像和历史原型，并按真实目录提供全部已发布 PNG 的权威源。
        for relative in (GODOT / "assets", PROTOTYPE / "assets", PROTOTYPE / "scripts/addon", Path(ART.name) / ENV,
                         Path(ART.name) / "Godot4_像素着色器与氛围特效库/shaders"):
            shutil.copytree(REPO / relative, self.repo / relative, dirs_exist_ok=True)
        for pack in ("美术精灵动画帧包", "NPC与Boss精灵动画帧包", "特效粒子与UI像素资产包"):
            for path in (ART / pack).rglob("*.png"):
                self.copy(path.relative_to(REPO))
        self.copy(Path("99_历史归档与废弃原型/技术验证_Godot与数值标定/physics_calibrated.json"))

    def static_check(self, error=None):
        result = subprocess.run([sys.executable, "-B", "-c",
                                 "import validate_ldtk_godot as v; v.check_assets()"],
                                cwd=self.game, capture_output=True, text=True, timeout=30)
        if error is None:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("Assets verified", result.stdout)
        else:
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(error, result.stderr)

    def rejection(self, *args):
        before = snapshot(self.temp)
        message = self.cli(*args, code=1)
        self.assertEqual(snapshot(self.temp), before)
        return message

    def test_real_assets_import_static_validation_and_exact_rollback(self):
        self.complete_assets()
        self.check_round_trip(self.new, self.master, self.mirror, self.tiled)

    def test_hippo_replacement_with_frozen_prototype(self):
        self.complete_assets()
        name = "hippo_base_sheet.png"
        master = self.art / "美术精灵动画帧包" / name
        mirror = self.game / "assets/sprites" / name
        tiled = self.copy(TILED / "assets" / name)
        frozen = self.repo / PROTOTYPE / mirror.relative_to(self.game)
        original = frozen.read_bytes()
        with Image.open(master) as source:
            sheet = Image.new("RGBA", source.size)
        for y in range(0, sheet.height, 32):
            for x in range(0, sheet.width, 32):
                sheet.paste((255, 128, 64, 255), (x + 8, y + 12, x + 24, y + 30))
        delivery = self.delivery / name
        sheet.save(delivery)
        self.assertNotEqual(delivery.read_bytes(), original)
        self.check_round_trip(delivery, master, mirror, tiled)
        self.assertEqual(frozen.read_bytes(), original)

    def check_round_trip(self, delivery, master, mirror, tiled):
        self.static_check()
        paths = (master, mirror, tiled, self.catalogue)
        original = {p: p.read_bytes() for p in paths}
        data = delivery.read_bytes()
        self.assertNotEqual(data, original[master])
        self.assertIn("静态资产校验通过", self.cli(delivery))
        for path in paths[:3]:
            self.assertEqual(path.read_bytes(), data)
        expected = json.loads(original[self.catalogue])
        expected[mirror.relative_to(self.game).as_posix()] = digest(data)
        self.assertEqual(json.loads(self.catalogue.read_bytes()), expected)
        self.static_check()

        folder, = self.history.iterdir()
        self.assertRegex(folder.name, r"^\d{8}_\d{6}$")
        entries = json.loads((folder / "manifest.json").read_bytes())["files"]
        self.assertEqual({e["path"] for e in entries}, {p.relative_to(self.repo).as_posix() for p in paths})
        for entry in entries:
            path = self.repo / entry["path"]
            self.assertEqual((folder / "files" / entry["path"]).read_bytes(), original[path])
            self.assertEqual(entry["old_sha256"], digest(original[path]))
            self.assertEqual(entry["new_sha256"], digest(path.read_bytes()))

        self.cli("--rollback", folder)
        self.cli("--rollback", folder)  # 可重试
        for path in paths:
            self.assertEqual(path.read_bytes(), original[path])
        self.static_check()

    def test_dry_run_has_no_filesystem_changes(self):
        before = snapshot(self.temp)
        output = self.cli(self.new, "--dry-run", "--backup-dir", self.temp / "异地备份")
        self.assertEqual(snapshot(self.temp), before)
        for path in (self.master, self.mirror, self.tiled, self.catalogue):
            self.assertIn(str(path.relative_to(self.repo)), output)

    def test_batch_reports_all_bad_files_before_backup(self):
        for mode in ("RGB", "RGBA"):
            with self.subTest(mode=mode):
                self.png(self.delivery / "白底" / NAME, mode=mode, background="white")
                self.png(self.delivery / "错尺寸" / NAME, size=(32, 32))
                output = self.rejection(self.delivery)
                self.assertIn("返修清单", output)
                self.assertIn("透明", output)
                self.assertIn("160×96", output)

    def test_bad_grid_blur_and_fake_png(self):
        self.png(self.new, size=(159, 96))
        self.assertIn("网格", self.rejection(self.new))
        self.png(self.new, background=(255, 240, 200, 128))
        with Image.open(self.new) as img:
            img.putpixel((0, 0), (0, 0, 0, 0))
            img.save(self.new)
        self.assertIn("模糊", self.rejection(self.new))
        Image.new("RGB", (160, 96)).save(self.new, format="JPEG")
        self.assertIn("真实 PNG", self.rejection(self.new))

    def test_baseline(self):
        name = "hero_walk.png"
        for folder in (self.art / "美术精灵动画帧包", self.game / "assets/sprites", self.delivery):
            path = self.png(folder / name, size=(64, 32))
        with Image.open(path) as image:
            image.putpixel((34, 17), (255, 255, 0, 255))
            image.save(path)
        self.assertIn("底线错位", self.rejection(path))

    def test_unknown_name_and_missing_mirror(self):
        unknown = self.png(self.delivery / "unknown.png")
        self.png(self.tiled.parent / unknown.name)
        self.assertIn("找不到同名权威素材", self.rejection(unknown))
        self.mirror.unlink()
        self.assertIn("Godot 同名镜像", self.rejection(self.new))

    def test_duplicate_or_ambiguous_targets(self):
        self.png(self.delivery / "副本" / NAME)
        self.assertIn("重复交付", self.rejection(self.delivery))
        other = self.art / ENV / "其他幕" / NAME
        self.png(other)
        self.assertIn("歧义", self.rejection(self.new))
        self.tiled.unlink()  # 扁平镜像自身也无法区分两个同名底稿。
        named = self.png(self.delivery / "props" / NAME)
        output = self.cli(named, "--dry-run")
        self.assertIn(str(self.master.relative_to(self.repo)), output)
        self.assertNotIn(str(other.relative_to(self.repo)), output)

    def test_static_png_requires_authoritative_source_mirror_and_hash(self):
        self.complete_assets()
        key = "assets/sprites/hippo_base_sheet.png"
        master = self.art / "美术精灵动画帧包/hippo_base_sheet.png"
        mirror = self.game / key
        master.unlink()
        self.static_check("missing or linked PNG source")
        master.symlink_to(mirror)
        self.static_check("missing or linked PNG source")
        master.unlink()
        replacement = self.png(master, size=(192, 192)).read_bytes()
        self.static_check("authoritative copy differs")
        mirror.write_bytes(replacement)
        self.static_check("damaged asset")
        hashes = json.loads(self.catalogue.read_bytes())
        hashes[key] = digest(replacement)
        self.catalogue.write_text(json.dumps(hashes))
        self.static_check()
        del hashes[key]
        self.catalogue.write_text(json.dumps(hashes))
        self.static_check("untracked art")

    def test_static_check_failure_restores_every_written_file(self):
        # 小副本故意缺少完整 WAV 等静态依赖，写后真校验失败。
        paths = (self.master, self.mirror, self.tiled, self.catalogue)
        old = [p.read_bytes() for p in paths]
        self.cli(self.new, code=1)
        self.assertEqual([p.read_bytes() for p in paths], old)
        self.assertEqual(len(list(self.history.glob("*/manifest.json"))), 1)

    def test_rollback_preflights_all_entries_and_protects_later_edits(self):
        self.complete_assets()
        parent = self.temp / "自选备份"
        self.cli(self.new, "--backup-dir", parent)
        folder, = parent.iterdir()
        saved = folder / "files" / self.catalogue.relative_to(self.repo)
        valid = saved.read_bytes()
        saved.write_bytes(b"damaged")
        self.assertIn("备份内容损坏", self.rejection("--rollback", folder))
        saved.write_bytes(valid)
        self.png(self.tiled, color="green")
        self.assertIn("后续修改", self.rejection("--rollback", folder))
        manifest = folder / "manifest.json"
        obj = json.loads(manifest.read_bytes())
        obj["files"][0]["path"] = "../outside.png"
        manifest.write_text(json.dumps(obj))
        self.assertIn("越界", self.rejection("--rollback", folder))


if __name__ == "__main__":
    unittest.main(verbosity=2)
