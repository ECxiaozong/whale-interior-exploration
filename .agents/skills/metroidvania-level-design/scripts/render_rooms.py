#!/usr/bin/env python3
"""一键导出指定关卡房间的真实画面 PNG（优先 Godot 实机光影渲染，无引擎环境自动回退 Pillow 瓦片直渲），
并支持自动生成多房对比拼图 (contact_sheet.png) 与按 .world 坐标拼接的区域大地图 (world_map.png)。

用法示例:
  python3 .agents/skills/metroidvania-level-design/scripts/render_rooms.py A2_12 A2_14 A2_17 A2_18
  python3 .agents/skills/metroidvania-level-design/scripts/render_rooms.py 01_正式开发/.../02_第二幕_胃袋 --world-map
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from inspect_rooms import find_repo_root, props_dict, resolve_targets


def find_godot_bin(explicit: str = "") -> str:
    candidates = [explicit, os.environ.get("GODOT_BIN", "")] if (explicit or os.environ.get("GODOT_BIN")) else [
        str(Path.home() / "Applications/Godot-4.4.1.app/Contents/MacOS/Godot"),
        "/Applications/Godot-4.4.1.app/Contents/MacOS/Godot",
        str(Path.home() / "Applications/Godot.app/Contents/MacOS/Godot"),
        "/Applications/Godot.app/Contents/MacOS/Godot",
        "godot", "godot4",
    ]
    for c in candidates:
        if not c:
            continue
        p = shutil.which(os.path.expanduser(c)) or (os.path.expanduser(c) if Path(os.path.expanduser(c)).is_file() else "")
        if p:
            return str(Path(p).resolve())
    return ""


def pillow_render_tmj(tmj_path: Path, out_png: Path, scale: int = 2):
    from PIL import Image, ImageDraw, ImageColor, ImageChops
    doc = json.loads(tmj_path.read_text(encoding="utf-8"))
    w, h, tw, th = doc["width"], doc["height"], doc.get("tilewidth", 16), doc.get("tileheight", 16)
    canvas = Image.new("RGBA", (w * tw, h * th), (7, 11, 22, 255))
    sheets = []
    for ts in sorted(doc.get("tilesets", []), key=lambda x: x.get("firstgid", 1), reverse=True):
        if "source" not in ts:
            continue
        tsj = (tmj_path.parent / ts["source"]).resolve()
        if not tsj.is_file():
            continue
        tdoc = json.loads(tsj.read_text(encoding="utf-8"))
        if "image" in tdoc:
            img_p = (tsj.parent / tdoc["image"]).resolve()
            if img_p.is_file():
                sheets.append((ts["firstgid"], "grid", Image.open(img_p).convert("RGBA"), tdoc.get("columns", 1), tdoc.get("tilewidth", 16), tdoc.get("tileheight", 16)))
        elif "tiles" in tdoc:
            tmap = {}
            for t in tdoc["tiles"]:
                if "image" in t and (tsj.parent / t["image"]).is_file():
                    tmap[t["id"]] = Image.open((tsj.parent / t["image"]).resolve()).convert("RGBA")
            sheets.append((ts["firstgid"], "collection", tmap, 0, 16, 16))

    def paste_gid(raw_gid: int, px: int, py: int, bottom_align: bool = False, tint=None):
        gid = raw_gid & 0x0FFFFFFF
        if not gid:
            return
        for first, mode, src, cols, cw, ch in sheets:
            if gid >= first:
                lid = gid - first
                if mode == "grid" and cols > 0:
                    gx, gy = (lid % cols) * cw, (lid // cols) * ch
                    tile_im = src.crop((gx, gy, gx + cw, gy + ch))
                elif mode == "collection" and lid in src:
                    tile_im = src[lid]
                else:
                    return
                if tint:
                    tile_im = ImageChops.multiply(tile_im, Image.new("RGBA", tile_im.size, tint))
                ty = py - tile_im.height if bottom_align else py
                canvas.alpha_composite(tile_im, (px, max(0, ty)))
                return

    for lyr in doc.get("layers", []):
        if lyr.get("type") == "tilelayer":
            color = lyr.get("tintcolor", "")
            # Tiled 使用 #AARRGGBB，Pillow 使用 #RRGGBBAA。
            if len(color) == 9:
                color = "#" + color[3:] + color[1:3]
            tint = ImageColor.getcolor(color, "RGBA") if color else None
            for idx, rg in enumerate(lyr.get("data", [])):
                paste_gid(rg, (idx % w) * tw, (idx // w) * th, tint=tint)
        elif lyr.get("type") == "objectgroup":
            draw = ImageDraw.Draw(canvas)
            for o in lyr.get("objects", []):
                if o.get("gid"):
                    paste_gid(int(o["gid"]), int(o.get("x", 0)), int(o.get("y", 0)), True)
                elif o.get("type") in ("ExitDoor", "出口"):
                    x0, y0 = int(o["x"]), int(o["y"])
                    draw.rectangle((x0, y0, x0 + int(o["width"]) - 1, y0 + int(o["height"]) - 1), outline=(90, 220, 255, 180))
    if scale > 1:
        canvas = canvas.resize((canvas.width * scale, canvas.height * scale), Image.Resampling.NEAREST)
    out_png.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out_png)


def load_cjk_font(size: int = 14):
    from PIL import ImageFont
    for fp in (
        "/System/Library/Fonts/PingFang.ttc",
        "/System/Library/Fonts/Hiragino Sans GB.ttc",
        "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
        "C:/Windows/Fonts/msyh.ttc",
    ):
        if Path(fp).is_file():
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def build_sheets(paths: list[Path], out_dir: Path, world_path: Path, make_world_map: bool):
    from PIL import Image, ImageDraw, ImageOps
    items = []
    for p in paths:
        doc = json.loads(p.read_text(encoding="utf-8"))
        pr = props_dict(doc)
        rid = pr.get("id", p.stem)
        png = out_dir / f"{rid}.png"
        if png.is_file():
            items.append((rid, pr.get("showcase_title", rid), p, doc["width"], doc["height"], Image.open(png).convert("RGB")))
    if len(items) >= 2:
        cols = 2 if len(items) <= 4 else 3
        rows = (len(items) + cols - 1) // cols
        has_tall = any(th > 18 for *_, tw, th, _ in items)
        has_wide = any(tw > 32 for *_, tw, th, _ in items)
        cw = 768 if has_wide else 512
        ch = 576 if has_tall else 288
        pad, bar = 16, 28
        sheet = Image.new("RGB", (pad + cols * (cw + pad), pad + rows * (ch + bar + pad)), (14, 18, 28))
        dr = ImageDraw.Draw(sheet)
        font = load_cjk_font(14)
        for i, (rid, title, _, tw, th, im) in enumerate(items):
            x, y = pad + (i % cols) * (cw + pad), pad + (i // cols) * (ch + bar + pad)
            dr.rectangle((x, y, x + cw - 1, y + ch - 1), fill=(7, 10, 18), outline=(34, 46, 66))
            fitted = ImageOps.contain(im, (cw, ch), Image.Resampling.NEAREST)
            sheet.paste(fitted, (x + (cw - fitted.width) // 2, y + (ch - fitted.height) // 2))
            scr_tag = f"{max(1, tw // 32)}x{max(1, th // 18)}屏"
            dr.text((x + 6, y + ch + 5), f"{rid} ({scr_tag}) | {title}", fill=(210, 235, 255), font=font)
        cs = out_dir / "contact_sheet.png"
        sheet.save(cs)
        print(f"CONTACT_SHEET: {cs}")
    if make_world_map and world_path.is_file():
        wdoc = json.loads(world_path.read_text(encoding="utf-8"))
        coords = {(world_path.parent / m["fileName"]).resolve(): m for m in wdoc.get("maps", [])}
        placed = [(coords[p], im) for _, _, p, _, _, im in items if p in coords]
        if placed:
            min_x = min(m["x"] for m, _ in placed)
            min_y = min(m["y"] for m, _ in placed)
            max_x = max(m["x"] + m["width"] for m, _ in placed)
            max_y = max(m["y"] + m["height"] for m, _ in placed)
            wmap = Image.new("RGB", (max_x - min_x, max_y - min_y), (6, 9, 16))
            for m, im in placed:
                wmap.paste(im.resize((m["width"], m["height"]), Image.Resampling.NEAREST), (m["x"] - min_x, m["y"] - min_y))
            wp = out_dir / "world_map.png"
            wmap.save(wp)
            print(f"WORLD_MAP: {wp} ({wmap.width}x{wmap.height})")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("targets", nargs="+", help="房号(如 A2_14 A2_17)、.tmj 路径、幕目录或 .world 文件")
    ap.add_argument("--out", type=Path, default=Path("/tmp/wr_room_renders"), help="PNG 输出目录")
    ap.add_argument("--mode", choices=["auto", "godot", "tiled"], default="auto", help="godot=实机光影截图, tiled=瓦片直渲")
    ap.add_argument("--crt", choices=["0", "1"], default="1", help="Godot 截图是否开启 CRT 滤镜 (默认 1)")
    ap.add_argument("--world", type=Path, help="指定截图读取的世界文件（例如沙盒）")
    ap.add_argument("--world-map", action="store_true", help="按 .world 真实空间坐标无缝拼接区域大地图")
    ap.add_argument("--single-screen", action="store_true", help="仅截取出生点单屏（默认自动拼接 100%% 多屏全房大图）")
    ap.add_argument("--godot", default="", help="指定 Godot 4.4.1 可执行路径")
    ns = ap.parse_args()

    repo = find_repo_root()
    engine = repo / "01_正式开发/Godot4_LDtk实时热重载无字主工程"
    world = ns.world.resolve() if ns.world else repo / "01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
    paths = resolve_targets(ns.targets, repo)
    rids = [props_dict(json.loads(p.read_text(encoding="utf-8"))).get("id", p.stem) for p in paths]
    out_dir = ns.out.expanduser().resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    used_godot = False
    godot_bin = find_godot_bin(ns.godot) if ns.mode in ("auto", "godot") else ""
    if godot_bin and (engine / "scripts/capture_formal_gallery.gd").is_file() and world.is_file():
        cmd = [godot_bin, "--audio-driver", "Dummy", "--path", str(engine), "--script",
               "res://scripts/capture_formal_gallery.gd", "--", "--out", str(out_dir),
               "--world", str(world), "--rooms", ",".join(rids), "--crt", ns.crt,
               "--full-room", "0" if ns.single_screen else "1"]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
        if proc.returncode == 0 and "GALLERY_CAPTURE_PASS" in proc.stdout:
            from PIL import Image
            used_godot = True
            for rid in rids:
                png_p = out_dir / (rid + ".png")
                sz_str = ""
                if png_p.is_file():
                    with Image.open(png_p) as im_chk:
                        sz_str = f" ({im_chk.width}x{im_chk.height})"
                print(f"GODOT_PNG: {png_p}{sz_str}")
        elif ns.mode == "godot":
            sys.exit(f"Godot 截图失败:\n{proc.stdout}\n{proc.stderr}")

    if not used_godot:
        for p, rid in zip(paths, rids):
            out_png = out_dir / f"{rid}.png"
            pillow_render_tmj(p, out_png)
            print(f"TILED_PNG: {out_png}")

    build_sheets(paths, out_dir, world, ns.world_map)


if __name__ == "__main__":
    main()
