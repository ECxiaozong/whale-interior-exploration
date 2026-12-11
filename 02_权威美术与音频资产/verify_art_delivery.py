#!/usr/bin/env python3
"""只读检图。退出码 0 表示通过（可含黄色提醒），1 表示交付不合格。"""
import argparse
from collections import defaultdict
from pathlib import Path
import sys

from PIL import Image

ASSETS = Path(__file__).resolve().parent
PACKS = ("美术精灵动画帧包", "NPC与Boss精灵动画帧包", "场景瓦片与视差背景包", "特效粒子与UI像素资产包")
LOCAL_REFS = ("参考图", "参考", "reference")
GRID = {"tile": 16, "prop": 16, "hero": 32, "puffer": 48}
KEYWORDS = {
    "bg": ("bg", "background", "parallax", "视差", "背景"),
    "hero": ("spirit", "灵体", "三灵", "虾灵", "章鱼灵", "河豚灵"),
    "puffer": ("puffer", "inflate", "河豚", "膨胀"),
    "tile": ("tile", "wall", "fluid", "瓦片", "砖块", "地砖", "墙面", "流体"),
    "prop": ("prop", "orange", "altar", "crate", "candle", "fishbone", "salt", "platform",
             "teeth_gate", "plug", "icon", "道具", "橘子", "祭坛", "骨箱", "机关"),
}


def guess_kind(path):
    # 文件名优先，其次从最近的目录向外找；河豚灵体与膨胀形态使用不同网格。
    for part in (path.stem, *(p.name for p in path.parents)):
        name = part.casefold()
        for kind, words in KEYWORDS.items():
            if any(word in name for word in words):
                return kind
        if any(word in name for word in ("hero", "player", "hippo", "shrimp", "octopus", "主角", "河马", "角色", "章鱼", "手枪虾")):
            return "hero"
    return None


def reference_index():
    result = defaultdict(list)
    for pack in PACKS:
        for file in (ASSETS / pack).rglob("*.png"):
            result[file.name.casefold()].append(file)
    return result


def references(path, base, index):
    # 交付目录可带“参考图/相同相对路径”，也可与参考图目录并列。
    for parent in dict.fromkeys((path.parent, base, base.parent)):
        for name in LOCAL_REFS:
            for suffix in (path.relative_to(base), Path(path.name)):
                ref = parent / name / suffix
                if ref.is_file() and not ref.samefile(path):
                    return [ref]

    matches = []
    for ref in index.get(path.name.casefold(), []):
        if ref.samefile(path):
            continue
        score = 0
        for a, b in zip(reversed(path.parts), reversed(ref.parts)):
            if a.casefold() != b.casefold():
                break
            score += 1
        matches.append((score, ref))
    best = max((score for score, _ in matches), default=0)
    return [ref for score, ref in matches if score == best]


def check_reference(path, base, index, size, report):
    refs = references(path, base, index)
    if not refs:
        report("说明", "无同名参考图，仅按规格检查")
        return
    sizes = set()
    for ref in refs:
        with Image.open(ref) as original:
            sizes.add(original.size)
    if len(sizes) > 1:
        report("失败", "同名底稿尺寸有歧义，请将对应底稿放入交付目录的参考图/ 下")
    else:
        w, h = sizes.pop()
        report("通过" if size == (w, h) else "失败", f"同名参考图 {refs[0]} 要求 {w}×{h}")


def check_alpha(image, alpha, hist, report):
    if image.mode != "RGBA":
        report("失败", f"需要 RGBA 透明通道，当前为 {image.mode}")
        return
    w, h = image.size
    edges = ((0, 0, w, 1), (0, h - 1, w, h), (0, 0, 1, h), (w - 1, 0, w, h))
    if hist[0] == w * h:
        report("失败", "整张图全透明，缺少可见像素")
    elif not any(alpha.crop(edge).getextrema()[0] == 0 for edge in edges):
        report("失败", "四边和四角均无完全透明的背景像素")
    else:
        report("通过", "RGBA，边缘有真实透明背景")


