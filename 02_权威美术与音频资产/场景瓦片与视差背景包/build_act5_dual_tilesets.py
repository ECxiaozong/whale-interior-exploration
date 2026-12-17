#!/usr/bin/env python3
"""生成第五幕双界神殿（表界白金大理石 / 里界血丝黑炭石）像素砖块、深处外岩、单向平台及标准 2x2 墙面图集。
严格保留柔肉、光滑硬壁、黏液 3 种其他物理材质不变，不动 A5_01 与其他幕。
纯 Python 标准库实现（零外部依赖）。
"""
from __future__ import annotations

import json
import math
import re
import shutil
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AUTH_DIR = ROOT / "02_权威美术与音频资产" / "场景瓦片与视差背景包" / "act5_temple"
GODOT_DIR = ROOT / "01_正式开发" / "Godot4_LDtk实时热重载无字主工程" / "assets" / "environment" / "act5_temple"
TILED_ASSETS = ROOT / "01_正式开发" / "Tiled_鲸魂曲大世界关卡工程" / "assets"
TILED_TILESETS = ROOT / "01_正式开发" / "Tiled_鲸魂曲大世界关卡工程" / "tilesets"
BASE_WALL_2X2 = TILED_ASSETS / "wall_2x2_autotile_sheet.png"
BASE_WALL_TSJ = TILED_TILESETS / "墙面2x2材质.tsj"
BASE_TRES = ROOT / "01_正式开发" / "Godot4_LDtk实时热重载无字主工程" / "assets" / "environment" / "tilesets" / "wall_2x2_tileset.tres"


def hex_rgba(s: str, a: int = 255) -> tuple[int, int, int, int]:
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def hhash(x: int, y: int, seed: int = 0) -> int:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return (n ^ (n >> 16)) & 0xFF


class Canvas:
    def __init__(self, w: int, h: int, fill: tuple[int, int, int, int] = (0, 0, 0, 0)):
        self.w = w
        self.h = h
        self.buf = bytearray(fill * (w * h))

    def get(self, x: int, y: int) -> tuple[int, int, int, int]:
        if x < 0 or y < 0 or x >= self.w or y >= self.h:
            return (0, 0, 0, 0)
        i = (y * self.w + x) * 4
        return (self.buf[i], self.buf[i + 1], self.buf[i + 2], self.buf[i + 3])

    def set(self, x: int, y: int, c: tuple[int, int, int, int]) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y * self.w + x) * 4
            self.buf[i] = c[0]
            self.buf[i + 1] = c[1]
            self.buf[i + 2] = c[2]
            self.buf[i + 3] = c[3]

    def blit(self, src: "Canvas", dx: int, dy: int, sx: int = 0, sy: int = 0, sw: int | None = None, sh: int | None = None) -> None:
        sw = src.w if sw is None else sw
        sh = src.h if sh is None else sh
        for y in range(sh):
            ty = dy + y
            if ty < 0 or ty >= self.h:
                continue
            for x in range(sw):
                tx = dx + x
                if tx < 0 or tx >= self.w:
                    continue
                c = src.get(sx + x, sy + y)
                self.set(tx, ty, c)

    def copy(self) -> "Canvas":
        out = Canvas(self.w, self.h)
        out.buf[:] = self.buf
        return out


