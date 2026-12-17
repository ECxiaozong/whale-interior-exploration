#!/usr/bin/env python3
"""《鲸魂曲》语义分区房间精装器 (dress_room.py)：消除 Agent 手算 GID 错误与满屏单一麻将砖。

核心保证：
1. 100% 物理零改动：严格校验改造前后每一格的 terrain_kind (硬骨/脆岩/软肉/黏液/单向台/光滑壁) 完全一致；
2. 按幕分区和房间配方选材。已有精装默认保留，--rebuild 明确按配方重铺；
3. 自动生成《动物井》式室内中景后壁 (z=-2, 占空腔 18%~70%)：自动带 Bayer 像素抖动残边、镂空肋骨/花砖透气窗，并自动向上搜寻真实实心洞顶悬挂铁链/骨链；
4. 零穿帮 45° 洞角与斜撑修饰 (z=1)：严格校验上下左右邻格实墙支撑，杜绝任何悬空木架、反弯石拱或遮挡 3 格门洞。

用法：
  python3 .agents/skills/metroidvania-level-design/scripts/dress_room.py A3_02 --auto
  python3 .agents/skills/metroidvania-level-design/scripts/dress_room.py A2_01 --recipe recipe.json
"""
import argparse
from copy import deepcopy
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from inspect_rooms import find_repo_root, props_dict, resolve_targets

TILED_ROOT = str(find_repo_root() / "01_正式开发/Tiled_鲸魂曲大世界关卡工程")
if TILED_ROOT not in sys.path:
    sys.path.append(TILED_ROOT)
from tiled_object_geometry import map_bindings, temple_axis_px, temple_realm, terrain_tint

OFFSETS = ((0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1))
ORG_INNER = ((1, 1), (7, 4), (8, 4), (9, 4))
TMP_INNER = ((11, 1), (17, 4), (18, 4), (19, 4))
ARCH_REL = "../../tilesets/鲸腔建筑与中景.tsj"


def canonical(mask: int) -> int:
    for k in (1, 3, 5, 7):
        if not (mask & (1 << (k - 1)) and mask & (1 << ((k + 1) % 8))):
            mask &= ~(1 << k)
    return mask


def build_47_lookup() -> dict[int, tuple[int, int]]:
    places = [(x, y) for y in range(3) for x in range(3)]
    places += [(x, y) for y in range(5) for x in range(10) if (x, y) not in places]
    sq = {(x, y) for x in range(3) for y in range(3)}
    nine = [canonical(sum(1 << k for k, (dx, dy) in enumerate(OFFSETS) if (x + dx, y + dy) in sq))
            for y in range(3) for x in range(3)]
    shapes = nine + [0] + sorted(set(map(canonical, range(256))) - set(nine) - {0})
    return {shapes[i]: places[i] for i in range(47)}


MASK_XY = build_47_lookup()


