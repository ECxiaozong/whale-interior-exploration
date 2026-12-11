"""用临时房间截图和模拟子进程离线验收工程健康总检。"""
import io
import os
from contextlib import redirect_stdout
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from PIL import Image

import doctor_all as doctor


class GodotPathTests(unittest.TestCase):
    def test_colorized_engine_error_fails_even_at_exit_zero(self):
        proc = subprocess.CompletedProcess([], 0, "\x1b[1;31mERROR:\x1b[0m Missing metadata")
        with patch.object(doctor.subprocess, "run", return_value=proc), redirect_stdout(io.StringIO()):
            with self.assertRaisesRegex(ValueError, "Missing metadata"):
                doctor.run(["Godot"], engine=True)

    def test_path_priority_and_version_probe(self):
        cases = [
            ("指定路径/Godot", "环境路径/Godot", "指定路径/Godot"),
            (None, "环境路径/Godot", "环境路径/Godot"),
            (None, "", "godot4"),
        ]
        binary = str(Path("本机工具 空格/godot4").resolve())
        version = subprocess.CompletedProcess([], 0, "4.4.1.stable.official\n")
        for explicit, environment, expected in cases:
            with self.subTest(expected=expected), patch.dict(os.environ, GODOT_BIN=environment):
                def lookup(candidate):
                    return binary if candidate == expected else None

                with patch.object(doctor.shutil, "which", side_effect=lookup), \
                        patch.object(doctor.subprocess, "run", return_value=version) as probe:
                    self.assertEqual(doctor.find_godot(explicit), Path(binary))
                    self.assertEqual(probe.call_args.args[0], [binary, "--headless", "--version"])

    def test_missing_binary_explains_override(self):
        with patch.dict(os.environ, GODOT_BIN=""), patch.object(doctor.shutil, "which", return_value=None):
            with self.assertRaisesRegex(ValueError, r"Godot 4\.4\.1.*--godot.*GODOT_BIN"):
                doctor.find_godot(None)

    def test_wrong_version_reports_detected_version(self):
        version = subprocess.CompletedProcess([], 0, "4.4.10.stable\n")
        with patch.object(doctor.shutil, "which", return_value="godot"), \
                patch.object(doctor.subprocess, "run", return_value=version):
            with self.assertRaisesRegex(ValueError, r"Godot 4\.4\.1.*4\.4\.10"):
                doctor.find_godot("godot")


class SummaryTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.engine = Path(tmp.name)
        self.scripts = self.engine / "scripts"
        self.scripts.mkdir()

    def summary(self, *args, missing_godot=False, run_effect=None):
        output = io.StringIO()
        lookup_error = ValueError("未安装引擎") if missing_godot else None
        with patch.object(doctor, "ENGINE", self.engine), patch.object(sys, "argv", ["doctor_all.py", *args]), \
                patch.object(doctor, "find_godot", return_value="godot", side_effect=lookup_error), \
                patch.object(doctor, "run", side_effect=run_effect) as run, redirect_stdout(output):
            status = doctor.main()
        return status, output.getvalue().split("工程健康总检　｜　结果\n")[1], run.call_args_list

    def test_discovers_sorted_headless_scripts_and_prints_pass(self):
        for name in ("test_z.gd", "capture.gd", "test_a.gd", "test_disabled.gd.uid"):
            (self.scripts / name).touch()
        status, table, calls = self.summary()
        commands = [call.args[0] for call in calls if "--headless" in call.args[0]]
        self.assertEqual([cmd[cmd.index("--script") + 1] for cmd in commands],
                         ["res://scripts/test_a.gd", "res://scripts/test_z.gd"])
        self.assertIn("🟢 通过　无头回归 test_a.gd", table)
        self.assertIn("🟢 通过　无头回归 test_z.gd", table)
        self.assertIn("DOCTOR_ALL_PASS", table)
        self.assertEqual(status, 0)

    def test_quick_is_distinct_and_fails_on_regression(self):
        status, table, calls = self.summary("--quick", missing_godot=True)
        self.assertEqual(status, 0)
        self.assertIn("DOCTOR_QUICK_PASS", table)
        self.assertNotIn("DOCTOR_ALL_PASS", table)
        self.assertNotIn("探测 Godot", table)
        self.assertFalse(any("--headless" in call.args[0] for call in calls))

        def new_problem(cmd, **kwargs):
            if "regressions" in cmd:
                raise ValueError("新增问题")

        status, table, _ = self.summary("--quick", run_effect=new_problem)
        self.assertEqual(status, 1)
        self.assertIn("新增问题", table)
        self.assertNotIn("DOCTOR_QUICK_PASS", table)

    def test_no_scripts_fails_even_when_other_checks_pass(self):
        status, table, _ = self.summary()
        self.assertIn("🔴 失败　Godot 无头回归　未发现 scripts/test_*.gd", table)
        self.assertIn("🟢 通过　正式关卡设计体检", table)
        self.assertNotIn("DOCTOR_ALL_PASS", table)
        self.assertEqual(status, 1)

    def test_missing_godot_still_runs_static_checks(self):
        (self.scripts / "test_room.gd").touch()
        status, table, calls = self.summary(missing_godot=True)
        commands = [call.args[0] for call in calls]
        self.assertEqual(sum(doctor.TILED / "validate_room_design.py" in cmd for cmd in commands), 2)
        self.assertTrue(any("--要求可步行接缝" in cmd for cmd in commands))
        self.assertTrue(any(self.engine / "validate_ldtk_godot.py" in cmd for cmd in commands))
        self.assertIn("🔴 失败　无头回归 test_room.gd　缺少 Godot 4.4.1", table)
        self.assertIn("🟢 通过　示例 01（14房精选示范）设计体检", table)
        self.assertEqual(status, 1)

    def test_individual_failure_survives_later_success(self):
        (self.scripts / "test_room.gd").touch()

        def fail_design(command, **kwargs):
            if doctor.TILED / "validate_room_design.py" in command:
                raise ValueError("设计检查失败")

        status, table, _ = self.summary(run_effect=fail_design)
        self.assertIn("🔴 失败　正式关卡设计体检　设计检查失败", table)
        self.assertIn("🟢 通过　无头回归 test_room.gd", table)
        self.assertNotIn("DOCTOR_ALL_PASS", table)
        self.assertEqual(status, 1)


class GalleryTests(unittest.TestCase):
    def test_grid_contains_all_frames_in_room_order(self):
        colors = {"A3": "blue", "A1": "red", "A2": "green"}
        font = (doctor.TOOLS.parent.parent / "02_权威美术与音频资产" /
                "Godot4_像素着色器与氛围特效库/review/ReviewLettering.ttf")
        with TemporaryDirectory() as tmp:
            output = Path(tmp)
            for rid, color in colors.items():
                with Image.new("RGB", (1024, 576), color) as frame:
                    frame.putpixel((0, 0), (255, 255, 255))
                    frame.save(output / f"{rid}.png")
            with patch.object(doctor, "room_titles", return_value={rid: "房间" for rid in colors}), \
                    patch.object(doctor, "run", return_value="GALLERY_CAPTURE_PASS 3\n"), \
                    patch.object(doctor, "FONT", str(font)), redirect_stdout(io.StringIO()):
                doctor.create_gallery("godot", output)

            with Image.open(output / "正式关卡实机画廊总览.png") as sheet:
                self.assertEqual(sheet.format, "PNG")
                self.assertEqual(sheet.size, (2164, 1484))
                # 在每个格子的截图内部取样，同时核对换行和房间排序。
                self.assertEqual(sheet.getpixel((45, 117)), (255, 0, 0))
                self.assertEqual(sheet.getpixel((1097, 117)), (0, 128, 0))
                self.assertEqual(sheet.getpixel((45, 793)), (0, 0, 255))
                self.assertEqual(sheet.getpixel((1097, 793)), sheet.getpixel((0, 0)))


if __name__ == "__main__":
    unittest.main()
