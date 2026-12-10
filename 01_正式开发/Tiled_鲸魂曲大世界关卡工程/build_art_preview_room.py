#!/usr/bin/env python3
"""将美术提供的 4 张 48x48 (3x3) 墙面贴图切割扩展为 320x160 47-tile 预览图集，并搭建 ART01 展厅。"""
import json
import shutil
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
SRC_DIR = Path("/Users/zongyi/Downloads/新建文件夹")
SHOWCASE_DIR = HERE / "示例/02_机制与知识锁展厅"
OUT_DIR = SHOWCASE_DIR / "04_特殊机关与会议新创意"
PREVIEW_DIR = OUT_DIR / "preview_assets"
SOURCES_COPY_DIR = PREVIEW_DIR / "sources"
OFFICIAL_SHEET = REPO / "01_正式开发/Godot4_LDtk实时热重载无字主工程/assets/environment/tilesets/wall_2x2_autotile_sheet.png"
OFFICIAL_TSJ = HERE / "tilesets/墙面2x2材质.tsj"

OFFSETS = ((0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1))
PANEL_FILES = (
    (0, "z2.png"),     # Panel 0: 骨质壁 (hard_bone / brittle)
    (1, "2223.png"),   # Panel 1: 软肉壁 (soft_flesh)
    (2, "z3.png"),     # Panel 2: 光滑骨质壁 (hard_smooth_wall)
    (3, "2224.png"),   # Panel 3: 带粘液软肉壁 (mucus)
)


def canonical(mask: int) -> int:
    for k in (1, 3, 5, 7):
        if not (mask & (1 << (k - 1)) and mask & (1 << ((k + 1) % 8))):
            mask &= ~(1 << k)
    return mask


def compute_shapes() -> list[int]:
    square = {(x, y) for x in range(3) for y in range(3)}
    nine = [
        canonical(sum(1 << k for k, (dx, dy) in enumerate(OFFSETS) if (x + dx, y + dy) in square))
        for y in range(3) for x in range(3)
    ]
    return nine + [0] + sorted(set(map(canonical, range(256))) - set(nine) - {0})


SHAPES = compute_shapes()


