#!/usr/bin/env python3
"""第五幕·鲸脑「镜花水月」专属建筑与中景像素图集层 (rows 10..19, tileid 200..399)：
将原胃袋的粗骨岩/沉船朽木彻底升华为：墨玉星砂冥岩 × 水月青白玉砖 × 朱砂暗漆古亭梁 × 满月圆洞窗与冰裂花格屏风。
槽位与 rows 0..9 严格 +10 行一一对应，零物理碰撞改动即可一键切换全幕气质。
"""
import math
from PIL import Image, ImageDraw


def rgba(hex_code: str, a: int = 255):
    c = bytes.fromhex(hex_code.lstrip("#"))
    return (c[0], c[1], c[2], a)


def hhash(x: int, y: int, seed: int = 0) -> int:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return (n ^ (n >> 16)) & 0xFF


# 1. 墨玉星砂冥岩 (深邃夜靛玄武层岩 + 冷月星霜微光，沉静留白、极具呼吸感)
P_OBSIDIAN = [
    rgba("#070817"), rgba("#10142e"), rgba("#1b2247"),
    rgba("#2b3668"), rgba("#465696"), rgba("#7990cf"), rgba("#c8dcff"),
]
# 2. 水月青白玉阶砖 (东方冷月青玉石砌 + 弦月/回纹暗刻)
P_JADE = [
    rgba("#091022"), rgba("#152340"), rgba("#253b63"),
    rgba("#3c5b8a"), rgba("#6388b8"), rgba("#9cc2e8"), rgba("#e3f4ff"),
]
# 3. 朱砂暗漆古亭木梁 & 鎏金乳钉 (与彼岸花绯红呼应，彻底取代海盗沉船烂木头)
P_LACQUER = [
    rgba("#14060c"), rgba("#2b0c18"), rgba("#4a1527"),
    rgba("#732139"), rgba("#a1334e"), rgba("#cf536c"), rgba("#f2cf88"),
]
# 4. 寒渊冰晶色板 (透光单向冰桥与冰棱)
P_ICE = [
    rgba("#0a162b"), rgba("#193054"), rgba("#31588a"),
    rgba("#598ec2"), rgba("#94ccf2"), rgba("#e3f8ff"),
]


def obsidian_field(var: int = 0) -> Image.Image:
    """绘制无缝墨玉星砂玄武岩：舒展静谧的横向流云石脉 + 零星寒星砂点，告别胃袋碎裂麻点。"""
    im = Image.new("RGBA", (16, 16), P_OBSIDIAN[2])
    px = im.load()
    sy = (var * 5) % 16
    for y in range(16):
        wy = (y + sy) % 16
        wave = math.sin((y + var * 3) * 0.42) * 1.8
        for x in range(16):
            v = math.sin((x + var * 5) * 0.39 + wave)
            if wy in (5, 13) and (x + var * 3) % 7 != 0:
                px[x, y] = P_OBSIDIAN[1]
            elif wy in (6, 14) and (x + var * 3) % 7 != 0:
                px[x, y] = P_OBSIDIAN[3]
            elif v > 0.52:
                px[x, y] = P_OBSIDIAN[3]
            elif v < -0.58:
                px[x, y] = P_OBSIDIAN[1]
            h = hhash(x, y, 401 + var * 29)
            if h == 254:
                px[x, y] = P_OBSIDIAN[6]  # 寒星砂微光
            elif var == 3 and h == 253:
                px[x, y] = rgba("#eb6b84")  # 零星飘落彼岸/樱红微尘
    return im


def jade_field(var: int = 0) -> Image.Image:
    """绘制水月青白玉精切长砖：修长雅致的东方台基砌法 + 回纹/弦月阴刻。"""
    im = Image.new("RGBA", (16, 16), P_JADE[3])
    px = im.load()
    s_top = (7 + var * 4) % 12 + 2
    s_bot = (3 + var * 5) % 12 + 2
    for x in range(16):
        px[x, 7] = P_JADE[0]
        px[x, 8] = P_JADE[5]
        px[x, 0] = P_JADE[4]
        px[x, 15] = P_JADE[1]
    for y in range(0, 7):
        px[s_top, y] = P_JADE[0]
        px[(s_top + 1) % 16, y] = P_JADE[4]
    for y in range(8, 16):
        px[s_bot, y] = P_JADE[0]
        px[(s_bot + 1) % 16, y] = P_JADE[4]
    if var == 1:
        # 弦月暗刻
        for dx, dy in ((4, 2), (3, 3), (3, 4), (4, 5), (11, 10), (12, 11), (11, 12)):
            px[dx, dy] = P_JADE[1]
            px[(dx + 1) % 16, dy] = P_JADE[5]
    elif var == 2:
        # 东方回纹几何细刻
        for x in range(3, 8):
            px[x, 2] = P_JADE[1]
            px[x, 5] = P_JADE[5]
        px[3, 3] = P_JADE[1]
        px[7, 4] = P_JADE[5]
    elif var == 3:
        for dx, dy in ((5, 3), (6, 3), (9, 11), (10, 11)):
            px[dx, dy] = P_JADE[6]
    return im