def read_png(path: Path) -> Canvas:
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos = 8
    ihdr = None
    idat = bytearray()
    plte = None
    trns = None
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        ctype = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            ihdr = struct.unpack(">IIBBBBB", chunk)
        elif ctype == b"PLTE":
            plte = chunk
        elif ctype == b"tRNS":
            trns = chunk
        elif ctype == b"IDAT":
            idat.extend(chunk)
        elif ctype == b"IEND":
            break
    w, h, bd, ct, _, _, _ = ihdr
    assert bd == 8
    bpp = {2: 3, 3: 1, 6: 4}[ct]
    raw = zlib.decompress(bytes(idat))
    stride = w * bpp
    recon = bytearray(h * stride)
    for y in range(h):
        ftype = raw[y * (stride + 1)]
        row = raw[y * (stride + 1) + 1 : (y + 1) * (stride + 1)]
        prev = recon[(y - 1) * stride : y * stride] if y > 0 else bytes(stride)
        cur = bytearray(stride)
        for i in range(stride):
            a = cur[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            x = row[i]
            if ftype == 0:
                val = x
            elif ftype == 1:
                val = (x + a) & 255
            elif ftype == 2:
                val = (x + b) & 255
            elif ftype == 3:
                val = (x + ((a + b) >> 1)) & 255
            elif ftype == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                val = (x + pr) & 255
            else:
                raise ValueError(f"Unsupported PNG filter {ftype}")
            cur[i] = val
        recon[y * stride : (y + 1) * stride] = cur
    out = Canvas(w, h)
    for y in range(h):
        for x in range(w):
            idx = (y * w + x) * bpp
            if ct == 6:
                out.set(x, y, (recon[idx], recon[idx + 1], recon[idx + 2], recon[idx + 3]))
            elif ct == 2:
                out.set(x, y, (recon[idx], recon[idx + 1], recon[idx + 2], 255))
            elif ct == 3:
                pi = recon[idx]
                a = trns[pi] if (trns is not None and pi < len(trns)) else 255
                out.set(x, y, (plte[pi * 3], plte[pi * 3 + 1], plte[pi * 3 + 2], a))
    return out


def write_png(path: Path, cv: Canvas) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    raw = bytearray()
    stride = cv.w * 4
    for y in range(cv.h):
        raw.append(0)
        raw.extend(cv.buf[y * stride : (y + 1) * stride])

    def chunk(ctype: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(ctype + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + ctype + payload + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", cv.w, cv.h, 8, 6, 0, 0, 0)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(data)


# =============================================================================
# 色板定义（直接提取自策划/美术参考图色块）
# =============================================================================
# 表世界外岩（浅紫蓝带白大理石纹）
UP_ROCK = [
    hex_rgba("#5c65a8"),  # 0 深蓝紫
    hex_rgba("#838ccf"),  # 1 中蓝紫
    hex_rgba("#a4ace8"),  # 2 浅蓝紫
    hex_rgba("#c8cff8"),  # 3 淡紫白
    hex_rgba("#edf0ff"),  # 4 白色大理石裂纹
]
# 表世界内砖（蓝边白金大理石砖）
UP_BRICK = [
    hex_rgba("#636db3"),  # 0 蓝紫砖缝/描边
    hex_rgba("#a6b0de"),  # 1 砖面阴影/斜纹
    hex_rgba("#dce2f7"),  # 2 浅冷白砖底
    hex_rgba("#eef1fc"),  # 3 亮白砖面
    hex_rgba("#fbfcff"),  # 4 顶面纯白高光
    hex_rgba("#e8d6a4"),  # 5 点缀金饰
]
# 表世界单向平台
UP_PLANK = [
    hex_rgba("#5c65a8"),  # 0 轮廓描边
    hex_rgba("#b8c3ee"),  # 1 阴影冷蓝
    hex_rgba("#e4e9fa"),  # 2 亮灰蓝
    hex_rgba("#ffffff"),  # 3 顶面纯白
    hex_rgba("#d9bc77"),  # 4 金色暗条/铆钉
    hex_rgba("#f0dca2"),  # 5 金色亮条
]

# 里世界外岩（黑红血肉碎岩）
LO_ROCK = [
    hex_rgba("#0c0104"),  # 0 黑缝
    hex_rgba("#2b050c"),  # 1 暗血底
    hex_rgba("#540b16"),  # 2 深红岩块
    hex_rgba("#851422"),  # 3 中红岩块
    hex_rgba("#c92032"),  # 4 亮红血斑高光
]
# 里世界内砖（血丝黑炭石砖）
LO_BRICK = [
    hex_rgba("#090204"),  # 0 纯黑砖缝/描边
    hex_rgba("#190b10"),  # 1 黑炭砖底
    hex_rgba("#28131b"),  # 2 暗紫褐砖面
    hex_rgba("#3b1e28"),  # 3 中暗砖面
    hex_rgba("#5c3d46"),  # 4 砖面高光/纹理
    hex_rgba("#ad1726"),  # 5 猩红血丝
    hex_rgba("#851422"),  # 6 暗血丝过渡
]
# 里世界单向平台
LO_PLANK = [
    hex_rgba("#0a0103"),  # 0 轮廓黑
    hex_rgba("#473035"),  # 1 暗灰石
    hex_rgba("#6e5258"),  # 2 中灰石
    hex_rgba("#967a7e"),  # 3 亮灰石高光
    hex_rgba("#4f0914"),  # 4 深血暗红
    hex_rgba("#8c101e"),  # 5 猩红血丝
    hex_rgba("#c91e30"),  # 6 亮血滴
]


# =============================================================================
# 1. 表世界无缝白金大理石砖 (128x64)
# =============================================================================
def gen_upper_brick_sheet(w: int = 128, h: int = 64) -> Canvas:
    cv = Canvas(w, h, UP_BRICK[3])
    # 8px 高一层砖，每 16px 格刚好 2 层，错缝排列
    course_h = 8
    for row_idx in range(h // course_h):
        y0 = row_idx * course_h
        offset = 0 if (row_idx % 2 == 0) else 8
        for x in range(w):
            # 砖宽 16px，错缝
            bx = (x + offset) % 16
            brick_id = ((x + offset) // 16) + row_idx * 17
            bh = hhash(brick_id, row_idx, 101)
            for dy in range(course_h):
                y = y0 + dy
                if dy == course_h - 1 or bx == 0:
                    # 蓝紫砖缝
                    c = UP_BRICK[0]
                elif dy == 0:
                    c = UP_BRICK[4] if bx > 1 else UP_BRICK[2]
                elif dy == course_h - 2:
                    c = UP_BRICK[2]
                elif bx == 1:
                    c = UP_BRICK[4] if dy < 5 else UP_BRICK[2]
                elif bx == 15:
                    c = UP_BRICK[1] if dy >= 2 else UP_BRICK[2]
                else:
                    # 砖体：冷白底 + 柔和斜向大理石反光条
                    diag = (bx + dy + (bh % 7)) % 13
                    if diag == 0 and dy in (1, 2, 3, 4):
                        c = UP_BRICK[4]
                    elif diag == 6 and dy in (2, 3, 4, 5):
                        c = UP_BRICK[2]
                    elif diag == 7 and dy in (3, 4, 5) and (bh & 3) == 0:
                        c = UP_BRICK[1]
                    else:
                        c = UP_BRICK[3] if (bh & 1) == 0 else UP_BRICK[2]
                    # 稀疏点缀极细金饰微点（呼应图 2）
                    if (bh % 11 == 0) and dy == 1 and bx in (5, 6):
                        c = UP_BRICK[5]
                    elif (bh % 13 == 0) and dy == 5 and bx == 11:
                        c = UP_BRICK[5]
                cv.set(x, y, c)
    return cv


# =============================================================================
# 2. 表世界无缝浅紫蓝裂纹大理石外岩 (128x64)
# =============================================================================
def gen_upper_deep_rock(w: int = 128, h: int = 64) -> Canvas:
    cv = Canvas(w, h, UP_ROCK[2])
    # 多层舒展波浪紫蓝云石底
    for y in range(h):
        for x in range(w):
            tx = x * 2.0 * math.pi / w
            ty = y * 2.0 * math.pi / h
            v = (
                math.sin(tx * 2.0 + ty * 1.0 + math.sin(ty * 2.0) * 0.9) * 0.55
                + math.cos(tx * 3.0 - ty * 2.0 + 1.1) * 0.30
                + math.sin(tx * 5.0 + ty * 3.0) * 0.15
            )
            if v < -0.36:
                c = UP_ROCK[1]
            elif v < 0.18:
                c = UP_ROCK[2]
            else:
                c = UP_ROCK[3]
            cv.set(x, y, c)

    # 绘制可无缝平铺的折线白色大理石裂纹（图 2 上半特色）
    vein_starts = [(12, 0), (54, 0), (96, 0), (0, 22), (0, 48)]
    for vi, (sx, sy) in enumerate(vein_starts):
        x, y = float(sx), float(sy)
        dx = 1.0 if sy == 0 else 1.4
        dy = 0.85 if sy == 0 else 0.55
        steps = 110 if sy == 0 else 130
        for s in range(steps):
            ix, iy = int(round(x)) % w, int(round(y)) % h
            cv.set(ix, iy, UP_ROCK[4])
            # 1px 柔和淡紫白晕边
            nx, ny = (ix + 1) % w, iy
            if cv.get(nx, ny) == UP_ROCK[1]:
                cv.set(nx, ny, UP_ROCK[2])
            elif cv.get(nx, ny) == UP_ROCK[2]:
                cv.set(nx, ny, UP_ROCK[3])
            # 小分叉
            if s % 19 == 7:
                bx, by = ix, iy
                bdir = -1 if ((s + vi) % 2 == 0) else 1
                for k in range(1, 9):
                    bx = (bx + bdir) % w
                    by = (by + (1 if k % 2 == 0 else 0)) % h
                    cv.set(bx, by, UP_ROCK[4] if k < 6 else UP_ROCK[3])
            jitter = (hhash(s, vi, 303) / 255.0 - 0.5) * 1.4
            x += dx + jitter * 0.7
            y += dy + (hhash(vi, s, 509) / 255.0 - 0.5) * 0.6
    return cv


# =============================================================================
# 3. 里世界无缝血丝黑炭石砖 (128x64)
# =============================================================================
def gen_lower_brick_sheet(w: int = 128, h: int = 64) -> Canvas:
    cv = Canvas(w, h, LO_BRICK[1])
    course_h = 8
    for row_idx in range(h // course_h):
        y0 = row_idx * course_h
        offset = 0 if (row_idx % 2 == 0) else 8
        for x in range(w):
            bx = (x + offset) % 16
            brick_id = ((x + offset) // 16) + row_idx * 19
            bh = hhash(brick_id, row_idx, 701)
            for dy in range(course_h):
                y = y0 + dy
                if dy == course_h - 1 or bx == 0:
                    c = LO_BRICK[0]
                elif dy == 0:
                    c = LO_BRICK[3] if (bx > 1 and (bh + bx) % 5 != 0) else LO_BRICK[2]
                elif dy == course_h - 2:
                    c = LO_BRICK[1]
                else:
                    n = hhash(x, y, 733)
                    if n > 232 and dy <= 3:
                        c = LO_BRICK[4]
                    elif n > 145:
                        c = LO_BRICK[3]
                    elif n > 55:
                        c = LO_BRICK[2]
                    else:
                        c = LO_BRICK[1]
                # 猩红血丝沿砖缝与砖体裂纹渗透（呼应图 2 下半）
                if dy == course_h - 1 and (bh % 5 == 0) and bx in (4, 5, 6, 7, 11, 12):
                    c = LO_BRICK[5] if bx in (5, 6, 11) else LO_BRICK[6]
                elif (bh % 7 == 0) and dy in (1, 2, 3) and bx == (4 + (bh % 7) + (dy % 2)):
                    c = LO_BRICK[5] if dy == 2 else LO_BRICK[6]
                elif (bh % 9 == 0) and dy in (4, 5, 6) and bx == (10 + (dy // 2)):
                    c = LO_BRICK[6]
                cv.set(x, y, c)
    return cv


# =============================================================================
# 4. 里世界无缝黑红血肉碎岩细胞石 (128x64)
# =============================================================================
def gen_lower_deep_rock(w: int = 128, h: int = 64) -> Canvas:
    cv = Canvas(w, h, LO_ROCK[0])
    # 周期性 Voronoi 血肉细胞岩块（约 8x8 网格扰动）
    gx_n, gy_n = 16, 8
    cw, ch = w / gx_n, h / gy_n
    pts: list[tuple[float, float, int]] = []
    for gy in range(gy_n):
        for gx in range(gx_n):
            px = (gx + 0.18 + 0.64 * (hhash(gx, gy, 901) / 255.0)) * cw
            py = (gy + 0.18 + 0.64 * (hhash(gx, gy, 907) / 255.0)) * ch
            pts.append((px, py, hhash(gx, gy, 919)))

    for y in range(h):
        for x in range(w):
            d1 = 1e9
            d2 = 1e9
            best_pt = (0.0, 0.0, 0)
            for px, py, ph in pts:
                dx = abs(x - px)
                if dx > w * 0.5:
                    dx = w - dx
                dy = abs(y - py)
                if dy > h * 0.5:
                    dy = h - dy
                dist = math.sqrt(dx * dx + dy * dy)
                if dist < d1:
                    d2 = d1
                    d1 = dist
                    best_pt = (px, py, ph)
                elif dist < d2:
                    d2 = dist
            edge = d2 - d1
            if edge < 1.15:
                c = LO_ROCK[0]
            elif edge < 2.05:
                c = LO_ROCK[1]
            else:
                # 细胞内部：左上受光略亮、右下偏暗
                px, py, ph = best_pt
                sx = x - px
                if sx > w * 0.5:
                    sx -= w
                elif sx < -w * 0.5:
                    sx += w
                sy = y - py
                if sy > h * 0.5:
                    sy -= h
                elif sy < -h * 0.5:
                    sy += h
                shade = -sx * 0.35 - sy * 0.45 + (ph % 5) * 0.18
                if d1 < 1.75 and shade > 0.25:
                    c = LO_ROCK[4]
                elif shade > -0.25 and edge > 2.6:
                    c = LO_ROCK[3]
                else:
                    c = LO_ROCK[2]
            cv.set(x, y, c)
    return cv


# =============================================================================
# 5. 图 1 单向平台：48x16（左端cap 16px + 中段可平铺 16px + 右端cap 16px）
# =============================================================================
def gen_upper_platform() -> Canvas:
    cv = Canvas(48, 16, (0, 0, 0, 0))
    O, B, L, W, G, Y = UP_PLANK

    # 通用中段 & 两端主体 (x: 1..46)
    for x in range(1, 47):
        # 顶面纯白 + 浅蓝微缝
        cv.set(x, 0, W)
        cv.set(x, 1, L if (x % 16 in (0, 15)) else W)
        cv.set(x, 2, L)
        cv.set(x, 3, B)
        # 金色镶边带（图 1 标志性黄白金格纹）
        if x % 4 == 0:
            cv.set(x, 4, G)
        elif x % 4 == 1:
            cv.set(x, 4, Y)
        elif x % 4 == 2:
            cv.set(x, 4, Y)
        else:
            cv.set(x, 4, G)
        # 底梁冷蓝与深蓝描边
        cv.set(x, 5, B)
        cv.set(x, 6, O)

    # 左右端斜切圆角描边
    for y in (0, 1, 2, 3, 4):
        cv.set(0, y, O if y in (1, 2, 3) else (0, 0, 0, 0))
        cv.set(47, y, O if y in (1, 2, 3) else (0, 0, 0, 0))
    cv.set(1, 0, O)
    cv.set(46, 0, O)
    cv.set(1, 4, O)
    cv.set(46, 4, O)
    cv.set(1, 5, O)
    cv.set(46, 5, O)

    # 左右两端华丽圣殿垂饰角托（图 1 左右两侧三角形蓝金挂坠）
    for side in (0, 1):
        cx = 5 if side == 0 else 42
        for dx, dy, c in [
            (-2, 6, O), (-1, 6, B), (0, 6, W), (1, 6, B), (2, 6, O),
            (-2, 7, O), (-1, 7, L), (0, 7, Y), (1, 7, B), (2, 7, O),
            (-1, 8, O), (0, 8, B), (1, 8, O),
            (0, 9, O),
        ]:
            cv.set(cx + dx, dy, c)

    # 中段周期性小圆珠垂饰 (每 16px 一颗，位于中段正中 x=24)
    for cx in (23,):
        for dx, dy, c in [
            (-1, 6, O), (0, 6, W), (1, 6, O),
            (-1, 7, O), (0, 7, L), (1, 7, O),
            (0, 8, O),
        ]:
            cv.set(cx + dx, dy, c)
    return cv


def gen_lower_platform() -> Canvas:
    cv = Canvas(48, 16, (0, 0, 0, 0))
    K, D, M, H, R0, R1, R2 = LO_PLANK

    # 8px 分节黑石块 + 猩红血丝缠绕 + 下垂血尖刺（图 1 下半）
    for x in range(1, 47):
        bx = x % 8
        blk = x // 8
        # Row 0: 顶部轮廓与圆角高光
        if bx in (0, 7):
            cv.set(x, 0, K)
        elif bx in (2, 3, 4):
            cv.set(x, 0, H)
        else:
            cv.set(x, 0, M)
        # Row 1: 石块亮面
        if bx == 0:
            cv.set(x, 1, K)
        elif bx in (1, 2, 3):
            cv.set(x, 1, H if (blk % 2 == 0 or bx != 3) else M)
        elif bx in (4, 5):
            cv.set(x, 1, M)
        else:
            cv.set(x, 1, D)
        # Row 2: 石块中暗面 + 血丝渗入
        if bx == 0:
            cv.set(x, 2, R1 if blk % 2 == 0 else K)
        elif bx in (1, 2):
            cv.set(x, 2, M)
        elif bx in (3, 4, 5):
            cv.set(x, 2, D)
        else:
            cv.set(x, 2, R0 if (blk % 3 == 1) else D)
        # Row 3: 猩红血丝缠绕带
        if bx in (0, 1):
            cv.set(x, 3, R1)
        elif bx in (2, 3):
            cv.set(x, 3, R2 if (blk + bx) % 2 == 0 else R1)
        elif bx in (4, 5):
            cv.set(x, 3, R0)
        else:
            cv.set(x, 3, D)
        # Row 4: 底缘黑边 + 血块
        cv.set(x, 4, R0 if bx in (2, 5) else K)

    # 左右封边
    for y in (1, 2, 3):
        cv.set(0, y, K)
        cv.set(47, y, K)

    # 下垂血刺与暗灰骨钉（错落长度，中段 16px 可无缝循环）
    spikes = [
        # 左端 cap (0..15)
        (2, 5, [R1, R2, R1, K]),
        (6, 5, [D, R0, K]),
        (10, 5, [R0, R1, R2, K]),
        (14, 5, [D, K]),
        # 中段 (16..31)
        (18, 5, [R1, R2, K]),
        (22, 5, [D, R0, R1, K]),
        (26, 5, [R0, R2, K]),
        (30, 5, [D, K]),
        # 右端 cap (32..47)
        (34, 5, [R1, R2, K]),
        (38, 5, [D, R0, K]),
        (42, 5, [R0, R1, R2, K]),
        (45, 5, [R1, R2, R1, K]),
    ]
    for sx, sy, cols in spikes:
        for i, c in enumerate(cols):
            cv.set(sx, sy + i, c)
            if i == 0:
                if sx - 1 >= 1:
                    cv.set(sx - 1, sy, K if cv.get(sx - 1, sy)[3] == 0 else cv.get(sx - 1, sy))
                if sx + 1 <= 46:
                    cv.set(sx + 1, sy, K if cv.get(sx + 1, sy)[3] == 0 else cv.get(sx + 1, sy))
    return cv


# =============================================================================
# 6. 解析 wall_2x2_tileset.tres 的 47-tile 邻接掩码并合成第五幕 2x2 图集
# =============================================================================
def parse_panel0_peering() -> dict[tuple[int, int], set[str]]:
    text = BASE_TRES.read_text(encoding="utf-8")
    tiles: dict[tuple[int, int], set[str]] = {}
    for m in re.finditer(r"(\d+):(\d+)/0/terrains_peering_bit/(\w+) = (\d+)", text):
        x, y, side = int(m.group(1)), int(m.group(2)), m.group(3)
        if x < 10 and y < 5:
            tiles.setdefault((x, y), set()).add(side)
    return tiles


def build_47tile_panel(is_upper: bool, brick_sheet: Canvas, deep_sheet: Canvas, plank_strip: Canvas) -> Canvas:
    """生成 10x5 (160x80) 的 Panel 0（47-tile 硬骨墙 + (7..9, 4) 单向平台）。"""
    peering = parse_panel0_peering()
    panel = Canvas(160, 80, (0, 0, 0, 0))

    outline = UP_BRICK[0] if is_upper else LO_BRICK[0]
    hi_top = UP_BRICK[4] if is_upper else LO_BRICK[4]
    gold_or_blood = UP_BRICK[5] if is_upper else LO_BRICK[5]
    blood_dark = UP_BRICK[1] if is_upper else LO_BRICK[6]
    side_hi = UP_BRICK[4] if is_upper else LO_BRICK[3]

    for ty in range(5):
        for tx in range(10):
            if ty == 4 and tx >= 7:
                continue  # (7..9, 4) 留给单向平台
            sides = peering.get((tx, ty), set())
            all8 = len(sides) == 8
            src = deep_sheet if all8 else brick_sheet
            ox = (tx * 16) % src.w
            oy = (ty * 16) % src.h
            for py in range(16):
                for px in range(16):
                    c = src.get((ox + px) % src.w, (oy + py) % src.h)
                    panel.set(tx * 16 + px, ty * 16 + py, c)
            if all8:
                continue

            # 按缺失邻接边绘制 crisp 外轮廓 + 顶面装饰
            air_t = "top_side" not in sides
            air_b = "bottom_side" not in sides
            air_l = "left_side" not in sides
            air_r = "right_side" not in sides
            air_tl = not air_t and not air_l and "top_left_corner" not in sides
            air_tr = not air_t and not air_r and "top_right_corner" not in sides
            air_bl = not air_b and not air_l and "bottom_left_corner" not in sides
            air_br = not air_b and not air_r and "bottom_right_corner" not in sides

            bx0, by0 = tx * 16, ty * 16
            if air_t:
                for px in range(16):
                    panel.set(bx0 + px, by0, outline)
                    panel.set(bx0 + px, by0 + 1, hi_top)
                    if is_upper and px in (3, 4, 11, 12):
                        panel.set(bx0 + px, by0 + 1, gold_or_blood)
            if air_b:
                for px in range(16):
                    panel.set(bx0 + px, by0 + 15, outline)
                    if not is_upper and px in (4, 5, 11):
                        panel.set(bx0 + px, by0 + 14, gold_or_blood)
                        panel.set(bx0 + px, by0 + 13, blood_dark)
            if air_l:
                for py in range(16):
                    panel.set(bx0, by0 + py, outline)
                    if py > 0 and py < 15:
                        panel.set(bx0 + 1, by0 + py, side_hi)
            if air_r:
                for py in range(16):
                    panel.set(bx0 + 15, by0 + py, outline)

            # 内凹角 2x2 描边
            for cond, cx, cy in [
                (air_tl, 0, 0),
                (air_tr, 14, 0),
                (air_bl, 0, 14),
                (air_br, 14, 14),
            ]:
                if cond:
                    for dy in (0, 1):
                        for dx in (0, 1):
                            panel.set(bx0 + cx + dx, by0 + cy + dy, outline)

    # 放入单向平台到 (7,4), (8,4), (9,4)
    panel.blit(plank_strip, 7 * 16, 4 * 16, 0, 0, 48, 16)
    return panel


def shift_plank_lower(plank_strip: Canvas) -> Canvas:
    """把中段单向平台下移到格子下半部，填入 (18, 9) 槽位。"""
    cell = Canvas(16, 16, (0, 0, 0, 0))
    for y in range(10):
        for x in range(16):
            c = plank_strip.get(16 + x, y)
            if c[3] > 0 and y + 6 < 16:
                cell.set(x, y + 6, c)
    return cell


def write_act5_tsj(dest_path: Path, name: str, image_rel: str) -> None:
    data = json.loads(BASE_WALL_TSJ.read_text(encoding="utf-8"))
    data["name"] = name
    data["image"] = image_rel
    dest_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> None:
    up_brick = gen_upper_brick_sheet()
    up_deep = gen_upper_deep_rock()
    up_plank = gen_upper_platform()

    lo_brick = gen_lower_brick_sheet()
    lo_deep = gen_lower_deep_rock()
    lo_plank = gen_lower_platform()

    # 1. 更新 act5_upper_materials.png & act5_lower_materials.png 的 slot 0（仅替换硬骨主砖，保留其余 3 种材质不变！）
    for is_upper, fname, brick in [
        (True, "act5_upper_materials.png", up_brick),
        (False, "act5_lower_materials.png", lo_brick),
    ]:
        src_path = GODOT_DIR / fname
        mat = read_png(src_path)
        assert mat.w == 512 and mat.h == 64, f"Unexpected size for {src_path}: {mat.w}x{mat.h}"
        mat.blit(brick, 0, 0, 0, 0, 128, 64)
        write_png(AUTH_DIR / fname, mat)
        write_png(GODOT_DIR / fname, mat)

    # 2. 输出深处外岩与单向平台专属贴图（权威库 + Godot）
    for fname, cv in [
        ("act5_upper_deep_rock.png", up_deep),
        ("act5_lower_deep_rock.png", lo_deep),
        ("act5_upper_platform.png", up_plank),
        ("act5_lower_platform.png", lo_plank),
    ]:
        write_png(AUTH_DIR / fname, cv)
        write_png(GODOT_DIR / fname, cv)

    # 3. 合成标准 320x160 第五幕表/里 2x2 墙面图集（仅替换 Panel 0 硬骨砖 + 单向台，保留柔肉/光滑/黏液不变！）
    base_2x2 = read_png(BASE_WALL_2X2)
    assert base_2x2.w == 320 and base_2x2.h == 160

    for is_upper, img_name, tsj_name, ts_title, brick, deep, plank in [
        (True, "act5_upper_wall_2x2.png", "墙面2x2材质_第五幕表界.tsj", "墙面2x2材质_第五幕表界", up_brick, up_deep, up_plank),
        (False, "act5_lower_wall_2x2.png", "墙面2x2材质_第五幕里界.tsj", "墙面2x2材质_第五幕里界", lo_brick, lo_deep, lo_plank),
    ]:
        sheet = base_2x2.copy()
        panel0 = build_47tile_panel(is_upper, brick, deep, plank)
        sheet.blit(panel0, 0, 0, 0, 0, 160, 80)
        # 同时替换 (18, 9) 低位单向平台槽位
        sheet.blit(shift_plank_lower(plank), 18 * 16, 9 * 16, 0, 0, 16, 16)
        write_png(AUTH_DIR / img_name, sheet)
        write_png(GODOT_DIR / img_name, sheet)
        write_png(TILED_ASSETS / img_name, sheet)
        write_act5_tsj(TILED_TILESETS / tsj_name, ts_title, f"../assets/{img_name}")

    print("OK: generated Act 5 dual-realm bricks, deep rocks, platforms, and 2x2 wall tilesets.")


if __name__ == "__main__":
    main()
