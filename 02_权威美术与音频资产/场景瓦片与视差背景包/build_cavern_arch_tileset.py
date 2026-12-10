#!/usr/bin/env python3
"""生成《鲸魂曲》多材质前景与动物井式中景后壁像素图集 (320x160, 20x10 = 200 格 16x16)。

包含：
- Panel 0 (0..9, 0..4): 有机粗骨岩壁 (47-tile + 3 块无缝内岩变体，消除 16x16 麻将砖重复感)
- Panel 1 (10..19, 0..4): 古神白石遗迹切砖 (47-tile + 3 块浮雕符文内砖变体)
- Panel 2 (0..9, 5..9): 沉船朽木梁/铆钉铁框、4 款异质单向台、45° 洞角斜切块、立柱/斜撑/吊链/木桁架
- Panel 3 (10..19, 5..9): 动物井式低明度室内中景后壁 (粗岩内壁、古神残垣壁龛、镂空鲸肋窗格、沉船舱板格栅、抖动残边)
"""
import math
import shutil
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
OUT_AUTH = HERE / "tilesets/cavern_arch_midground_sheet.png"
OUT_GODOT = REPO / "01_正式开发/Godot4_LDtk实时热重载无字主工程/assets/environment/tilesets/cavern_arch_midground_sheet.png"
OUT_TILED = REPO / "01_正式开发/Tiled_鲸魂曲大世界关卡工程/assets/cavern_arch_midground_sheet.png"

OFFSETS = ((0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1))


def canonical(mask: int) -> int:
    for k in (1, 3, 5, 7):
        if not (mask & (1 << (k - 1)) and mask & (1 << ((k + 1) % 8))):
            mask &= ~(1 << k)
    return mask


def neighbors(cells, x, y) -> int:
    return canonical(sum(1 << k for k, (dx, dy) in enumerate(OFFSETS) if (x + dx, y + dy) in cells))


SQUARE = {(x, y) for x in range(3) for y in range(3)}
NINE = [neighbors(SQUARE, x, y) for y in range(3) for x in range(3)]
SHAPES = NINE + [0] + sorted(set(map(canonical, range(256))) - set(NINE) - {0})
PLACES = [(x, y) for y in range(3) for x in range(3)]
PLACES += [(x, y) for y in range(5) for x in range(10) if (x, y) not in PLACES]


def rgba(hex_code: str, a: int = 255):
    c = bytes.fromhex(hex_code.lstrip("#"))
    return (c[0], c[1], c[2], a)


def hhash(x: int, y: int, seed: int = 0) -> int:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return (n ^ (n >> 16)) & 0xFF


# 1. 有机粗骨岩色板 (深海墨青缝 -> 橄榄钙化粗骨 -> 暖象牙苔岩高光，彻底告别纯绿横排砖)
P_ORG = [
    rgba("#081114"),  # 0 极深裂隙
    rgba("#132327"),  # 1 深岩暗面
    rgba("#22393b"),  # 2 阴影岩体
    rgba("#36534f"),  # 3 主体粗骨岩
    rgba("#527366"),  # 4 钙化中亮面
    rgba("#7c9c82"),  # 5 暖青骨脊亮部
    rgba("#b6cca8"),  # 6 顶部化石高光
]

# 2. 古神白石遗迹色板 (深靛石缝 -> 冷灰蓝雕石 -> 月白珍珠石檐，与绿/木拉开强烈冷白建筑对比)
P_TEMPLE = [
    rgba("#0b121e"),  # 0 深靛灰缝
    rgba("#19263a"),  # 1 暗部雕石
    rgba("#2c415c"),  # 2 背光石面
    rgba("#466382"),  # 3 主体青白石
    rgba("#6b8ba8"),  # 4 受光石块
    rgba("#9ab8cf"),  # 5 亮部倒角
    rgba("#d5e8f2"),  # 6 月白高光檐
]

# 3. 沉船朽木与铆钉锈铁色板 (暖琥珀红木 + 冷青灰锈铁)
P_WOOD = [
    rgba("#140b08"), rgba("#291710"), rgba("#47291b"),
    rgba("#6b3f27"), rgba("#915938"), rgba("#b8794e"), rgba("#deb17e"),
]
P_IRON = [
    rgba("#0a1014"), rgba("#18242c"), rgba("#2c3e4a"),
    rgba("#465f6e"), rgba("#688696"), rgba("#96b4c2"),
]