def draw_act5_beams_and_trim(sheet: Image.Image, row_base: int = 10):
    def put(gx: int, gy: int, tile_im: Image.Image):
        sheet.paste(tile_im, (gx * 16, (row_base + gy) * 16))

    # Row 5 (+10=15): 朱砂暗漆古亭横竖梁 & 鎏金包角 (0..5, 9) + 水月白玉飞檐门楣 (6..8)
    for gx in (0, 1, 2, 3, 9):
        im = Image.new("RGBA", (16, 16), P_LACQUER[2])
        px = im.load()
        for y in range(16):
            c = P_LACQUER[0] if y in (0, 15) else (P_LACQUER[4] if y in (1, 8) else (P_LACQUER[1] if y in (7, 14) else P_LACQUER[2]))
            for x in range(16):
                px[x, y] = c
        if gx in (0, 2, 3):
            bx0, bx1 = (0, 3) if gx == 0 else ((13, 16) if gx == 2 else (0, 16))
            for x in range(bx0, min(16, bx1)):
                for y in (0, 1, 14, 15):
                    px[x, y] = P_JADE[3 if y in (1, 14) else 0]
            px[2 if gx == 0 else 13, 3] = P_LACQUER[6]
            px[2 if gx == 0 else 13, 12] = P_LACQUER[6]
        if gx == 9:
            d = ImageDraw.Draw(im)
            d.rectangle((2, 2, 13, 13), outline=P_JADE[1])
            for rx, ry in ((4, 4), (11, 4), (4, 11), (11, 11)):
                px[rx, ry] = P_LACQUER[6]
        put(gx, 5, im)

    for sub in (4, 5):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for y in range(16):
            for x in range(2, 14):
                px[x, y] = P_LACQUER[0] if x in (2, 13) else (P_LACQUER[4] if x in (3, 4) else P_LACQUER[2])
        if sub == 4:
            for x in range(1, 15):
                px[x, 0] = P_JADE[0]
                px[x, 1] = P_JADE[5]
                px[x, 2] = P_LACQUER[6] if x in (4, 11) else P_JADE[3]
        put(sub, 5, im)

    for sub in range(3):
        im = Image.new("RGBA", (16, 16), P_JADE[3])
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, 15, 15), outline=P_JADE[0])
        d.line([(1, 1), (14, 1)], fill=P_JADE[6])
        d.line([(1, 14), (14, 14)], fill=P_JADE[1])
        d.ellipse((5, 5, 10, 10), outline=P_JADE[5], fill=P_JADE[2])
        put(6 + sub, 5, im)

    # Row 6 (+10=16): 4 款镜花水月单向浮桥 (0..2 朱砂雕栏栈桥, 3..5 水月青玉拱桥, 6..8 寒渊冰晶浮台, 9 白玉莲阶)
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        x0, x1 = (1 if sub == 0 else 0), (15 if sub == 2 else 16)
        for x in range(x0, x1):
            px[x, 0] = P_LACQUER[0]
            px[x, 1] = P_LACQUER[5] if (x % 6 != 0) else P_LACQUER[6]
            px[x, 2] = P_LACQUER[4]
            px[x, 3] = P_LACQUER[3]
            px[x, 4] = P_LACQUER[2]
            px[x, 5] = P_LACQUER[0]
        for tx in ((2, 13) if sub == 1 else ((2, 3) if sub == 0 else (12, 13))):
            for ty in range(2, 7):
                px[tx, ty] = P_JADE[4 if ty == 2 else 2]
            px[tx, 7] = P_JADE[0]
        put(sub, 6, im)

    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for x in range(16):
            arch = 1 if (sub == 1 and 4 <= x <= 11) else 0
            px[x, 0] = P_JADE[0]
            px[x, 1] = P_JADE[6]
            px[x, 2] = P_JADE[5]
            px[x, 3] = P_JADE[3]
            if (x % 4 != 2) or sub != 1:
                px[x, 4 - arch] = P_JADE[2]
                px[x, 5 - arch] = P_JADE[0]
        if sub in (0, 2):
            jx = 2 if sub == 0 else 13
            for dy in range(1, 7):
                px[jx, dy] = P_JADE[5 if dy < 3 else 3]
            px[jx, 1] = P_LACQUER[6]
        put(3 + sub, 6, im)

    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for x in range(16):
            px[x, 0] = P_ICE[0]
            px[x, 1] = P_ICE[5] if (x % 3 != 1) else P_ICE[4]
            px[x, 2] = P_ICE[4]
            if (x + sub) % 3 != 1:
                px[x, 3] = P_ICE[3]
                px[x, 4] = P_ICE[2]
            px[x, 5] = P_ICE[0]
        put(6 + sub, 6, im)

    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 15, 5), fill=P_JADE[4], outline=P_JADE[0])
    d.line([(1, 1), (14, 1)], fill=P_JADE[6])
    d.rectangle((3, 5, 12, 7), fill=P_JADE[2], outline=P_JADE[0])
    put(9, 6, im)

    # Row 7 (+10=17): 45° 墨玉冥岩斜切(0..3)、白玉圆月飞檐托角(4..5)、朱漆雀替斜撑(6..7)、寒晶冰棱(8..9)
    for idx, (fx, fy) in enumerate(((False, False), (True, False), (False, True), (True, True))):
        base = obsidian_field(idx)
        out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        bpx, opx = base.load(), out.load()
        for y in range(16):
            sy = 15 - y if fy else y
            lim = 15 - sy
            for x in range(16):
                sx = 15 - x if fx else x
                if sx <= lim:
                    opx[x, y] = P_OBSIDIAN[0] if sx == lim else (P_OBSIDIAN[5 if fy else 2] if sx == lim - 1 else bpx[x, y])
        put(idx, 7, out)

    for idx, (pal_c, is_lacq) in enumerate(((P_JADE, False), (P_JADE, False), (P_LACQUER, True), (P_LACQUER, True))):
        fx = (idx % 2 == 1)
        out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        opx = out.load()
        for y in range(16):
            for x in range(16):
                sx = 15 - x if fx else x
                if is_lacq:
                    diag = sx + y
                    if y <= 2 and sx <= 13:
                        opx[x, y] = pal_c[0 if y == 0 else (5 if y == 1 else 3)]
                    elif 11 <= diag <= 15:
                        opx[x, y] = pal_c[0 if diag in (11, 15) else (5 if diag == 12 else 3)]
                else:
                    r = math.hypot(15 - sx, 15 - y)
                    if r >= 13.0:
                        opx[x, y] = pal_c[0 if r < 14.1 else (6 if r < 15.2 else 3)]
        put(4 + idx, 7, out)

    for gx, top_hang in ((8, True), (9, False)):
        out = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        opx = out.load()
        for cx, h_len in (((4, 13), (11, 9)) if top_hang else ((5, 11), (11, 7))):
            for dy in range(h_len):
                y = dy if top_hang else (15 - dy)
                half = max(0, int((1.0 - dy / float(h_len)) * 2.6))
                for dx in range(-half, half + 1):
                    if 0 <= cx + dx < 16:
                        opx[cx + dx, y] = P_ICE[0] if abs(dx) == half and half > 0 else (P_ICE[5] if dx <= 0 else P_ICE[3])
        put(gx, 7, out)

    # Row 8 (+10=18): 白玉八角宫灯柱(0..2)、朱漆冰裂竖棂框(3..5)、银丝冰晶垂链(6..7)、细棂格梯(8..9)
    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        for y in range(16):
            for x in range(4, 12):
                im.putpixel((x, y), P_JADE[0] if x in (4, 11) else (P_JADE[5] if x in (5, 7) else P_JADE[2]))
        if sub == 0:
            d.rectangle((2, 0, 13, 3), fill=P_JADE[4], outline=P_JADE[0])
            d.line([(3, 1), (12, 1)], fill=P_JADE[6])
        elif sub == 2:
            d.rectangle((2, 12, 13, 15), fill=P_JADE[4], outline=P_JADE[0])
            d.line([(3, 13), (12, 13)], fill=P_JADE[6])
        put(sub, 8, im)

    for sub in range(3):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rectangle((1, 0, 2, 15), fill=P_LACQUER[3], outline=P_LACQUER[0])
        d.rectangle((13, 0, 14, 15), fill=P_LACQUER[3], outline=P_LACQUER[0])
        d.line([(3, 3), (12, 12)], fill=P_LACQUER[4])
        d.line([(12, 3), (3, 12)], fill=P_LACQUER[4])
        d.rectangle((6, 6, 9, 9), outline=P_LACQUER[6])
        put(3 + sub, 8, im)

    for gx, pal_c in ((6, P_ICE), (7, P_JADE)):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        for y0 in (0, 5, 10):
            for dy in range(4):
                im.putpixel((7, y0 + dy), pal_c[5 if dy == 1 else 3])
                im.putpixel((8, y0 + dy), pal_c[1])
        put(gx, 8, im)

    for gx in (8, 9):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        if gx == 8:
            d.line([(4, 0), (4, 15)], fill=P_LACQUER[4])
            d.line([(11, 0), (11, 15)], fill=P_LACQUER[4])
            for ry in (3, 8, 13):
                d.line([(5, ry), (10, ry)], fill=P_JADE[5])
        else:
            d.rectangle((0, 6, 15, 9), fill=P_JADE[3], outline=P_JADE[0])
        put(gx, 8, im)

    # Row 9 (+10=19): 圆月窗弧肩(0..3)、中式雕花白玉美人靠矮栏(4..7)、落樱石沿(8)、冰晶垂檐(9)
    BG_JADE = [rgba("#050814"), rgba("#0b1228"), rgba("#142142"), rgba("#213461"), rgba("#37538a")]
    for idx, (fx, fy) in enumerate(((False, False), (True, False), (False, True), (True, True))):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for y in range(16):
            for x in range(16):
                sx = 15 - x if fx else x
                sy = 15 - y if fy else y
                r = math.hypot(15 - sx, 15 - sy)
                if r >= 11.8:
                    px[x, y] = BG_JADE[0 if r < 12.9 else (4 if r < 14.1 else 2)]
        put(idx, 9, im)

    # (4..7, 19): 中式雕花玉栏垛顶 (水月回纹透孔栏杆，极具东方古庭呼吸感！)
    for idx in range(4):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        px = im.load()
        for x in range(16):
            px[x, 5] = BG_JADE[4]
            px[x, 6] = BG_JADE[2]
            px[x, 14] = BG_JADE[3]
            px[x, 15] = BG_JADE[1]
            # 栏柱与镂空花格
            if x in (0, 1, 7, 8, 14, 15) or ((x + y_chk) % 4 == 0 if (y_chk := 10) else False):
                for y in range(7, 14):
                    px[x, y] = BG_JADE[3 if x in (1, 8, 15) else 1]
            else:
                px[x, 10] = BG_JADE[2]
        if idx % 2 == 0:
            px[0, 4] = P_JADE[5]
            px[1, 4] = P_JADE[4]
        put(4 + idx, 9, im)

    # (8, 19) 散落樱瓣石沿 & (9, 19) 寒冰霜凌垂檐
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    for px_x, px_y, c_hex in ((2, 14, "#ffb8cc"), (3, 14, "#ff7a98"), (8, 15, "#ffdbe6"), (12, 14, "#ff8ca6"), (13, 15, "#ffb8cc")):
        im.putpixel((px_x, px_y), rgba(c_hex))
    put(8, 9, im)

    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = im.load()
    for x in range(16):
        drop = 2 + (hhash(x, 7, 91) % 5)
        for y in range(drop):
            px[x, y] = P_ICE[5 if y == 0 else (4 if y < drop - 1 else 2)]
    put(9, 9, im)