def atlas_xy(panel_idx: int, tile_idx: int) -> tuple[int, int]:
    places = [(x, y) for y in range(3) for x in range(3)]
    places += [(x, y) for y in range(5) for x in range(10) if (x, y) not in places]
    x, y = places[tile_idx]
    return x + 10 * (panel_idx % 2), y + 5 * (panel_idx // 2)


def slice_3x3(img: Image.Image) -> list[list[Image.Image]]:
    rgba = img.convert("RGBA")
    return [[rgba.crop((cx * 16, cy * 16, (cx + 1) * 16, (cy + 1) * 16)) for cx in range(3)] for cy in range(3)]


def outer_edge_colors(src: list[list[Image.Image]]) -> tuple[tuple[int, int, int, int], tuple[int, int, int, int]]:
    """从原图顶部中间图块外沿提取深色描边与次外沿过渡色，仅用于补齐内拐角 2x2。"""
    top = src[0][1]
    c0 = top.getpixel((8, 0))
    c1 = top.getpixel((8, 1))
    if c0[3] == 0:
        c0 = src[0][0].getpixel((1, 0)) if src[0][0].getpixel((1, 0))[3] > 0 else c1
    if c1[3] == 0:
        c1 = c0
    return c0, c1


def build_47_tile(src: list[list[Image.Image]], mask: int, edge_cols: tuple) -> Image.Image:
    out = Image.new("RGBA", (16, 16))
    # 每个 8x8 象限根据朝外的两侧及斜角连通性从 3x3 九宫格中取对应象限拼合
    quads = (
        (0, 0, 6, 0, 7),  # 左上象限: L(6), U(0), UL(7)
        (8, 0, 2, 0, 1),  # 右上象限: R(2), U(0), UR(1)
        (0, 8, 6, 4, 5),  # 左下象限: L(6), D(4), DL(5)
        (8, 8, 2, 4, 3),  # 右下象限: R(2), D(4), DR(3)
    )
    c0, c1 = edge_cols
    for qx, qy, h_bit, v_bit, d_bit in quads:
        has_h = bool(mask & (1 << h_bit))
        has_v = bool(mask & (1 << v_bit))
        has_d = bool(mask & (1 << d_bit))
        sx = 1 if has_h else (0 if qx == 0 else 2)
        sy = 1 if has_v else (0 if qy == 0 else 2)
        patch = src[sy][sx].crop((qx, qy, qx + 8, qy + 8))
        out.paste(patch, (qx, qy))
        if has_h and has_v and not has_d:
            # 内凹角：在贴近空洞的 2x2 内拐角点染上该材质自身的深色轮廓
            cx = 0 if qx == 0 else 7
            cy = 0 if qy == 0 else 7
            nx = 1 if qx == 0 else 6
            ny = 1 if qy == 0 else 6
            out.putpixel((qx + cx, qy + cy), c0)
            out.putpixel((qx + nx, qy + cy), c1)
            out.putpixel((qx + cx, qy + ny), c1)
    return out


def build_sheet() -> Path:
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    SOURCES_COPY_DIR.mkdir(parents=True, exist_ok=True)
    sheet = Image.new("RGBA", (320, 160), (0, 0, 0, 0))
    official = Image.open(OFFICIAL_SHEET).convert("RGBA")

    for panel_idx, fname in PANEL_FILES:
        src_path = SRC_DIR / fname
        shutil.copy2(src_path, SOURCES_COPY_DIR / fname)
        im = Image.open(src_path)
        if im.size != (48, 48):
            raise ValueError(f"{src_path} 尺寸应为 48x48，实际 {im.size}")
        src = slice_3x3(im)
        edge_cols = outer_edge_colors(src)
        for i, mask in enumerate(SHAPES):
            ax, ay = atlas_xy(panel_idx, i)
            if i < 9:
                # 3x3 九宫格直接无损原样贴入
                tile = src[i // 3][i % 3]
            else:
                tile = build_47_tile(src, mask, edge_cols)
            sheet.paste(tile, (ax * 16, ay * 16))
        # 复制每个面板右下角 (7..9, 4) 兼容槽（单向骨台/尖刺槽）
        px0 = 10 * (panel_idx % 2)
        py0 = 5 * (panel_idx // 2)
        compat = official.crop(((px0 + 7) * 16, (py0 + 4) * 16, (px0 + 10) * 16, (py0 + 5) * 16))
        sheet.paste(compat, ((px0 + 7) * 16, (py0 + 4) * 16))

    out_sheet = PREVIEW_DIR / "art_preview_48x48_wall_sheet.png"
    sheet.save(out_sheet, optimize=False, compress_level=9)
    return out_sheet


def build_tsj() -> Path:
    tsj = json.loads(OFFICIAL_TSJ.read_text(encoding="utf-8"))
    tsj["name"] = "美术预览_48x48墙面2x2"
    tsj["image"] = "art_preview_48x48_wall_sheet.png"
    out_tsj = PREVIEW_DIR / "art_preview_wall_2x2.tsj"
    out_tsj.write_text(json.dumps(tsj, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return out_tsj


def make_room_grid() -> tuple[list[int], list[int]]:
    w, h = 32, 18
    # GID: 1=硬骨(tile 21->22), 2=脆岩(tile 121->122), 3=柔肉(tile 31->32),
    #      4=黏液(tile 131->132), 5=单向骨台(tile 87->88), 7=光滑硬壁(tile 199->200)
    gid_map = {0: 0, 1: 22, 2: 122, 3: 32, 4: 132, 5: 88, 7: 200}
    grid = [[0] * w for _ in range(h)]

    def fill(x0: int, y0: int, x1: int, y1: int, kind: int) -> None:
        for y in range(max(0, y0), min(h, y1 + 1)):
            for x in range(max(0, x0), min(w, x1 + 1)):
                grid[y][x] = kind

    # 外围厚框按 4 个分区各自对应材质，顶部和底部连续贯通
    fill(0, 0, 8, 1, 1)
    fill(9, 0, 15, 1, 7)
    fill(16, 0, 23, 1, 3)
    fill(24, 0, 31, 1, 4)

    fill(0, 16, 8, 17, 1)
    fill(9, 16, 15, 17, 7)
    fill(16, 16, 23, 17, 3)
    fill(24, 16, 31, 17, 4)

    # 左右厚边墙
    fill(0, 2, 1, 15, 1)
    fill(30, 2, 31, 15, 4)

    # 1. 左区 (col 0..8): 骨质壁 z2 —— 左拱台、1格挑檐、2格柱、水池底凹槽
    fill(2, 14, 4, 15, 1)    # 左出生台
    fill(2, 6, 4, 7, 1)      # 左上骨台
    fill(5, 8, 6, 8, 1)      # 1格厚骨挑檐
    fill(6, 2, 7, 4, 1)      # 2格垂柱
    fill(5, 14, 5, 15, 2)    # 2格脆岩块对照

    # 2. 中左区 (col 9..15): 光滑骨质壁 z3 —— 3x4 竖纹光柱岛 + 顶悬梁 + L角台
    fill(10, 9, 12, 12, 7)   # 3x4 光滑骨柱岛（完整呈现 3x3 竖纹）
    fill(11, 2, 13, 4, 7)    # 顶部3x3悬垂光骨块
    fill(13, 14, 15, 15, 7)  # 右下 L 平台底座
    fill(15, 12, 15, 13, 7)  # L 形立柱（展示内拐角）

    # 3. 中右区 (col 16..23): 软肉壁 2223 —— 柔肉吊顶拱 + 4x3 孤岛 + 右侧台阶
    fill(18, 2, 20, 4, 3)    # 3x3 柔肉吊块
    fill(17, 8, 20, 10, 3)   # 4x3 柔肉浮岛（展示 3x3 无缝内部肌理）
    fill(17, 14, 19, 15, 3)  # 中下柔肉台
    fill(21, 12, 23, 15, 3)  # 右下阶梯柔肉台（贴邻粘液壁，方便直视对比）

    # 4. 右区 (col 24..31): 带粘液的软肉壁 2224 —— 3x3 悬块 + 阶梯 + 2格挑台
    fill(25, 4, 27, 6, 4)    # 3x3 悬挑带粘液软肉块
    fill(24, 13, 26, 15, 4)  # 紧邻 2223 的台阶（直接对比有无粘液）
    fill(27, 10, 29, 11, 4)  # 右侧高台
    fill(27, 15, 29, 15, 4)  # 右下底床

    # 单向骨台串联各个分区方便实机跑跳切换
    fill(7, 11, 9, 11, 5)
    fill(14, 8, 16, 8, 5)
    fill(22, 7, 24, 7, 5)

    terrain_data = [gid_map[grid[y][x]] for y in range(h) for x in range(w)]
    fluid_data = [0] * (w * h)
    # 在左中下方放一小池清水 (fluid_kind=1 -> GID 257) 测试水体与 z2/z3 墙接缝
    for y in range(15, 16):
        for x in range(6, 10):
            if grid[y][x] == 0:
                fluid_data[y * w + x] = 257
    return terrain_data, fluid_data


def build_room() -> Path:
    terrain_data, fluid_data = make_room_grid()
    objects = [
        {
            "id": 1, "name": "出生点", "type": "Spawn", "class": "出生点",
            "x": 40, "y": 224, "width": 16, "height": 16, "rotation": 0, "visible": True,
            "gid": 769,
            "properties": [{"name": "spawn_id", "type": "string", "value": "start"}],
        },
        {
            "id": 2, "name": "手枪虾祭坛", "type": "Altar", "class": "祭坛",
            "x": 32, "y": 96, "width": 16, "height": 16, "rotation": 0, "visible": True,
            "gid": 527,
            "properties": [
                {"name": "ability", "type": "string", "value": "shrimp"},
                {"name": "act", "type": "int", "value": 1},
            ],
        },
        {
            "id": 3, "name": "红橘子", "type": "Orange", "class": "橘子",
            "x": 176, "y": 144, "width": 16, "height": 16, "rotation": 0, "visible": True,
            "gid": 526,
            "properties": [{"name": "orange_id", "type": "string", "value": "art_preview_orange_1"}],
        },
        {
            "id": 4, "name": "垂吊鮟鱇灯_左中", "type": "AnglerLure", "class": "垂吊鮟鱇灯",
            "x": 144, "y": 40, "width": 16, "height": 16, "rotation": 0, "visible": True,
            "properties": [{"name": "stalk_px", "type": "float", "value": 28.0}],
        },
        {
            "id": 5, "name": "垂吊鮟鱇灯_右中", "type": "AnglerLure", "class": "垂吊鮟鱇灯",
            "x": 368, "y": 40, "width": 16, "height": 16, "rotation": 0, "visible": True,
            "properties": [{"name": "stalk_px", "type": "float", "value": 28.0}],
        },
    ]
    tmj = {
        "compressionlevel": -1, "height": 18, "width": 32, "infinite": False,
        "nextlayerid": 4, "nextobjectid": 6, "orientation": "orthogonal",
        "renderorder": "right-down", "tileheight": 16, "tilewidth": 16,
        "type": "map", "version": "1.10", "tiledversion": "1.12.2",
        "properties": [
            {"name": "id", "type": "string", "value": "ART01"},
            {"name": "act", "type": "int", "value": 1},
            {"name": "bgm_track", "type": "string", "value": "act1_mouth"},
            {"name": "mirror_y", "type": "int", "value": -1},
            {"name": "shader_id", "type": "int", "value": 1},
            {"name": "camera_mode", "type": "string", "value": "lock"},
            {"name": "custom_wall_sheet", "type": "string", "value": "preview_assets/art_preview_48x48_wall_sheet.png"},
            {"name": "showcase_title", "type": "string", "value": "新48x48四种墙面贴图实机预览"},
            {"name": "showcase_goal", "type": "string", "value": "从左到右：①骨质壁(z2) ②光滑骨质壁(z3) ③软肉壁(2223) ④带粘液软肉壁(2224)。"},
        ],
        "tilesets": [
            {"firstgid": 1, "source": "preview_assets/art_preview_wall_2x2.tsj"},
            {"firstgid": 257, "source": "../../../tilesets/流体与风道.tsj"},
            {"firstgid": 513, "source": "../../../tilesets/机关道具.tsj"},
            {"firstgid": 769, "source": "../../../tilesets/主角与形态参考.tsj"},
            {"firstgid": 897, "source": "../../../tilesets/NPC与Boss精灵.tsj"},
            {"firstgid": 1025, "source": "../../../tilesets/主角像素帧.tsj"},
            {"firstgid": 1281, "source": "../../../tilesets/NPC与Boss图集.tsj"},
            {"firstgid": 1537, "source": "../../../tilesets/特效与UI图标.tsj"},
        ],
        "layers": [
            {"id": 1, "name": "地形墙体", "type": "tilelayer", "visible": True, "opacity": 1, "x": 0, "y": 0, "width": 32, "height": 18, "data": terrain_data},
            {"id": 2, "name": "流体与风道", "type": "tilelayer", "visible": True, "opacity": 1, "x": 0, "y": 0, "width": 32, "height": 18, "data": fluid_data},
            {"id": 3, "name": "机关与实体", "type": "objectgroup", "visible": True, "opacity": 1, "x": 0, "y": 0, "draworder": "topdown", "objects": objects},
        ],
    }
    out_tmj = OUT_DIR / "ART01_新48x48四种墙面贴图实机预览.tmj"
    out_tmj.write_text(json.dumps(tmj, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return out_tmj


def register_world(tmj_path: Path) -> None:
    world_path = SHOWCASE_DIR / "机制与知识锁展厅.world"
    world = json.loads(world_path.read_text(encoding="utf-8"))
    rel = tmj_path.relative_to(SHOWCASE_DIR).as_posix()
    maps = [m for m in world["maps"] if m.get("fileName") != rel]
    maps.append({"fileName": rel, "x": 0, "y": 1920, "width": 512, "height": 288})
    world["maps"] = maps
    world_path.write_text(json.dumps(world, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    sheet_path = build_sheet()
    tsj_path = build_tsj()
    tmj_path = build_room()
    register_world(tmj_path)
    print("Generated sheet:", sheet_path)
    print("Generated tsj:", tsj_path)
    print("Generated room:", tmj_path)


