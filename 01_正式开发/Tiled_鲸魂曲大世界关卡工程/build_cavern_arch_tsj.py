#!/usr/bin/env python3
"""生成 Tiled 图集 tilesets/鲸腔建筑与中景.tsj（含 2 套 47-tile 自动接边地形笔刷 + 异质单向台 + 中景后壁 + 45° 洞角修饰）。"""
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT_TSJ = HERE / "tilesets/鲸腔建筑与中景.tsj"

OFFSETS = ((0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1))
# Tiled mixed wangid 顺序: 上, 右上, 右, 右下, 下, 左下, 左, 左上 (与 build_tiled_world 一致)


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


def prop(name: str, val):
    t = "bool" if isinstance(val, bool) else ("int" if isinstance(val, int) else "string")
    return {"name": name, "type": t, "value": val}


def mask_to_wangid(mask: int) -> list[int]:
    return [1 if (mask & (1 << k)) else 0 for k in range(8)]


def main():
    tiles = []
    wang_org = []
    wang_tmp = []
    place_to_mask = {PLACES[i]: SHAPES[i] for i in range(47)}

    for gy in range(10):
        for gx in range(20):
            tid = gy * 20 + gx
            p = [prop("arch_tile", tid)]
            if gy < 5 and gx < 10:
                cls = "有机粗骨岩"
                p += [prop("terrain_kind", 1), prop("arch_style", 1),
                      prop("说明", "巨鲸天然钙化粗骨与裂隙岩壁（硬骨物理，自动混刷 4 种无缝内岩消除重复）")]
                if (gx, gy) in place_to_mask:
                    wang_org.append({"tileid": tid, "wangid": mask_to_wangid(place_to_mask[(gx, gy)])})
            elif gy < 5 and gx >= 10:
                cls = "古神白石砖"
                p += [prop("terrain_kind", 1), prop("arch_style", 2),
                      prop("说明", "远古神殿精切青白石砖与符文雕石（硬骨物理，局部点缀门框、基座与祭坛）")]
                loc = (gx - 10, gy)
                if loc in place_to_mask:
                    wang_tmp.append({"tileid": tid, "wangid": mask_to_wangid(place_to_mask[loc])})
            elif gy == 5 and gx < 10:
                cls = "沉船木铁实梁" if gx not in (6, 7, 8) else "古神浮雕门楣"
                p += [prop("terrain_kind", 1), prop("arch_style", 3),
                      prop("说明", "沉船朽木横竖实梁、铆钉铁包桩与古神浮雕过梁（硬骨物理）")]
            elif gy == 6 and gx < 10:
                names = ("沉船木单向台", "沉船木单向台", "沉船木单向台",
                         "鲸肋骨单向桥", "鲸肋骨单向桥", "鲸肋骨单向桥",
                         "锈铁格栅单向台", "锈铁格栅单向台", "锈铁格栅单向台", "白石浮雕单向台")
                cls = names[gx]
                p += [prop("terrain_kind", 5), prop("arch_style", 10 + gx),
                      prop("说明", f"{cls}（上沿 4px 单向站立碰撞，可从下方跳穿）")]
            elif gy >= 7 and gx < 10:
                cls = "洞角斜切与结构修饰"
                p += [prop("arch_decor", True),
                      prop("说明", "45° 洞顶/墙角斜切块、木铁斜撑、神殿沟槽柱、吊链与矮墙垛顶（放前景修饰或中景背景墙）")]
            else:
                cls = "室内中景后壁"
                p += [prop("arch_midground", True),
                      prop("说明", "动物井式低对比中景后壁：深渊粗岩、古神暗砖壁龛、镂空鲸肋窗格、沉船木舱壁与抖动残边")]
            tiles.append({"id": tid, "type": cls, "class": cls, "properties": p})

    doc = {
        "version": "1.10",
        "tiledversion": "1.12.2",
        "type": "tileset",
        "name": "鲸腔建筑与中景",
        "tilewidth": 16,
        "tileheight": 16,
        "spacing": 0,
        "margin": 0,
        "tilecount": 200,
        "columns": 20,
        "image": "../assets/cavern_arch_midground_sheet.png",
        "imagewidth": 320,
        "imageheight": 160,
        "tiles": tiles,
        "wangsets": [
            {
                "name": "有机粗骨岩（70%自然腔体）",
                "type": "mixed",
                "tile": 21,
                "colors": [{"color": "#7c9c82", "name": "有机粗骨岩", "probability": 1, "tile": 21}],
                "wangtiles": wang_org,
            },
            {
                "name": "古神白石砖（20%遗迹点缀）",
                "type": "mixed",
                "tile": 31,
                "colors": [{"color": "#9ab8cf", "name": "古神白石砖", "probability": 1, "tile": 31}],
                "wangtiles": wang_tmp,
            },
        ],
    }
    OUT_TSJ.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("WROTE", OUT_TSJ)


if __name__ == "__main__":
    main()