def draw_act5_midground_panel(sheet: Image.Image, row_base: int = 10):
    """Panel 3 (+10 rows: x=10..19, y=15..19): 镜花水月低对比通透中景屏风（满月圆洞窗、冰裂花格屏、朱漆细棂与雾化残边）。"""
    def put(gx: int, gy: int, tile_im: Image.Image):
        sheet.paste(tile_im, (gx * 16, (row_base + gy) * 16))

    BG_OBS = [rgba("#040510"), rgba("#090c20"), rgba("#111636"), rgba("#1c244f"), rgba("#2d3a73")]
    BG_JADE = [rgba("#050814"), rgba("#0b1329"), rgba("#142142"), rgba("#213561"), rgba("#37548a")]
    BG_LACQ = [rgba("#09040a"), rgba("#170812"), rgba("#290e1d"), rgba("#40172b"), rgba("#612640")]

    # A. (10..13, 15..16): 墨靛星云冥岩后壁与柔化上下边
    for v in range(4):
        im = Image.new("RGBA", (16, 16), BG_OBS[1])
        px = im.load()
        for y in range(16):
            for x in range(16):
                wv = math.sin((x + v * 4) * 0.4) + math.cos((y + v * 3) * 0.45)
                if wv > 0.75:
                    px[x, y] = BG_OBS[2]
                elif wv < -0.85:
                    px[x, y] = BG_OBS[0]
                if hhash(x, y, 501 + v) == 254:
                    px[x, y] = BG_JADE[4]
        put(10 + v, 5, im)
        edge = im.copy()
        epx = edge.load()
        for x in range(16):
            cut = 3 + (hhash(x, v, 65) % 4)
            for y in (range(cut) if v < 2 else range(16 - cut, 16)):
                epx[x, y] = (0, 0, 0, 0)
        put(10 + v, 6, edge)

    # B. (14..17, 15): 水月暗玉石壁; (14..15, 16): 莲花灯龛拱顶与龛身; (16, 16) 暗玉柱; (17, 16) 中式海棠十字镂空花窗!
    for v in range(4):
        im = Image.new("RGBA", (16, 16), BG_JADE[2])
        px = im.load()
        s1, s2 = (5 + v * 3) % 13 + 1, (10 + v * 5) % 13 + 1
        for x in range(16):
            px[x, 7] = BG_JADE[0]
            px[x, 8] = BG_JADE[3]
            px[x, 15] = BG_JADE[0]
        for y in range(7):
            px[s1, y] = BG_JADE[0]
        for y in range(8, 15):
            px[s2, y] = BG_JADE[0]
        put(14 + v, 5, im)

    for sub in range(2):
        im = Image.new("RGBA", (16, 16), BG_JADE[2])
        d = ImageDraw.Draw(im)
        if sub == 0:
            d.pieslice((2, 2, 13, 18), 180, 360, fill=BG_JADE[0], outline=BG_JADE[4])
            d.rectangle((3, 10, 12, 15), fill=BG_JADE[0])
        else:
            d.rectangle((2, 0, 13, 14), fill=BG_JADE[0], outline=BG_JADE[3])
        put(14 + sub, 6, im)

    im = Image.new("RGBA", (16, 16), BG_JADE[1])
    ImageDraw.Draw(im).rectangle((4, 0, 11, 15), fill=BG_JADE[2], outline=BG_JADE[0])
    put(16, 6, im)

    # (17, 16): 海棠十字全镂空古典花格砖（大幅提升呼吸感！）
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = im.load()
    for y in range(16):
        for x in range(16):
            if x in (0, 7, 8, 15) or y in (0, 7, 8, 15) or abs(x - 7.5) + abs(y - 7.5) > 9.5:
                px[x, y] = BG_JADE[3 if (x in (1, 8) or y in (1, 8)) else 2]
    put(17, 6, im)

    # C. (18..19, 15..17): 6 块大面积镂空「冰裂纹 / 竹影细棂透景花窗」（透出远景神经元夜空与落樱飞雪！）
    for gy_off in range(3):
        for gx_off in range(2):
            im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
            px = im.load()
            for y in range(16):
                for x in range(16):
                    # 纤细冰裂几何窗棂，80% 像素透明留白呼吸！
                    on_frame = (x in (0, 15)) or (gy_off == 0 and y < 2) or (gy_off == 2 and y > 13)
                    on_ice = ((x + y + gx_off * 4) % 9 == 0) or ((x - y * 2 + gy_off * 3) % 11 == 0)
                    if on_frame:
                        px[x, y] = BG_JADE[4 if y in (1, 14) else 2]
                    elif on_ice:
                        px[x, y] = BG_JADE[3 if (x + y) % 2 == 0 else 1]
            put(18 + gx_off, 5 + gy_off, im)

    # D. (10..14, 17..18): 朱漆暗影古亭细棂屏风 & 圆月漏窗（彻底消灭沉船木板！）
    for gx_off in range(5):
        for gy_off in range(2):
            im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
            px = im.load()
            if gx_off == 4 and gy_off == 0:
                # 古亭满月小圆漏窗
                im.paste(BG_LACQ[2], (0, 0, 16, 16))
                d = ImageDraw.Draw(im)
                d.ellipse((2, 2, 13, 13), fill=(0, 0, 0, 0), outline=BG_LACQ[4])
            else:
                # 镂空朱漆直棂条屏（通透呼吸，不堵视线）
                for y in range(16):
                    for x in range(16):
                        if x % 4 == 0 or y in (0, 15) or (gy_off == 0 and y == 7):
                            px[x, y] = BG_LACQ[4 if x % 4 == 0 else 2]
            put(10 + gx_off, 7 + gy_off, im)

    # (14, 7): 海棠十字全镂空古典花格砖; (15..17, 6..8): 完整 3x3「满月圆洞窗」(48x48 浑圆月华石框，中心全透景！)
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = im.load()
    for y in range(16):
        for x in range(16):
            if x in (0, 7, 8, 15) or y in (0, 7, 8, 15) or abs(x - 7.5) + abs(y - 7.5) > 9.5:
                px[x, y] = BG_JADE[3 if (x in (1, 8) or y in (1, 8)) else 2]
    put(14, 7, im)

    cx_m, cy_m, r_m = 24.0, 24.0, 16.2
    RING_HI = rgba("#7fa6db")
    RING_MID = rgba("#4b6ea3")
    for gy_off in range(3):
        for gx_off in range(3):
            im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
            px = im.load()
            for y in range(16):
                for x in range(16):
                    wx, wy = gx_off * 16 + x + 0.5, gy_off * 16 + y + 0.5
                    dist = math.hypot(wx - cx_m, wy - cy_m)
                    if dist >= r_m:
                        if dist < r_m + 1.4:
                            px[x, y] = RING_HI
                        elif dist < r_m + 2.6:
                            px[x, y] = RING_MID
                        elif dist < r_m + 3.8:
                            px[x, y] = BG_JADE[0]
                        else:
                            px[x, y] = BG_JADE[2 if ((x + y) % 5 != 0) else 3]
            put(15 + gx_off, 6 + gy_off, im)

    for gx in (18, 19):
        im = Image.new("RGBA", (16, 16), BG_OBS[1])
        d = ImageDraw.Draw(im)
        for cy in (4, 11):
            d.arc((-2, cy, 18, cy + 6), 0, 180, fill=BG_JADE[3 if gx == 18 else 4])
        put(gx, 8, im)

    # Row 9 (+10=19, cols 10..19): 10 块墨靛与暗玉 Bayer 雾化残边
    bayer = ((0, 8, 2, 10), (12, 4, 14, 6), (3, 11, 1, 9), (15, 7, 13, 5))
    for side in range(4):
        for fam, pal_bg in ((0, BG_OBS), (1, BG_JADE)):
            im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
            px = im.load()
            for y in range(16):
                for x in range(16):
                    dist = (y, 15 - y, x, 15 - x)[side]
                    if dist + (hhash(x, y, 70 + side) % 3) > bayer[y & 3][x & 3]:
                        px[x, y] = pal_bg[2 if ((x + y) % 3) else 1]
            put(10 + fam * 4 + side, 9, im)

    for gx, pal_bg in ((18, BG_OBS), (19, BG_JADE)):
        im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        for cx, cy in ((3, 5), (10, 3), (7, 11), (13, 12)):
            im.putpixel((cx, cy), pal_bg[3])
        put(gx, 9, im)


def draw_act5_mirror_moon_band(sheet: Image.Image, carve_47_tile, shapes, places):
    for idx, mask in enumerate(shapes):
        gx, gy = places[idx]
        sheet.paste(carve_47_tile(obsidian_field(idx % 4), P_OBSIDIAN, mask, organic=True), (gx * 16, (10 + gy) * 16))
        sheet.paste(carve_47_tile(jade_field(0), P_JADE, mask, organic=False), ((10 + gx) * 16, (10 + gy) * 16))
    for v_idx, gx in enumerate((7, 8, 9), start=1):
        sheet.paste(obsidian_field(v_idx), (gx * 16, 14 * 16))
    for v_idx, gx in enumerate((17, 18, 19), start=1):
        sheet.paste(jade_field(v_idx), (gx * 16, 14 * 16))
    draw_act5_beams_and_trim(sheet, 10)
    draw_act5_midground_panel(sheet, 10)