def check_baseline(alpha, kind, report):
    frame = GRID[kind]
    width, height = alpha.size
    if width <= frame or width % frame or height % frame:
        return
    # 角色多行表每行是一组横向动作；多行地形、道具图集可能混排不同物体。
    if height != frame and kind not in ("hero", "puffer"):
        return
    for top in range(0, height, frame):
        bottoms = {}
        for x in range(0, width, frame):
            bounds = alpha.crop((x, top, x + frame, top + frame)).getbbox()
            if bounds:
                bottoms[x // frame + 1] = bounds[3] - 1
        if len(bottoms) < 2:
            continue
        row = top // frame + 1
        if len(set(bottoms.values())) > 1:
            detail = "、".join(f"第{i}帧 y={y}" for i, y in bottoms.items())
            report("失败", f"第{row}行横向精灵表底线错位（{detail}）")
        else:
            report("通过", f"第{row}行 {len(bottoms)} 个非空帧底线均为 y={next(iter(bottoms.values()))}")


def inspect_file(path, selected, base, index):
    errors = 0

    def report(level, message):
        nonlocal errors
        errors += level == "失败"
        icon = {"通过": "🟢", "失败": "🔴", "警告": "🟡", "说明": "·"}[level]
        print(f"  {icon} {level}  {message}")

    # 只用交付目录本身及其内部名称，避免用户名、临时目录等误触发 bg 等关键词。
    kind = guess_kind(path.relative_to(base.parent)) if selected == "auto" else selected
    print(f"{path}  [{kind or '类型未知'}]")
    try:
        with Image.open(path) as image:
            if image.format != "PNG" or path.suffix.casefold() != ".png":
                report("失败", "需要 .png 后缀和真实 PNG 格式")
                return False
            image.load()
            w, h = image.size
            report("通过", f"PNG，画布 {w}×{h}")
            if selected == "auto":
                check_reference(path, base, index, image.size, report)
            if kind is None:
                report("失败", "无法从名称识别类型，请用 --kind 指定")
                return False
            alpha = image.getchannel("A") if "A" in image.getbands() else None
            if alpha is None and "transparency" in image.info:
                alpha = image.convert("RGBA").getchannel("A")
            hist = alpha.histogram() if alpha is not None else []
            if kind == "bg":
                if w % 320 or h % 180 or w // 320 != h // 180:
                    report("失败", "背景必须为 320×180 或等比例整数倍")
                else:
                    report("通过", f"视差背景为 320×180 的 {w // 320} 倍")
            else:
                frame = GRID[kind]
                aligned = w % frame == 0 and h % frame == 0
                report("通过" if aligned else "失败", f"宽高均须按 {frame}×{frame} 网格整除")
                check_alpha(image, alpha, hist, report)
                if image.mode == "RGBA" and aligned:
                    check_baseline(alpha, kind, report)
            # 同样统计带透明层的视差背景。RGB 背景的过渡 alpha 比例为零。
            fraction = sum(hist[1:255]) / (w * h)
            detail = f"半透明过渡像素占全图 {fraction:.1%}"
            if fraction > 0.18:
                report("警告", detail + "，疑似双线性缩放模糊或未关闭抗锯齿")
            else:
                report("通过", detail)
    except (OSError, ValueError, Image.DecompressionBombError) as exc:
        report("失败", f"读取图片或底稿失败：{exc}")
    return errors == 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, epilog="同名底稿可放在交付目录的参考图/ 下，并保留子目录结构。")
    parser.add_argument("path", type=Path, help="PNG 文件或交付目录")
    parser.add_argument("--kind", choices=(*GRID, "bg", "auto"), default="auto")
    args = parser.parse_args(argv)
    path = args.path.expanduser().resolve()
    base = path if path.is_dir() else path.parent
    if path.is_dir():
        formats = Image.registered_extensions()
        files = sorted(p for p in base.rglob("*") if p.is_file() and p.suffix.casefold() in formats
                       and not any(part.casefold() in LOCAL_REFS for part in p.relative_to(base).parts[:-1]))
    else:
        files = [path] if path.is_file() else []
    if not files:
        print(f"🔴 失败  未找到待检图片：{path}")
        return 1
    index = reference_index() if args.kind == "auto" else {}
    passed = sum(inspect_file(file, args.kind, base, index) for file in files)
    print(f"合计 {len(files)} 张，通过 {passed} 张，失败 {len(files) - passed} 张")
    return int(passed != len(files))


if __name__ == "__main__":
    sys.exit(main())