def organic_field(var: int = 0) -> Image.Image:
    """绘制无缝环面(Torus)有机钙化粗骨岩肌理：不规则团块与斜裂隙，绝无横排砖缝！"""
    im = Image.new("RGBA", (16, 16), P_ORG[2])
    d = ImageDraw.Draw(im)
    blobs = [
        ([(1, 3), (4, 1), (8, 2), (9, 5), (6, 7), (2, 6)], 3, 4),
        ([(9, 9), (12, 7), (15, 9), (14, 13), (10, 14), (8, 12)], 3, 4),
        ([(2, 10), (5, 8), (7, 11), (6, 14), (2, 14)], 2, 3),
        ([(10, 1), (14, 0), (15, 4), (12, 6), (9, 4)], 2, 3),
    ]
    shift_x = (var * 5) % 16
    shift_y = (var * 7) % 16
    for dx in (-16, 0, 16):
        for dy in (-16, 0, 16):
            ox, oy = dx + shift_x - (16 if shift_x > 8 else 0), dy + shift_y - (16 if shift_y > 8 else 0)
            for pts, c_fill, c_hi in blobs:
                q = [(x + ox, y + oy) for x, y in pts]
                d.polygon(q, fill=P_ORG[c_fill])
                d.line([q[0], q[1], q[2]], fill=P_ORG[c_hi], width=1)
                d.line(q[3:], fill=P_ORG[1], width=1)
            # 斜向有机骨裂纹（打破一切水平/垂直网格感）
            d.line([(0 + ox, 7 + oy), (4 + ox, 8 + oy), (8 + ox, 6 + oy), (11 + ox, 8 + oy)], fill=P_ORG[0], width=1)
            d.line([(5 + ox, 15 + oy), (8 + ox, 13 + oy), (12 + ox, 15 + oy)], fill=P_ORG[0], width=1)
    px = im.load()
    for y in range(16):
        for x in range(16):
            h = hhash(x, y, 17 + var * 31)
            if h < 26:
                px[x, y] = P_ORG[1]
            elif h > 236:
                px[x, y] = P_ORG[4]
    return im


def temple_field(var: int = 0) -> Image.Image:
    """绘制古神白石遗迹巨石砌块：大小错落的不等宽石块 + 倒角高光 + 远古刻痕。"""
    im = Image.new("RGBA", (16, 16), P_TEMPLE[3])
    px = im.load()
    # 两层不等高大石块 (0..7, 8..15)，竖缝错开
    split_top = (6 + var * 3) % 12 + 2
    split_bot = (11 + var * 5) % 12 + 2
    for x in range(16):
        px[x, 7] = P_TEMPLE[0]
        px[x, 8] = P_TEMPLE[5]
        px[x, 0] = P_TEMPLE[4]
        px[x, 15] = P_TEMPLE[1]
    for y in range(0, 7):
        px[split_top, y] = P_TEMPLE[0]
        px[(split_top + 1) % 16, y] = P_TEMPLE[4]
    for y in range(8, 16):
        px[split_bot, y] = P_TEMPLE[0]
        px[(split_bot + 1) % 16, y] = P_TEMPLE[4]
    # 局部石面风化与古神符文凹刻 (var >= 1 时在石心刻入几何凹纹)
    if var == 1:
        for dx, dy in ((3, 3), (4, 3), (5, 3), (4, 2), (4, 4), (10, 11), (11, 11), (10, 12)):
            px[dx, dy] = P_TEMPLE[1]
            if dy + 1 < 15:
                px[dx, dy + 1] = P_TEMPLE[5]
    elif var == 2:
        for x in range(3, 8):
            px[x, 11] = P_TEMPLE[1]
            px[x, 12] = P_TEMPLE[5]
        px[5, 10] = P_TEMPLE[1]
    elif var == 3:
        for d in range(3):
            px[2 + d, 2 + d] = P_TEMPLE[1]
            px[12 - d, 10 + d] = P_TEMPLE[2]
    return im


def carve_47_tile(base: Image.Image, pal: list, mask: int, organic: bool) -> Image.Image:
    """按 8 邻域掩码雕刻边缘：有机粗岩带自然凹凸锯齿与苔脊，古神白石带精雕石檐线脚。"""
    im = base.copy()
    px = im.load()
    for y in range(16):
        for x in range(16):
            dists = (y, 15 - x, 15 - y, x)
            active = [(dists[s], s) for s in range(4) if not (mask & (1 << (2 * s)))]
            for s in range(4):
                t = (s + 1) % 4
                if (mask & (1 << (2 * s))) and (mask & (1 << (2 * t))) and not (mask & (1 << (2 * s + 1))):
                    active.append((dists[s] + dists[t] - 1, s))
                if not (mask & (1 << (2 * s))) and not (mask & (1 << (2 * t))):
                    cut = 2 + (1 if organic and ((x + y) & 1) else 0)
                    active.append((dists[s] + dists[t] - cut, s))
            if not active:
                continue
            depth, side = min(active)
            # 有机岩外沿只在外角与底面做 1px 自然啮合，同时保证邻接边 (2..13) 不透明无缝
            if organic and depth == 0 and side == 2 and 3 <= x <= 12 and (hhash(x, 2, mask) % 5 == 0):
                px[x, y] = (0, 0, 0, 0)
                continue
            if depth < 0:
                px[x, y] = (0, 0, 0, 0)
            elif depth == 0:
                px[x, y] = pal[1 if side in (0, 3) else 0]
            elif depth == 1:
                if side == 0:
                    px[x, y] = pal[6 if (not organic or (x + hhash(x, 0)) % 3 != 0) else 5]
                elif side == 3:
                    px[x, y] = pal[5 if not organic else 4]
                else:
                    px[x, y] = pal[1 if side == 2 else 2]
            elif depth == 2:
                if side == 0:
                    px[x, y] = pal[5 if not organic else (5 if (x % 4 < 2) else 4)]
                elif side == 2 and organic and (x % 3 == 1):
                    px[x, y] = pal[1]
    return im


