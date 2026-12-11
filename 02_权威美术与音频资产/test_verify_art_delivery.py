#!/usr/bin/env python3
"""使用临时 PNG 从命令行验收首期交图规则。"""
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

from PIL import Image, ImageDraw


TOOL = Path(__file__).with_name("verify_art_delivery.py")


class DeliveryTest(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name) / "bg_workspace" / "交付"
        self.root.mkdir(parents=True)

    def png(self, name, size, mode="RGBA", fill=None):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        image = Image.new(mode, size, fill)
        ImageDraw.Draw(image).rectangle((2, 2, 6, 7), fill="orange")
        image.save(path, format="PNG")
        return path

    def inspect(self, path, code=0, kind="auto"):
        result = subprocess.run([sys.executable, "-B", str(TOOL), str(path), "--kind", kind],
                                capture_output=True, text=True, timeout=15)
        self.assertEqual(result.returncode, code, result.stdout + result.stderr)
        self.assertFalse(result.stderr, result.stderr)
        return result.stdout

    def test_delivery_tree_and_auto_kinds(self):
        for name, grid in (("瓦片/硬骨.PNG", 16), ("orange.png", 16), ("hero_idle.png", 32),
                           ("puffer_spirit_idle.png", 32), ("主角河豚膨胀.png", 48)):
            self.png(name, (grid, grid))
        self.png("背景/口腔.png", (320, 180), "RGB")
        (self.root / "说明.md").write_text("交图说明", encoding="utf-8")
        output = self.inspect(self.root)
        for kind in ("tile", "prop", "hero", "puffer", "bg"):
            self.assertIn(f"[{kind}]", output)
        self.assertIn("通过 6 张", output)

    def test_opaque_rgb_fake_rgba_and_empty(self):
        for mode, color in (("RGB", "white"), ("RGBA", "white"), ("RGBA", "black")):
            with self.subTest(mode=mode, color=color):
                path = self.png("hero.png", (32, 32), mode, color)
                self.assertIn("透明", self.inspect(path, 1))
        Image.new("RGBA", (32, 32)).save(path)
        self.assertIn("全透明", self.inspect(path, 1))

    def test_wrong_grid(self):
        for kind, step in (("tile", 16), ("prop", 16), ("hero", 32), ("puffer", 48)):
            for size in ((step + 1, step), (step, step + 1)):
                with self.subTest(kind=kind, size=size):
                    output = self.inspect(self.png("交图.png", size), 1, kind)
                    self.assertIn(f"{step}×{step} 网格", output)

    def test_background_uniform_scale(self):
        path = self.png("bg.png", (640, 360), "RGB")
        self.assertIn("2 倍", self.inspect(path))
        for size in ((640, 180), (320, 179)):
            self.assertIn("等比例整数倍", self.inspect(self.png("bg.png", size), 1))

    def test_native_png_and_batch_exit(self):
        bad = self.root / "hero.png"
        Image.new("RGB", (32, 32)).save(bad, format="JPEG")
        self.assertIn("真实 PNG", self.inspect(bad, 1))
        bad.rename(self.root / "hero.jpg")
        self.png("hero_ok.png", (32, 32))
        self.assertIn("通过 1 张，失败 1 张", self.inspect(self.root, 1))
        bad.write_bytes(b"not an image")
        self.assertIn("读取图片", self.inspect(bad, 1))

    def test_blur_warning_threshold(self):
        path = self.root / "hero.png"
        for count in (184, 185):  # 32×32 的 18% 为 184.32 像素
            image = Image.new("RGBA", (32, 32))
            image.putdata([(80, 70, 60, 128)] * count + [(0, 0, 0, 0)] * (1023 - count)
                          + [(80, 70, 60, 255)])
            image.save(path)
            output = self.inspect(path)
            self.assertEqual("疑似双线性缩放模糊或未关闭抗锯齿" in output, count == 185)

    def test_horizontal_sheet_skips_empty_frames(self):
        path = self.root / "hero_walk.png"
        for y, code in ((31, 0), (30, 1)):
            image = Image.new("RGBA", (96, 32))
            draw = ImageDraw.Draw(image)
            draw.rectangle((8, 4, 20, 31), fill="orange")
            draw.rectangle((72, 4, 84, y), fill="orange")
            image.save(path)
            output = self.inspect(path, code)
            self.assertIn("2 个非空帧底线" if code == 0 else "第3帧 y=30", output)

    def test_multirow_hero_compares_within_each_action(self):
        path = self.root / "hero_actions.png"
        image = Image.new("RGBA", (64, 64))
        for x in (8, 40):
            image.putpixel((x, 30), (255, 255, 255, 255))
            image.putpixel((x, 52), (255, 255, 255, 255))
        image.save(path)
        self.assertIn("第2行 2 个非空帧底线均为 y=20", self.inspect(path))
        image.putpixel((40, 53), (255, 255, 255, 255))
        image.save(path)
        self.assertIn("第2行横向精灵表底线错位", self.inspect(path, 1))

    def test_local_reference_exact_canvas_and_scope(self):
        self.png("参考图/口腔/hero.png", (64, 32))
        self.png("参考图/胃袋/hero.png", (96, 32))
        self.png("口腔/hero.png", (32, 32))
        output = self.inspect(self.root, 1)
        self.assertIn("要求 64×32", output)
        self.assertIn("合计 1 张", output)
        self.png("口腔/hero.png", (64, 32))
        self.assertIn("通过 1 张", self.inspect(self.root))

    def test_authoritative_pack_reference(self):
        path = self.png("hippo_base_sheet.png", (32, 32))
        self.assertIn("要求 192×192", self.inspect(path, 1))
        self.png(path.name, (192, 192))
        self.assertIn("同名参考图", self.inspect(path))

    def test_empty_input_unknown_kind_and_override(self):
        self.assertIn("未找到", self.inspect(self.root, 1))
        path = self.png("未分类.png", (16, 16))
        self.assertIn("--kind", self.inspect(path, 1))
        self.assertIn("通过 1 张", self.inspect(path, kind="tile"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