def ensure_arch_firstgid(doc: dict, tmj_path: Path) -> int:
    for ref in doc.get("tilesets", []):
        if Path(ref.get("source", "")).name == "鲸腔建筑与中景.tsj":
            return int(ref["firstgid"])
    max_end = 1
    for ref in doc.get("tilesets", []):
        first = int(ref.get("firstgid", 1))
        tsj = (tmj_path.parent / ref["source"]).resolve()
        cnt = 256
        if tsj.is_file():
            tdoc = json.loads(tsj.read_text(encoding="utf-8"))
            if tdoc.get("tiles"):
                cnt = max(int(t["id"]) for t in tdoc["tiles"]) + 1
            else:
                cnt = int(tdoc.get("tilecount", 256))
        max_end = max(max_end, first + cnt)
    arch_first = max(801, ((max_end + 99) // 100) * 100 + 1)
    arch_tsj = tmj_path.parent / ARCH_REL
    if not arch_tsj.is_file():
        arch_tsj = find_repo_root() / "01_正式开发/Tiled_鲸魂曲大世界关卡工程/tilesets/鲸腔建筑与中景.tsj"
    rel = Path(os.path.relpath(arch_tsj, tmj_path.parent)).as_posix()
    doc.setdefault("tilesets", []).append({"firstgid": arch_first, "source": rel})
    return arch_first


def decode_physics_grid(doc: dict, tmj_path: Path, membranes=None) -> list[int]:
    kind_map = {0: 0}
    for ref in doc.get("tilesets", []):
        first = int(ref.get("firstgid", 1))
        tsj = (tmj_path.parent / ref["source"]).resolve()
        if not tsj.is_file():
            continue
        tdoc = json.loads(tsj.read_text(encoding="utf-8"))
        for t in tdoc.get("tiles", []):
            pr = props_dict(t)
            if membranes is not None and pr.get("drop_through") is True:
                membranes.add(first + int(t["id"]))
            if "terrain_kind" in pr:
                kind_map[first + int(t["id"])] = int(pr["terrain_kind"])
    terrain = next(l for l in doc["layers"] if l["name"] == "地形墙体")
    return [kind_map.get(int(g) & 0x0FFFFFFF, 0) for g in terrain["data"]]


def extract_anchors(doc: dict, tmj_path: Path) -> dict:
    """提取门洞、祭坛、闸门、脆岩与竖井位置，供 --auto 自动推导古神遗迹区与沉船木铁区。"""
    w, h = doc["width"], doc["height"]
    doors, shrines, mechs, thresholds = [], [], [], []
    occupied = set()
    act = props_dict(doc).get("act")
    for lyr in doc.get("layers", []):
        if lyr.get("type") != "objectgroup":
            continue
        for o in lyr.get("objects", []):
            base = {}
            if o.get("template") and (tmj_path.parent / o["template"]).is_file():
                base = json.loads((tmj_path.parent / o["template"]).read_text(encoding="utf-8")).get("object", {})
            m = base | o
            kind = o.get("type") or o.get("class") or base.get("type") or base.get("class") or ""
            gx = max(0, min(w - 1, int((m.get("x", 0) + m.get("width", 16) * 0.5) // 16)))
            gy = max(0, min(h - 1, int((m.get("y", 0) + (-0.5 if m.get("gid") else 0.5) * m.get("height", 16)) // 16)))
            # Tile objects are anchored at the bottom. Keep corner overlays
            # away from pickups, mechanisms and hazard silhouettes.
            if lyr["name"] == "机关与实体" and m.get("gid"):
                occupied.add((gx, gy))
            if kind in ("ExitDoor", "出口"):
                target = (props_dict(base) | props_dict(o)).get("target_room", "")
                if target.startswith(("A1_", "A2_", "A3_")) and int(target[1]) != act:
                    thresholds.append((gx, gy, int(target[1])))
                doors.append((gx, gy, int(m.get("width", 16)) // 16, int(m.get("height", 16)) // 16))
            elif kind in ("Altar", "祭坛", "Spirit", "动物灵", "SpecialOrange", "奇异橘子", "PurpleCandle", "紫烛"):
                shrines.append((gx, gy))
            elif kind in ("Gate", "闸门", "KeyDoor", "钥匙锁门", "HeavyAnchor", "重锚", "Crate", "骨箱"):
                mechs.append((gx, gy))
    return {"occupied": occupied, "thresholds": thresholds, "doors": doors, "shrines": shrines, "mechs": mechs}


def in_rects(x: int, y: int, rects: list) -> bool:
    return any(r[0] <= x < r[0] + r[2] and r[1] <= y < r[1] + r[3] for r in rects)


def act5_mirror_moon_recipe(w: int, h: int, phys: list[int], anchors: dict, mirror_y: int) -> dict:
    """第五幕·鲸脑「镜花水月」专属留白对称配方：自动搜寻上层最开阔净空悬挂 3x3 满月圆洞窗，0% 沉船木，留足呼吸感。"""
    my = mirror_y if 4 <= mirror_y <= h - 4 else h // 2
    # 扫描实境上层 (y=2..my-2) 最宽连续无遮挡净空区，防止满月圆窗被中庭立柱挡住！
    check_y = max(2, my - 4)
    best_x0, best_span, cur_x0 = w // 2 - 4, 0, None
    for cx in range(2, w - 1):
        open_col = (cx < w - 2) and all(phys[ry * w + cx] == 0 for ry in range(max(1, check_y - 1), min(h - 1, check_y + 2)))
        if open_col:
            if cur_x0 is None:
                cur_x0 = cx
        elif cur_x0 is not None:
            if cx - cur_x0 > best_span:
                best_x0, best_span = cur_x0, cx - cur_x0
            cur_x0 = None
    mw_w = min(9, max(7, best_span - 1)) if best_span >= 6 else 9
    mw_x = (best_x0 + (best_span - mw_w) // 2) if best_span >= 6 else (w // 2 - 4)
    mw_y = max(2, my - 6)

    temple_rects = [[w // 3, max(1, my - 3), w // 3 + 2, 6]]
    lacquer_rects = [[2, max(1, my - 2), 6, 4]]
    mid_zones = [
        {"rect": [3, max(2, my - 3), w - 6, 3], "theme": "balustrade"},
        {"rect": [3, min(h - 5, my + 3), w - 6, 3], "theme": "balustrade"},
        {"rect": [mw_x, mw_y, mw_w, 5], "theme": "moon_window"},
        {"rect": [mw_x, min(h - 6, my + 1), mw_w, 4], "theme": "rib_window"},
    ]
    for sx, sy in anchors["shrines"]:
        temple_rects.append([max(0, sx - 3), max(0, sy - 3), 7, 6])
        mid_zones.append({"rect": [max(1, sx - 3), max(1, sy - 3), 6, 4], "theme": "temple"})
    for mx, my_m in anchors["mechs"][:2]:
        lacquer_rects.append([max(0, mx - 2), max(0, my_m - 1), 5, 3])
    return {"temple_rects": temple_rects, "wood_rects": lacquer_rects, "mid_zones": mid_zones}


# 同一份配置供独立工具、Whale CLI 和风格审查使用。保留人工配方优先级。
STYLE_ROOT = Path(__file__).resolve().with_name("styles")
ACTS = json.loads((STYLE_ROOT / "acts.json").read_text(encoding="utf-8"))


def room_recipe(doc, path, phys, anchors):
    meta = props_dict(doc)
    if meta.get("visual_theme") == "frutiger_aero":
        raise ValueError("鲸背隐藏区使用独立造景，不能套用六幕自动配方")
    rid = str(meta.get("id", ""))
    override = STYLE_ROOT / "rooms" / (rid + ".json")
    if rid == path.stem and override.is_file():
        design = json.loads(override.read_text(encoding="utf-8"))
        if design["size"] != [doc["width"], doc["height"]]:
            raise ValueError(f"{rid} 已改变尺寸，请先复核专用配方")
        return design["recipe"]
    return auto_recipe(doc["width"], doc["height"], phys, anchors, int(meta.get("act", 1)), int(meta.get("mirror_y", -1)))


def heart_door_window(w, h, phys, dx, dy):
    """把肋窗的两根内肋嵌在门厅上下实墙之间，遇到深井或单向膜就让开。"""
    if not 2 <= dy < h - 2:
        return None
    for inset in (2, 1, 0):
        left = dx + inset if dx < w // 2 else dx - inset - 3
        if not 0 <= left <= w - 4:
            continue
        if all(phys[y * w + x] in (1, 3, 4, 7) for x in (left + 1, left + 2)
               for y in (dy - 2, dy + 2)) and all(
                phys[y * w + x] == 0 for x in (left + 1, left + 2) for y in range(dy - 1, dy + 2)):
            return {"rect": [left, dy - 1, 4, 3], "theme": "rib_window"}
    return None


def auto_recipe(w: int, h: int, phys: list[int], anchors: dict, act: int = 1, mirror_y: int = -1) -> dict:
    """当未传 recipe.json 时，按幕次与房内锚点自动规划分幕多材质与中景叙事区。"""
    if act == 5:
        return act5_mirror_moon_recipe(w, h, phys, anchors, mirror_y)
    temple_rects, wood_rects, mid_zones = [], [], []
    for sx, sy in anchors["shrines"]:
        temple_rects.append([max(0, sx - 5), max(0, sy - 4), min(w, 11), min(h, 8)])
        if act == 4:
            # 神龛只衬托祭坛本身，留出上方动脉和两侧攀爬面。
            if abs(sx % 32 - 15.5) >= 5:
                mid_zones.append({"rect": [max(1, sx - 2), sy - 3, 5, 5], "theme": "temple"})
            continue
        mid_zones.append({"rect": [max(1, sx - 4), max(1, sy - 4), 9, 5], "theme": "temple"})
    for dx, dy, dw, dh in anchors["doors"]:
        if act == 4:
            if dh == 3 and (window := heart_door_window(w, h, phys, dx, dy)):
                mid_zones.append(window)
        elif dh >= 2 and act != 3:  # 水平门厅：门框上下做古神白石或沉船木框
            is_east = dx >= w // 2
            box = [max(0, dx - (8 if is_east else 0)), max(0, dy - 3), 9, 8]
            (temple_rects if is_east else wood_rects).append(box)
            mid_zones.append({"rect": [max(1, dx - (7 if is_east else -1)), max(1, dy - 2), 7, 5],
                              "theme": "temple" if is_east else "shipwreck"})
    # 脆岩周边自动配沉船木铁加固框
    for idx, k in enumerate(phys):
        if k == 2 and act != 4:
            bx, by = idx % w, idx // w
            wood_rects.append([max(0, bx - 3), max(0, by - 1), 5, 3])
            mid_zones.append({"rect": [max(1, bx - 2), max(1, by - 2), 6, 6], "theme": "shipwreck"})
    # 以每个 32×18 视野为单位排布。门、祭坛和可碎墙仍以实际位置为准。
    profile = ACTS[str(act)]
    for x in range(0, w, 32):
        for y in range(0, h, 18):
            for name, target in (("stone", temple_rects), ("wood", wood_rects)):
                for left, top, width, height in profile[name]:
                    target.append([x + left, y + top, width, height])
            for theme, left, top, width, height in profile["zones"]:
                mid_zones.append({"rect": [x + left, y + top, width, height], "theme": theme})
    # 胃袋过渡到口腔时露出短齿釉，通肺门时提前出现成对的高肋窗。
    # 肺门内侧保留一小段未包石的岩根，避免在地图接缝处突然切换。
    rock_rects = []
    if act == 3:
        # 深岩内收窄肋根，横向长厅逐屏交错，避免四条竖带贯穿多层岩芯。
        for x in range(0, w, 32):
            for y in range(0, h, 18):
                offset = 0 if (x // 32 + y // 18) % 2 else 10
                rock_rects.extend([[x + 4, y + offset, 3, 7], [x + 25, y + 10 - offset, 3, 7]])
    for x, y, neighbor in anchors.get("thresholds", []):
        left = max(0, min(w - 7, x - 3))
        top = max(0, min(h - 10, y - 5))
        if act == 3 and neighbor == 2:
            rock_rects.append([left, top, 7, 10])
            mid_zones.append({"rect": [left, top + 3, 7, 4], "theme": "rock"})
        if act == 2 and neighbor in (1, 3):
            height = 10 if neighbor == 3 else 5
            for offset in (0, 5):
                rect = [left + offset, max(0, min(h - height, y - height // 2)), 2, height]
                temple_rects.append(rect)
                mid_zones.append({"rect": rect, "theme": "rib_window"})
    return {"temple_rects": temple_rects, "rock_rects": rock_rects,
            "wood_rects": wood_rects, "mid_zones": mid_zones}


def dress_tmj(tmj_path: Path, recipe: dict | None = None, *, rebuild=False) -> dict:
    doc = json.loads(tmj_path.read_text(encoding="utf-8"))
    result = dress_document(doc, tmj_path, recipe, rebuild=rebuild)
    if result["status"] == "applied":
        tmj_path.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return result


def scene_mode(doc, path):
    meta = props_dict(doc)
    if meta.get("visual_theme") == "frutiger_aero":
        return "aero"
    water_y = -1
    if meta.get("act") == 5 and int(meta.get("mirror_y", -1)) < 0:
        mirror_gids = set()
        for first, sheet in map_bindings(path, doc):
            if sheet.stem == "流体与风道":
                tiles = json.loads(sheet.read_text(encoding="utf-8"))["tiles"]
                mirror_gids.update(first + t["id"] for t in tiles if props_dict(t).get("fluid_kind") == 6)
        flow = next((l["data"] for l in doc["layers"] if l["name"] == "流体与风道"), [])
        water_y = next((i // doc["width"] * 16 for i, gid in enumerate(flow)
                        if int(gid) & 0x0FFFFFFF in mirror_gids), -1)
    return "temple" if temple_realm(meta) or temple_axis_px(meta, water_y) > 0 else "cavern"


def dress_document(doc: dict, tmj_path: Path, recipe: dict | None = None, *, rebuild=False) -> dict:
    """已铺的视觉层是正式成果。先在副本上计算差异，普通自动精装不能抹掉已有分区。"""
    mode = scene_mode(doc, tmj_path)
    if mode == "aero":
        raise ValueError("鲸背隐藏区使用独立造景，不能套用六幕自动配方")
    if mode == "temple":
        if recipe is not None or rebuild:
            raise ValueError("镜殿由上下界材质和背景生成，普通中景与修饰在实机隐藏，不能用洞腔配方重铺")
        return dict(room=tmj_path.stem, status="temple", message="保留双界专属材质、镜轴及原有图层")

    trial = deepcopy(doc)
    result = _generate(trial, tmj_path, recipe)
    before = {l["name"]: l["data"] for l in doc["layers"] if "data" in l}
    after = {l["name"]: l["data"] for l in trial["layers"] if "data" in l}
    changes = {}
    for name in ("地形墙体", "中景背景墙", "前景修饰"):
        data = after[name]
        old = before.get(name, [0] * len(data))
        changes[name] = sum(x != y for x, y in zip(old, data, strict=True))
    base = next((t["firstgid"] for t in doc["tilesets"]
                 if Path(t["source"]).stem == "鲸腔建筑与中景"), None)
    built = (any(before.get("中景背景墙", [])) or any(before.get("前景修饰", []))
             or (base is not None and any(base <= (int(v) & 0x0FFFFFFF) < base + 400
                                          for v in before["地形墙体"])))
    if built and recipe is None and not rebuild:
        # 允许恢复编辑器的分幕色，保留原图层的透明度、翻转、顺序和手工细节。
        tint = terrain_tint(props_dict(doc))
        wall = next(l for l in doc["layers"] if l["name"] == "地形墙体")
        if tint and wall.get("tintcolor") != tint:
            wall["tintcolor"] = tint
            status = "applied"
        else:
            status = "preserved"
        return dict(room=tmj_path.stem, status=status, rebuild_changes=changes,
                    message="保留已有精装。重铺差异仅供预览，明确替换时使用 --rebuild 或 --recipe")
    status = "applied" if trial != doc else "unchanged"
    doc.update(trial)
    return dict(result, status=status, rebuild_changes=changes)


def _generate(doc: dict, tmj_path: Path, recipe: dict | None) -> dict:
    w, h = doc["width"], doc["height"]
    mprops = props_dict(doc)
    act = int(mprops.get("act", 1))
    row_base = 10 if act == 5 else 0
    arch_first = ensure_arch_firstgid(doc, tmj_path)
    membranes = set()
    phys = decode_physics_grid(doc, tmj_path, membranes)
    anchors = extract_anchors(doc, tmj_path)
    cfg = recipe if recipe is not None else room_recipe(doc, tmj_path, phys, anchors)

    def agid(gx: int, gy: int) -> int:
        return arch_first + (row_base + gy) * 20 + gx

    def is_solid(cx: int, cy: int) -> bool:
        return 0 <= cx < w and 0 <= cy < h and phys[cy * w + cx] in (1, 2, 7)

    temple_rects = cfg.get("temple_rects", [])
    wood_rects = cfg.get("wood_rects", [])

    # 1. 前景硬骨分区 (1=有机粗骨岩, 2=古神白石砖, 3=沉船木铁实梁)，保留脆岩/软肉/黏液/光滑壁原 GID
    old_terrain = next(l for l in doc["layers"] if l["name"] == "地形墙体")
    style = [0] * (w * h)
    fixed = {}
    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if phys[idx] != 1:
                continue
            style[idx] = 1
            if in_rects(x, y, cfg.get("rock_rects", [])):
                continue
            if in_rects(x, y, temple_rects):
                style[idx] = 2
            elif in_rects(x, y, wood_rects) and (not is_solid(x, y - 1) or not is_solid(x, y + 1)):
                style[idx] = 3
                has_l, has_r = is_solid(x - 1, y), is_solid(x + 1, y)
                if not has_l or not has_r:
                    fixed[idx] = (3, 5)
                else:
                    fixed[idx] = (1, 5)

    new_terrain = list(old_terrain["data"])
    # 搜集连续单向台条带并按位置赋予 木栈桥 / 鲸肋骨桥 / 锈铁栈桥
    # 只为刚性台换皮，不能把相邻瓣膜并入同一段。
    rigid = [kind == 5 and (gid & 0x0FFFFFFF) not in membranes for kind, gid in zip(phys, new_terrain)]
    visited_ow = set()
    bridges = []
    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if rigid[idx] and idx not in visited_ow:
                x1 = x
                while x1 + 1 < w and rigid[y * w + x1 + 1]:
                    x1 += 1
                for cx in range(x, x1 + 1):
                    visited_ow.add(y * w + cx)
                span = x1 - x + 1
                kind_b = "wood" if span >= 6 else ("rib" if y < h // 2 else "iron")
                if act in (3, 4) and recipe is None:
                    kind_b = "rib"
                base_gx = {"wood": 0, "rib": 3, "iron": 6}[kind_b]
                for cx in range(x, x1 + 1):
                    off = 0 if cx == x and span > 1 else (2 if cx == x1 and span > 1 else 1)
                    new_terrain[y * w + cx] = agid(base_gx + off, 6)
                bridges.append((x, x1, y, kind_b))

    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if phys[idx] != 1:
                continue
            if idx in fixed:
                new_terrain[idx] = agid(*fixed[idx])
                continue
            st = style[idx]
            mask = 0
            for bit, (dx, dy) in enumerate(OFFSETS):
                nx, ny = x + dx, y + dy
                if nx < 0 or nx >= w or ny < 0 or ny >= h:
                    mask |= 1 << bit
                else:
                    nidx = ny * w + nx
                    if st == 1 and phys[nidx] in (1, 2, 7):
                        mask |= 1 << bit
                    elif st == 2 and style[nidx] == 2:
                        mask |= 1 << bit
            mask = canonical(mask)
            if st == 1:
                gx, gy = ORG_INNER[((x * 73) ^ (y * 151)) & 3] if mask == 255 else MASK_XY[mask]
            else:
                th = (x * 37 + y * 91) % 7
                gx, gy = (TMP_INNER[th - 3] if th >= 4 else TMP_INNER[0]) if mask == 255 else (MASK_XY[mask][0] + 10, MASK_XY[mask][1])
            new_terrain[idx] = agid(gx, gy)

    # 2. 中景背景墙 (z=-2)：分区叙事 + Bayer 像素抖动残边 + 自动搜实心顶挂吊链
    mid = [0] * (w * h)
    def set_mid(x: int, y: int, gx: int, gy: int):
        if 0 <= x < w and 0 <= y < h and phys[y * w + x] == 0:
            mid[y * w + x] = agid(gx, gy)

    for zone in cfg.get("mid_zones", []):
        rx, ry, rw, rh = zone["rect"]
        theme = zone.get("theme", "rock")
        for y in range(max(0, ry), min(h, ry + rh)):
            for x in range(max(0, rx), min(w, rx + rw)):
                if phys[y * w + x] != 0:
                    continue
                on_l = (x == rx) and not is_solid(x - 1, y)
                on_r = (x == rx + rw - 1) and not is_solid(x + 1, y)
                on_t = (y == ry) and not is_solid(x, y - 1)
                on_b = (y == ry + rh - 1) and not is_solid(x, y + 1)
                if theme == "balustrade":
                    if is_solid(x, y + 1):
                        set_mid(x, y, 14 + (x & 3), 5)
                        if y - 1 >= 0 and phys[(y - 1) * w + x] == 0:
                            set_mid(x, y - 1, 4 + (x & 3), 9)
                elif theme == "moon_window":
                    cx0 = rx + (rw - 3) // 2
                    cy0 = ry + max(1, (rh - 3) // 2)
                    if cx0 <= x < cx0 + 3 and cy0 <= y < cy0 + 3:
                        set_mid(x, y, 15 + (x - cx0), 6 + (y - cy0))
                    elif on_l:
                        set_mid(x, y, 16, 9)
                    elif on_r:
                        set_mid(x, y, 17, 9)
                    elif on_t:
                        set_mid(x, y, 14, 9)
                    elif on_b:
                        set_mid(x, y, 15, 9)
                    elif x in (rx + 1, rx + rw - 2) and cy0 <= y < cy0 + 3:
                        set_mid(x, y, 18 + (x & 1), 5 + ((y - cy0) % 3))
                    elif (x + y) % 4 == 0:
                        set_mid(x, y, 14, 7)
                    else:
                        set_mid(x, y, 14 + ((x * 2 + y) & 3), 5)
                elif theme == "rib_window":
                    if on_l:
                        set_mid(x, y, 12, 9)
                    elif on_r:
                        set_mid(x, y, 13, 9)
                    elif on_b:
                        set_mid(x, y, 11, 9)
                    elif (x - rx) % 3 in (1, 2) and (y - ry) < 3:
                        set_mid(x, y, 18 + (x & 1), 5 + ((y - ry) % 3))
                    else:
                        set_mid(x, y, 10 + ((x + y) & 3), 5)
                elif theme == "temple":
                    if on_l:
                        set_mid(x, y, 16, 9)
                    elif on_r:
                        set_mid(x, y, 17, 9)
                    elif on_b:
                        set_mid(x, y, 15, 9)
                    elif on_t:
                        set_mid(x, y, 14, 9)
                    elif (x + y) % 7 == 0:
                        set_mid(x, y, 17, 6)
                    elif x == rx + rw // 2 and y in (ry + 1, ry + 2):
                        set_mid(x, y, 14 if y == ry + 1 else 15, 6)
                    else:
                        set_mid(x, y, 14 + ((x * 2 + y) & 3), 5)
                elif theme == "shipwreck":
                    if on_r:
                        set_mid(x, y, 13, 7)
                    elif x == rx + 1 and y == ry + 1:
                        set_mid(x, y, 14, 7)
                    else:
                        set_mid(x, y, 10 + ((x + y) % 3), 7)
                else:
                    set_mid(x, y, 10 + ((x + y) & 3), 5)

    # 自动为上方 7 格内存在真实实心洞顶的木桥/肋桥悬挂铁链或椎骨索（100% 锚入实顶，绝不悬空断头！）
    for x0, x1, by, kind_b in bridges:
        if kind_b not in ("wood", "rib"):
            continue
        chain_gx = 6 if kind_b == "wood" else 7
        candidates = [x0 + 1, x1 - 1] if (x1 - x0) >= 5 else [(x0 + x1) // 2]
        for cx in candidates:
            ceil_y = next((cy for cy in range(by - 1, max(-1, by - 8), -1)
                           if (cy < by - 1 and phys[cy * w + cx] not in (0, 5)) and
                           all(phys[ky * w + cx] == 0 for ky in range(cy + 1, by))), None)
            if ceil_y is not None and is_solid(cx, ceil_y):
                for cy in range(ceil_y + 1, by):
                    set_mid(cx, cy, chain_gx, 8)

    # 3. 前景修饰 (z=1)：严格校验邻格实心墙支撑，自动装上 45° 洞角斜切块、石拱角与贴墙跳台斜撑
    trim = [0] * (w * h)
    trim_keepout = set(anchors["occupied"])
    for dx, dy, dw, dh in anchors["doors"]:
        for ky in range(max(0, dy - 2), min(h, dy + dh + 2)):
            for kx in range(max(0, dx - 2), min(w, dx + dw + 2)):
                trim_keepout.add((kx, ky))

    def set_trim(x: int, y: int, gx: int, gy: int):
        if 0 <= x < w and 0 <= y < h and phys[y * w + x] == 0 and (x, y) not in trim_keepout:
            trim[y * w + x] = agid(gx, gy)

    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if phys[y * w + x] != 0 or (x, y) in trim_keepout:
                continue
            if is_solid(x, y - 1):
                stone = in_rects(x, y, temple_rects)
                if is_solid(x - 1, y) and not is_solid(x + 1, y):
                    set_trim(x, y, 4 if stone else 0, 7)
                elif is_solid(x + 1, y) and not is_solid(x - 1, y):
                    set_trim(x, y, 5 if stone else 1, 7)
                elif not is_solid(x - 1, y) and not is_solid(x + 1, y) and ((x * 13 + y * 7) % 11 == 0):
                    set_trim(x, y, 8 if (x & 1) else 9, 7 if (x & 1) else 9)

    for x0, x1, by, _ in bridges:
        if act == 4 and recipe is None:
            continue  # 瓣口不装木斜撑，保留井下通道的完整轮廓。
        if by + 1 < h:
            if phys[(by + 1) * w + x0] == 0 and is_solid(x0 - 1, by + 1):
                set_trim(x0, by + 1, 6, 7)
            if phys[(by + 1) * w + x1] == 0 and is_solid(x1 + 1, by + 1):
                set_trim(x1, by + 1, 7, 7)

    # 组装并断言 100% 物理零偏移
    terrain_layer = dict(old_terrain)
    terrain_layer["data"] = new_terrain
    other_layers = [l for l in doc["layers"] if l["name"] not in ("中景背景墙", "地形墙体", "前景修饰")]
    fluids_l = [l for l in other_layers if l["name"] == "流体与风道"]
    rest_l = [l for l in other_layers if l["name"] != "流体与风道"]
    nid = max([int(l.get("id", 1)) for l in [terrain_layer, *other_layers]] + [10])
    existing = {l["name"]: l["id"] for l in doc["layers"] if "id" in l}
    mid_id = existing.get("中景背景墙", nid + 1)
    trim_id = existing.get("前景修饰", max(nid, mid_id) + 1)
    if mid_id == trim_id:
        mid_id = trim_id + 1
    mid_layer = {"id": mid_id, "name": "中景背景墙", "type": "tilelayer",
                 "x": 0, "y": 0, "width": w, "height": h, "opacity": 1, "visible": True, "data": mid}
    trim_layer = {"id": trim_id, "name": "前景修饰", "type": "tilelayer",
                  "x": 0, "y": 0, "width": w, "height": h, "opacity": 1, "visible": True, "data": trim}
    # Tiled 不运行 Godot 的幕着色器。中景、流体和机关保留原图集的对比度。
    if tint := terrain_tint(mprops):
        terrain_layer["tintcolor"] = tint
    doc["layers"] = [mid_layer, terrain_layer, *fluids_l, trim_layer, *rest_l]
    doc["nextlayerid"] = max(int(doc.get("nextlayerid", 4)), max(nid, mid_id, trim_id) + 1)

    new_phys = decode_physics_grid(doc, tmj_path)
    if new_phys != phys:
        raise RuntimeError(f"{tmj_path.name}: 物理碰撞矩阵在精装后发生改变，已拒绝写入！")

    fg_u = {g for g in new_terrain if g} | {g for g in trim if g}
    bg_u = {g for g in mid if g}
    air_n = max(1, sum(1 for k in phys if k == 0))
    bg_pct = sum(1 for g in mid if g) * 100.0 / air_n
    return {"room": tmj_path.stem, "distinct_tiles": len(fg_u | bg_u), "mid_air_pct": round(bg_pct, 1)}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("targets", nargs="+", help="房间号(如 A3_02)、.tmj 路径或目录")
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--recipe", type=Path, help="按指定 JSON 配方重铺")
    mode.add_argument("--auto", action="store_true", help="按幕精装白模，保留已有分区")
    mode.add_argument("--rebuild", action="store_true", help="按当前房间或分幕配方替换已有精装")
    args = ap.parse_args(argv)
    repo = find_repo_root()
    recipe = json.loads(args.recipe.read_text(encoding="utf-8")) if args.recipe else None
    for p in resolve_targets(args.targets, repo):
        res = dress_tmj(p, recipe, rebuild=args.rebuild)
        print(json.dumps(res, ensure_ascii=False))


if __name__ == "__main__":
    main()