def draw_wood_and_platforms(sheet: Image.Image):
    """Panel 2 (x: 0..9, y: 5..9): 沉船木铁实梁、4 款异质单向台、45° 洞角斜切块、立柱/斜撑/吊链/桁架。"""
    def put(gx: int, gy: int, tile_im: Image.Image):
        sheet.paste(tile_im, (gx * 16, gy * 16))

    # Row 5: 沉船朽木实梁 (0..2 横梁左中右, 3 铆钉方桩, 4..5 竖木柱, 6..8 古神浮雕门楣左中右, 9 锈铁锚块)
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), P_WOOD[3])
        px = im.load()
        for y in range(16):
            c = P_WOOD[0] if y in (0, 15) else (P_WOOD[5] if y in (1, 8) else (P_WOOD[1] if y in (7, 14) else P_WOOD[3 + (y % 2)]))
            for x in range(16):
                px[x, y] = c
                if y not in (0, 7, 8, 15) and hhash(x, y, sub) < 42:
                    px[x, y] = P_WOOD[2]
        if sub in (0, 2):
            bx = range(0, 4) if sub == 0 else range(12, 16)
            for y in range(1, 15):
                for x in bx:
                    px[x, y] = P_IRON[2 if x not in (1, 13) else 4]
            for ry in (3, 12):
                px[2 if sub == 0 else 13, ry] = P_IRON[5]
        put(sub, 5, im)

    # (3,5) 铆钉铁包木方桩 & (9,5) 锈铁重块
    for gx, pal_b in ((3, P_WOOD), (9, P_IRON)):
        im = Image.new("RGBA", (16, 16), pal_b[2])
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, 15, 15), outline=P_IRON[0])
        d.rectangle((1, 1, 14, 14), outline=P_IRON[4])
        d.rectangle((3, 3, 12, 12), fill=pal_b[3], outline=pal_b[1])
        for rx, ry in ((2, 2), (13, 2), (2, 13), (13, 13)):
            im.putpixel((rx, ry), P_IRON[5])
        put(gx, 5, im)

    # (4..5, 5) 沉船竖木立柱
    for sub, gy_off in ((4, 0), (5, 1)):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for y in range(16):
            for x in range(2, 14):
                c = P_WOOD[0] if x in (2, 13) else (P_WOOD[5] if x in (3, 8) else (P_WOOD[1] if x in (7, 12) else P_WOOD[3]))
                px[x, y] = c
        if gy_off == 0:
            for x in range(1, 15):
                px[x, 0] = P_IRON[0]
                px[x, 1] = P_IRON[4]
                px[x, 2] = P_IRON[2]
        put(sub, 5, im)

    # (6..8, 5) 古神浮雕白石门楣梁 (左托、雕纹中梁、右托)
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), P_TEMPLE[3])
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, 15, 15), outline=P_TEMPLE[0])
        d.line([(1, 1), (14, 1)], fill=P_TEMPLE[6])
        d.line([(1, 2), (14, 2)], fill=P_TEMPLE[5])
        d.line([(1, 13), (14, 13)], fill=P_TEMPLE[5])
        d.line([(1, 14), (14, 14)], fill=P_TEMPLE[1])
        for gx_r in range(3, 13, 4):
            d.rectangle((gx_r, 5, gx_r + 2, 10), outline=P_TEMPLE[1], fill=P_TEMPLE[2])
            im.putpixel((gx_r + 1, 7), P_TEMPLE[6])
        put(6 + sub, 5, im)

    # Row 6: 4 款异质单向台 (顶沿 y=0..6 实体像素，严格匹配 4px 单向碰撞与 7px 视觉厚感)
    # (0..2, 6) 沉船木跳板单向台
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        x0, x1 = (1 if sub == 0 else 0), (15 if sub == 2 else 16)
        for x in range(x0, x1):
            px[x, 0] = P_WOOD[0]
            px[x, 1] = P_WOOD[6] if (x % 5 != 0) else P_WOOD[5]
            px[x, 2] = P_WOOD[4]
            px[x, 3] = P_WOOD[3]
            px[x, 4] = P_WOOD[2]
            px[x, 5] = P_WOOD[0]
        # 下悬木托隼与铁箍
        for tx in ((2, 3, 12) if sub == 1 else ((1, 2, 3) if sub == 0 else (12, 13, 14))):
            for ty in range(1, 7):
                px[tx, ty] = P_IRON[4 if ty == 2 else 2]
            px[tx, 7] = P_IRON[0]
        put(sub, 6, im)

    # (3..5, 6) 弧形苍白鲸肋骨单向桥
    P_BONE = [rgba("#0c141c"), rgba("#223442"), rgba("#496675"), rgba("#82a3ad"), rgba("#bfd6d6"), rgba("#eef7f2")]
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for x in range(16):
            arch = 1 if (sub == 1 and 4 <= x <= 11) else 0
            px[x, 0] = P_BONE[0]
            px[x, 1] = P_BONE[5]
            px[x, 2] = P_BONE[4]
            px[x, 3] = P_BONE[3]
            if (x % 4 != 2) or sub != 1:
                px[x, 4 - arch] = P_BONE[2]
                px[x, 5 - arch] = P_BONE[0]
        # 骨节铆头
        if sub in (0, 2):
            jx = 2 if sub == 0 else 13
            for dy in range(1, 7):
                for dx in (-1, 0, 1):
                    px[jx + dx, dy] = P_BONE[4 if dy < 3 else 2]
            px[jx, 7] = P_BONE[0]
        put(3 + sub, 6, im)

    # (6..8, 6) 锈铁镂空栈桥单向台
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for x in range(16):
            px[x, 0] = P_IRON[0]
            px[x, 1] = P_IRON[5] if (x % 2 == 0) else P_IRON[4]
            px[x, 2] = P_IRON[3]
            # 镂空格栅孔
            if x % 3 != 1 or sub != 1 and x in (0, 1, 14, 15):
                px[x, 3] = P_IRON[2]
                px[x, 4] = P_IRON[1]
            px[x, 5] = P_IRON[0]
        for rx in (2, 13):
            px[rx, 2] = P_IRON[5]
        put(6 + sub, 6, im)

    # (9, 6) 古神浮雕白石薄台
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 15, 5), fill=P_TEMPLE[3], outline=P_TEMPLE[0])
    d.line([(1, 1), (14, 1)], fill=P_TEMPLE[6])
    d.rectangle((3, 5, 12, 7), fill=P_TEMPLE[2], outline=P_TEMPLE[0])
    put(9, 6, im)

    # Row 7: 45° 洞腔斜切倒角块 (0..3 粗骨岩四角斜切, 4..5 石拱托角, 6..7 沉船木斜撑, 8 钟乳骨刺, 9 石笋)
    for idx, (flip_x, flip_y) in enumerate(((False, False), (True, False), (False, True), (True, True))):
        base = organic_field(idx)
        out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        bpx, opx = base.load(), out.load()
        for y in range(16):
            sy = 15 - y if flip_y else y
            limit = 15 - sy + (1 if (hhash(sy, idx, 9) & 1) else 0)
            for x in range(16):
                sx = 15 - x if flip_x else x
                if sx <= limit:
                    if sx == limit:
                        opx[x, y] = P_ORG[0]
                    elif sx == limit - 1:
                        opx[x, y] = P_ORG[5 if flip_y else 2]
                    else:
                        opx[x, y] = bpx[x, y]
        put(idx, 7, out)

    # (4..5, 7) 古神白石弧形拱托角 (左/右) & (6..7, 7) 沉船木 45° 平台斜撑 (左/右)
    for idx, (pal_c, is_wood) in enumerate(((P_TEMPLE, False), (P_TEMPLE, False), (P_WOOD, True), (P_WOOD, True))):
        flip_x = (idx % 2 == 1)
        out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        opx = out.load()
        for y in range(16):
            for x in range(16):
                sx = 15 - x if flip_x else x
                if is_wood:
                    # 45° 木斜梁支柱 (宽 4px 对角支撑条 + 顶部横托)
                    diag = sx + y
                    if y <= 2 and sx <= 13:
                        opx[x, y] = pal_c[0 if y == 0 else (5 if y == 1 else 3)]
                    elif 11 <= diag <= 16:
                        opx[x, y] = pal_c[0 if diag in (11, 16) else (5 if diag == 12 else 3)]
                else:
                    # 内凹圆弧石拱角
                    r = math.hypot(15 - sx, 15 - y)
                    if r >= 13.2:
                        opx[x, y] = pal_c[0 if r < 14.3 else (5 if r < 15.4 else 3)]
        put(4 + idx, 7, out)

    # (8, 7) 洞顶双钟乳骨锥 & (9, 7) 地面钙化石笋
    for gx, top_hang in ((8, True), (9, False)):
        out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        opx = out.load()
        cones = ((4, 13), (11, 9)) if top_hang else ((5, 11), (11, 7))
        for cx, h_len in cones:
            for dy in range(h_len):
                y = dy if top_hang else (15 - dy)
                half = max(0, int((1.0 - dy / float(h_len)) * 3.2))
                for dx in range(-half, half + 1):
                    if 0 <= cx + dx < 16:
                        c = P_ORG[0] if abs(dx) == half and half > 0 else (P_ORG[5] if dx < 0 else P_ORG[2])
                        opx[cx + dx, y] = c
        put(gx, 7, out)

    # Row 8: (0..2) 沟槽神殿石柱 柱头/柱身/柱础; (3..5) 沉船木 X 型竖井桁架; (6..7) 吊链/骨链; (8..9) 铁爬梯/管箍
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        for y in range(16):
            for x in range(3, 13):
                c = P_TEMPLE[0] if x in (3, 12) else (P_TEMPLE[5] if x in (4, 7, 10) else P_TEMPLE[2])
                im.putpixel((x, y), c)
        if sub == 0:
            d.rectangle((1, 0, 14, 3), fill=P_TEMPLE[4], outline=P_TEMPLE[0])
            d.line([(2, 1), (13, 1)], fill=P_TEMPLE[6])
            d.rectangle((2, 3, 13, 5), fill=P_TEMPLE[3], outline=P_TEMPLE[0])
        elif sub == 2:
            d.rectangle((2, 10, 13, 12), fill=P_TEMPLE[3], outline=P_TEMPLE[0])
            d.rectangle((1, 12, 14, 15), fill=P_TEMPLE[4], outline=P_TEMPLE[0])
            d.line([(2, 13), (13, 13)], fill=P_TEMPLE[6])
        put(sub, 8, im)

    # (3..5, 8) 沉船木 X 桁架框 (顶梁框 / 中段 X 斜撑 / 底框)
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # 左右竖木框
        d.rectangle((0, 0, 2, 15), fill=P_WOOD[2], outline=P_WOOD[0])
        d.rectangle((13, 0, 15, 15), fill=P_WOOD[2], outline=P_WOOD[0])
        d.line([(1, 0), (1, 15)], fill=P_WOOD[4])
        d.line([(14, 0), (14, 15)], fill=P_WOOD[4])
        # 中段 X 交叉木条
        d.line([(2, 1), (13, 14)], fill=P_WOOD[1], width=2)
        d.line([(2, 0), (13, 13)], fill=P_WOOD[4], width=1)
        d.line([(13, 1), (2, 14)], fill=P_WOOD[1], width=2)
        d.line([(13, 0), (2, 13)], fill=P_WOOD[4], width=1)
        if sub == 0:
            d.rectangle((0, 0, 15, 2), fill=P_WOOD[3], outline=P_WOOD[0])
        elif sub == 2:
            d.rectangle((0, 13, 15, 15), fill=P_WOOD[3], outline=P_WOOD[0])
        im.putpixel((7, 7), P_IRON[5])
        put(3 + sub, 8, im)

    # (6, 8) 锈铁吊链, (7, 8) 鲸椎骨吊索, (8, 8) 竖井铁爬梯, (9, 8) 锈铁横撑管
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for y0 in (0, 8):
        d.rectangle((6, y0, 9, y0 + 5), outline=P_IRON[3])
        im.putpixel((6, y0 + 1), P_IRON[5])
        d.line([(7, y0 + 5), (8, y0 + 7)], fill=P_IRON[4])
    put(6, 8, im)

    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for y0 in (0, 5, 10):
        d.rectangle((6, y0, 9, y0 + 3), fill=P_BONE[3], outline=P_BONE[0])
        im.putpixel((7, y0 + 1), P_BONE[5])
        im.putpixel((7, y0 + 4), P_BONE[2])
    put(7, 8, im)

    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.line([(3, 0), (3, 15)], fill=P_IRON[3])
    d.line([(4, 0), (4, 15)], fill=P_IRON[1])
    d.line([(12, 0), (12, 15)], fill=P_IRON[3])
    d.line([(11, 0), (11, 15)], fill=P_IRON[1])
    for ry in (3, 8, 13):
        d.line([(4, ry), (11, ry)], fill=P_IRON[5])
        d.line([(4, ry + 1), (11, ry + 1)], fill=P_IRON[1])
    put(8, 8, im)

    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 5, 15, 10), fill=P_IRON[2], outline=P_IRON[0])
    d.line([(0, 6), (15, 6)], fill=P_IRON[4])
    d.rectangle((6, 4, 9, 11), fill=P_IRON[3], outline=P_IRON[0])
    put(9, 8, im)

    # Row 9: (0..3) 中景拱窗四角托肩; (4..7) 残破矮墙垛顶; (8..9) 藤壶簇与荧光苔边
    P_BG_STONE = [rgba("#050a10"), rgba("#0b131e"), rgba("#132030"), rgba("#1d2f42"), rgba("#2b4359")]
    for idx, (fx, fy) in enumerate(((False, False), (True, False), (False, True), (True, True))):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for y in range(16):
            for x in range(16):
                sx = 15 - x if fx else x
                sy = 15 - y if fy else y
                r = math.hypot(15 - sx, 15 - sy)
                if r >= 12.0:
                    px[x, y] = P_BG_STONE[0 if r < 13.1 else (4 if r < 14.2 else 2)]
        put(idx, 9, im)

    for idx in range(4):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        heights = [(6, 6, 9, 9, 5, 5, 8, 11), (9, 8, 5, 5, 6, 10, 10, 7),
                   (4, 4, 4, 8, 8, 4, 4, 4), (7, 10, 6, 6, 5, 8, 9, 6)][idx]
        for x in range(16):
            top_y = heights[x // 2]
            for y in range(top_y, 16):
                if y == top_y:
                    px[x, y] = P_BG_STONE[4]
                elif y == 11 or (x in (7, 15) and y > top_y + 1):
                    px[x, y] = P_BG_STONE[0]
                else:
                    px[x, y] = P_BG_STONE[2 if ((x + y) % 5) else 3]
        put(4 + idx, 9, im)

    # (8, 9) 钙化藤壶群 & (9, 9) 胃袋荧光苔檐
    P_MOSS = [rgba("#081812"), rgba("#133626"), rgba("#256142"), rgba("#499e68"), rgba("#8ce09b")]
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for cx, cy, r in ((4, 13, 3), (9, 14, 2), (13, 13, 3)):
        d.ellipse((cx - r, cy - r, cx + r, cy + 2), fill=P_ORG[3], outline=P_ORG[0])
        im.putpixel((cx, cy - r + 1), P_ORG[6])
    put(8, 9, im)

    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = im.load()
    for x in range(16):
        drop = 2 + (hhash(x, 3, 77) % 5)
        for y in range(drop):
            px[x, y] = P_MOSS[4 if y == 0 else (3 if y < drop - 1 else 1)]
    put(9, 9, im)


def draw_midground_panel(sheet: Image.Image):
    """Panel 3 (x: 10..19, y: 5..9): 动物井式低明度室内中景后壁 (50 格，绝不抢前景碰撞层对比度)。"""
    def put(gx: int, gy: int, tile_im: Image.Image):
        sheet.paste(tile_im, (gx * 16, gy * 16))

    # 低对比退后色板 (明度控制在 0.05..0.24，受点光照射时才泛出深邃宝石层次)
    BG_ROCK = [rgba("#050b0d"), rgba("#0b1518"), rgba("#122225"), rgba("#1b3032"), rgba("#274240")]
    BG_BRICK = [rgba("#050910"), rgba("#0b1320"), rgba("#132033"), rgba("#1d2f45"), rgba("#2b445e")]
    BG_WOOD = [rgba("#090605"), rgba("#160d09"), rgba("#261710"), rgba("#382318"), rgba("#4f3322")]
    BG_BONE = [rgba("#060b10"), rgba("#0e1821"), rgba("#192936"), rgba("#273e4d"), rgba("#3b5969")]

    # A. (10..13, 5): 4 块无缝深渊裂纹粗岩后壁; (10..13, 6): 2 块不规则岩脊顶边 + 2 块悬岩底边
    for v in range(4):
        im = Image.new("RGBA", (16, 16), BG_ROCK[1])
        d = ImageDraw.Draw(im)
        sx, sy = (v * 5) % 16, (v * 7) % 16
        for dx in (-16, 0, 16):
            for dy in (-16, 0, 16):
                ox, oy = dx + sx - 8, dy + sy - 8
                d.polygon([(1 + ox, 3 + oy), (5 + ox, 1 + oy), (9 + ox, 4 + oy), (6 + ox, 7 + oy)], fill=BG_ROCK[2])
                d.polygon([(8 + ox, 10 + oy), (13 + ox, 8 + oy), (15 + ox, 12 + oy), (10 + ox, 14 + oy)], fill=BG_ROCK[2])
                d.line([(0 + ox, 8 + oy), (5 + ox, 9 + oy), (10 + ox, 7 + oy), (15 + ox, 9 + oy)], fill=BG_ROCK[0])
                d.line([(2 + ox, 2 + oy), (6 + ox, 1 + oy)], fill=BG_ROCK[3])
        px = im.load()
        for y in range(16):
            for x in range(16):
                if hhash(x, y, 101 + v) > 242:
                    px[x, y] = BG_ROCK[4]
        put(10 + v, 5, im)

        # Row 6: v=0,1 粗岩后壁残顶; v=2,3 粗岩后壁垂底
        edge = im.copy()
        epx = edge.load()
        for x in range(16):
            cut = 3 + (hhash(x, v, 55) % 5)
            if v < 2:
                for y in range(cut):
                    epx[x, y] = (0, 0, 0, 0)
                epx[x, cut] = BG_ROCK[3]
            else:
                for y in range(16 - cut, 16):
                    epx[x, y] = (0, 0, 0, 0)
                epx[x, 15 - cut] = BG_ROCK[0]
        put(10 + v, 6, edge)

    # B. (14..17, 5): 4 块古神暗砖后壁; (14..15, 6): 壁龛拱顶与壁龛身; (16..17, 6): 竖向石壁柱与雕纹暗砖
    for v in range(4):
        im = Image.new("RGBA", (16, 16), BG_BRICK[2])
        px = im.load()
        s1, s2 = (4 + v * 3) % 13 + 1, (9 + v * 5) % 13 + 1
        for x in range(16):
            px[x, 7] = BG_BRICK[0]
            px[x, 8] = BG_BRICK[3]
            px[x, 15] = BG_BRICK[0]
            px[x, 0] = BG_BRICK[3]
        for y in range(7):
            px[s1, y] = BG_BRICK[0]
            px[(s1 + 1) % 16, y] = BG_BRICK[3]
        for y in range(8, 15):
            px[s2, y] = BG_BRICK[0]
            px[(s2 + 1) % 16, y] = BG_BRICK[3]
        if v == 3:
            for d_i in range(4, 12):
                px[d_i, 3] = BG_BRICK[1]
                px[d_i, 4] = BG_BRICK[4]
        put(14 + v, 5, im)

    for sub in range(2):
        im = Image.new("RGBA", (16, 16), BG_BRICK[2])
        d = ImageDraw.Draw(im)
        if sub == 0:
            d.pieslice((2, 3, 13, 18), 180, 360, fill=BG_BRICK[0], outline=BG_BRICK[4])
            d.line([(2, 10), (2, 15)], fill=BG_BRICK[4])
            d.line([(13, 10), (13, 15)], fill=BG_BRICK[1])
            d.rectangle((3, 10, 12, 15), fill=BG_BRICK[0])
        else:
            d.rectangle((2, 0, 13, 14), fill=BG_BRICK[0])
            d.line([(2, 0), (2, 14)], fill=BG_BRICK[3])
            d.line([(13, 0), (13, 14)], fill=BG_BRICK[1])
            d.line([(1, 14), (14, 14)], fill=BG_BRICK[4])
        put(14 + sub, 6, im)

    # (16, 6) 中景暗石壁柱 & (17, 6) 中景花格窗砖 (动物井 02_04 经典十字镂空花砖!)
    im = Image.new("RGBA", (16, 16), BG_BRICK[1])
    d = ImageDraw.Draw(im)
    d.rectangle((3, 0, 12, 15), fill=BG_BRICK[2], outline=BG_BRICK[0])
    d.line([(5, 0), (5, 15)], fill=BG_BRICK[4])
    d.line([(9, 0), (9, 15)], fill=BG_BRICK[3])
    put(16, 6, im)

    im = Image.new("RGBA", (16, 16), BG_BRICK[2])
    px = im.load()
    for oy in (0, 8):
        for ox in (0, 8):
            for dy in range(2, 6):
                for dx in range(2, 6):
                    if (dx in (3, 4)) or (dy in (3, 4)):
                        px[ox + dx, oy + dy] = (0, 0, 0, 0)
            px[ox + 3, oy + 1] = BG_BRICK[4]
            px[ox + 4, oy + 1] = BG_BRICK[4]
    put(17, 6, im)

    # C. (18..19, 5..7): 6 块镂空鲸肋骨窗格后壁 (透明空隙透出远景深海视差!)
    for gy_off in range(3):
        for gx_off in range(2):
            im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
            px = im.load()
            for y in range(16):
                shift = int(round(math.sin((y + gy_off * 5) * 0.35) * (1.8 if gx_off == 0 else -1.8)))
                for cx in (4 + shift, 12 + shift):
                    for dx in (-1, 0, 1):
                        if 0 <= cx + dx < 16:
                            px[cx + dx, y] = BG_BONE[0 if abs(dx) == 1 and dx > 0 else (4 if dx == -1 else 2)]
                if gy_off == 0 and y < 3:
                    for x in range(16):
                        px[x, y] = BG_BONE[4 if y == 2 else 1]
                elif gy_off == 2 and y > 12:
                    for x in range(16):
                        px[x, y] = BG_BONE[4 if y == 13 else 1]
            put(18 + gx_off, 5 + gy_off, im)

    # D. (10..14, 7..8): 沉船木舱板后壁、竖肋舱壁、镂空木窗格栅、铜舷窗
    for v in range(3):
        im = Image.new("RGBA", (16, 16), BG_WOOD[2])
        px = im.load()
        for y in range(16):
            c = BG_WOOD[0] if y in (0, 5, 10, 15) else (BG_WOOD[3] if y in (1, 6, 11) else BG_WOOD[2])
            for x in range(16):
                px[x, y] = c
                if hhash(x, y, 200 + v) < 30 and y not in (0, 5, 10, 15):
                    px[x, y] = BG_WOOD[1]
        if v == 2:
            for y in range(16):
                px[7, y] = BG_WOOD[0]
                px[8, y] = BG_WOOD[4]
        put(10 + v, 7, im)

    # (13, 7) 镂空木格栅窗 (透明菱格) & (14, 7) 沉船古铜圆舷窗
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = im.load()
    for y in range(16):
        for x in range(16):
            if ((x + y) % 5 in (0, 1)) or ((x - y) % 5 in (0, 1)) or x in (0, 15) or y in (0, 15):
                px[x, y] = BG_WOOD[3 if ((x + y) % 5 == 0) else 1]
    put(13, 7, im)

    im = Image.new("RGBA", (16, 16), BG_WOOD[2])
    d = ImageDraw.Draw(im)
    d.ellipse((2, 2, 13, 13), fill=(0, 0, 0, 0), outline=BG_WOOD[4])
    d.ellipse((3, 3, 12, 12), fill=(0, 0, 0, 0), outline=BG_WOOD[0])
    for rx, ry in ((7, 1), (7, 14), (1, 7), (14, 7)):
        im.putpixel((rx, ry), BG_WOOD[4])
    put(14, 7, im)

    # (10..14, 8): 沉船竖排舱木板(10,11)、破损木板顶边(12,13)、横梁隔断(14)
    for v in range(2):
        im = Image.new("RGBA", (16, 16), BG_WOOD[2])
        px = im.load()
        for x in range(16):
            c = BG_WOOD[0] if x in (0, 5, 10, 15) else (BG_WOOD[3] if x in (1, 6, 11) else BG_WOOD[2])
            for y in range(16):
                px[x, y] = c
        if v == 1:
            for x in range(16):
                px[x, 7] = BG_WOOD[0]
                px[x, 8] = BG_WOOD[4]
        put(10 + v, 8, im)

    for v in range(2):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for x in range(16):
            top = 3 + ((hhash(x // 3, v, 88)) % 6)
            for y in range(top, 16):
                px[x, y] = BG_WOOD[4 if y == top else (0 if x % 5 == 0 else 2)]
        put(12 + v, 8, im)

    im = Image.new("RGBA", (16, 16), BG_WOOD[1])
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 15, 4), fill=BG_WOOD[3], outline=BG_WOOD[0])
    d.line([(0, 1), (15, 1)], fill=BG_WOOD[4])
    d.rectangle((5, 5, 10, 15), fill=BG_WOOD[2], outline=BG_WOOD[0])
    put(14, 8, im)

    # E. (15..17, 7..8) 古神大拱框 & 软骨膜网; (18..19, 8) 幽绿生物软腔膜后壁; Row 9 (10..19, 9) 抖动过渡残边
    for idx, (gx, gy) in enumerate(((15, 7), (16, 7), (17, 7), (15, 8), (16, 8), (17, 8))):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        if idx < 3:
            # 拱门左肩 / 拱心石 / 拱门右肩
            im.paste(BG_BRICK[2], (0, 0, 16, 16))
            if idx == 0:
                d.pieslice((4, 4, 27, 27), 180, 270, fill=(0, 0, 0, 0), outline=BG_BRICK[4])
            elif idx == 1:
                d.rectangle((0, 6, 15, 15), fill=(0, 0, 0, 0))
                d.line([(0, 5), (15, 5)], fill=BG_BRICK[4])
                d.rectangle((6, 0, 9, 5), fill=BG_BRICK[3], outline=BG_BRICK[0])
            else:
                d.pieslice((-12, 4, 11, 27), 270, 360, fill=(0, 0, 0, 0), outline=BG_BRICK[4])
        else:
            # 有机胃壁褶皱网膜 (透空孔洞)
            px = im.load()
            for y in range(16):
                for x in range(16):
                    v_wave = math.sin((x + idx * 5) * 0.45) + math.cos((y + idx * 3) * 0.45)
                    if abs(v_wave) < 0.72:
                        px[x, y] = BG_ROCK[3 if abs(v_wave) < 0.25 else 1]
        put(gx, gy, im)

    for gx in (18, 19):
        im = Image.new("RGBA", (16, 16), BG_ROCK[1])
        d = ImageDraw.Draw(im)
        for cy in (3, 10):
            d.arc((-2, cy, 18, cy + 7), 0, 180, fill=BG_ROCK[3 if gx == 18 else 4])
            d.arc((-2, cy + 1, 18, cy + 8), 0, 180, fill=BG_ROCK[0])
        put(gx, 8, im)

    # Row 9 (10..19, 9): 10 块像素抖动残边 (粗岩上/下/左/右羽化边 + 暗砖上/下/左/右羽化边 + 2 块碎石散点)
    BAYER = ((0, 8, 2, 10), (12, 4, 14, 6), (3, 11, 1, 9), (15, 7, 13, 5))
    for side in range(4):
        for fam, pal_bg in ((0, BG_ROCK), (1, BG_BRICK)):
            im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
            px = im.load()
            for y in range(16):
                for x in range(16):
                    dist = (y, 15 - y, x, 15 - x)[side]
                    thresh = BAYER[y & 3][x & 3]
                    if dist + (hhash(x, y, side) % 3) > thresh:
                        px[x, y] = pal_bg[2 if ((x + y) % 3) else 1]
            put(10 + fam * 4 + side, 9, im)

    for gx, pal_bg in ((18, BG_ROCK), (19, BG_BRICK)):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        for cx, cy, w_r in ((3, 5, 2), (10, 3, 1), (7, 11, 2), (13, 12, 1)):
            d.rectangle((cx, cy, cx + w_r, cy + 1), fill=pal_bg[3])
            im.putpixel((cx, cy + 1), pal_bg[0])
        put(gx, 9, im)


def main():
    from act5_mirror_moon_tiles import draw_act5_mirror_moon_band
    sheet = Image.new("RGBA", (320, 320), (0, 0, 0, 0))
    # Panel 0 (0..9, 0..4): 有机粗骨岩 47-tile + (7..9, 4) 3 块无缝内岩变体
    for idx, mask in enumerate(SHAPES):
        gx, gy = PLACES[idx]
        base = organic_field(idx % 4)
        sheet.paste(carve_47_tile(base, P_ORG, mask, organic=True), (gx * 16, gy * 16))
    for v_idx, gx in enumerate((7, 8, 9), start=1):
        sheet.paste(organic_field(v_idx), (gx * 16, 4 * 16))

    # Panel 1 (10..19, 0..4): 古神白石遗迹砖 47-tile + (17..19, 4) 3 块浮雕符文内砖变体
    for idx, mask in enumerate(SHAPES):
        gx, gy = PLACES[idx]
        base = temple_field(0)
        sheet.paste(carve_47_tile(base, P_TEMPLE, mask, organic=False), ((10 + gx) * 16, gy * 16))
    for v_idx, gx in enumerate((17, 18, 19), start=1):
        sheet.paste(temple_field(v_idx), (gx * 16, 4 * 16))

    draw_wood_and_platforms(sheet)
    draw_midground_panel(sheet)
    draw_act5_mirror_moon_band(sheet, carve_47_tile, SHAPES, PLACES)

    # 铁律：所有 alpha==0 透明像素的 RGB 必须清零，通过 validate_tiles_pack.py hidden RGB 检查
    px = sheet.load()
    for y in range(sheet.height):
        for x in range(sheet.width):
            if px[x, y][3] == 0:
                px[x, y] = (0, 0, 0, 0)

    for dst in (OUT_AUTH, OUT_GODOT, OUT_TILED):
        dst.parent.mkdir(parents=True, exist_ok=True)
        sheet.save(dst, optimize=False, compress_level=9)
    print(f"SAVED {OUT_AUTH} -> {sheet.size}")


if __name__ == "__main__":
    main()
