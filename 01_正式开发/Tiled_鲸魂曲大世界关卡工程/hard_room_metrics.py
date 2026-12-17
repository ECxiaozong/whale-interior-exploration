#!/usr/bin/env python3
"""《鲸魂曲》关卡防蠢与反「派大星单洞房」16 项硬指标检测引擎 (hard_room_metrics.py)。

四大硬指标域：
A. 反「派大星他家」多层多舱结构：最大无遮挡空坑上限、纵向复式叠层率、横向分栏节律、内生实心骨架/多舱室、整幕多舱配额；
B. 反「无意义空穴」：墙内封闭气泡、脆岩后无回报盲洞、DarkPocket 空壳暗室、深 ≥5 格无锚点死胡同盲肠；
C. 反「弱智伪谜题与烂流程」：门把手贴门白送开关/蜡烛、同层平地直推两步弱智箱、单屏点名重复/机制杂烩、贴地机关悬空/断链死门/出生贴脸杀/出口断路；
D. 反「满屏单一麻将砖与造景穿帮」：45°斜切角/斜撑悬空反弯(ERROR)、吊链未锚入实顶(ERROR)、去重图块≥28种、前景多材质配比与中景呼吸度(18%~70%)。
"""
import json
import math
import re
from collections import Counter, deque
from pathlib import Path

from tiled_object_geometry import (body_geometry, hard_wall_style, map_bindings, properties,
                                  resolve_object, temple_axis_px, temple_realm)

ALLOWED_EXEMPT_TAGS = {
    "G01", "G02", "G03", "G04", "G05", "G08", "G09", "G10", "G11", "G15", "G16",
    "critical_step", "open_area", "thin_edge", "camera_mode", "whitebox",
}


def reviewed_positions(exempts, rule):
    prefix = rule + "["
    return {position for tag in exempts if tag.startswith(prefix)
            for position in tag[len(prefix):-1].split("|")}


def parse_design_exemptions(raw_val) -> tuple[dict[str, str], list[str]]:
    """解析房间属性 design_exemptions='G02:章鱼专属柔肉井禁放单向台; critical_step:刻意防偷鸡高差'。
    返回 (合法豁免表 {tag: reason}, 格式或越权错误列表)。严禁空理由或豁免真 Bug (G06/G07/G12/G13/G14)！
    """
    if raw_val is None or raw_val == "":
        return {}, []
    if not isinstance(raw_val, str):
        return {}, ["design_exemptions 须为字符串（格式 '指标代号:不少于4字的具体设计理由'）"]
    exempts, errs = {}, []
    parts = [p.strip() for p in re.split(r"[;；\n]+", raw_val) if p.strip()]
    if len(parts) > 4:
        errs.append(f"design_exemptions 单房最多允许豁免 4 项（当前 {len(parts)} 项，禁止滥用豁免掩盖偷懒）")
    for item in parts:
        sep = ":" if ":" in item else ("：" if "：" in item else "")
        if not sep:
            errs.append(f"design_exemptions 条目 '{item}' 缺少冒号与具体设计理由（格式 TAG:中文设计意图）")
            continue
        tag, reason = [s.strip() for s in item.split(sep, 1)]
        # 局部复核只覆盖指定的盲端、开关与门、起落点。同房新增的疑点仍须复查。
        if tag not in ALLOWED_EXEMPT_TAGS and not re.fullmatch(
                r"G08\[\d+,\d+(?:\|\d+,\d+)*\]|(?:critical_step|G09)\[\d+,\d+>\d+,\d+(?:\|\d+,\d+>\d+,\d+)*\]", tag):
            errs.append(f"design_exemptions 不允许豁免 '{tag}'（硬伤错误 G06/G07/G12/G13/G14 严禁豁免；允许项: {sorted(ALLOWED_EXEMPT_TAGS)}）")
            continue
        cjk_chars = re.findall(r"[\u4e00-\u9fff]", reason)
        if len(cjk_chars) < 4:
            errs.append(f"design_exemptions 条目 '{tag}' 的理由过于敷衍（须写明 ≥4 个汉字的具体关卡设计意图）")
            continue
        exempts[tag] = reason
    return exempts, errs

DIRECTIONS = ((1, 0), (-1, 0), (0, 1), (0, -1))
REWARD_KINDS = {"Orange", "SpecialOrange", "Altar", "Spirit", "KeyChest", "橘子", "奇异橘子", "祭坛", "动物灵", "钥匙宝箱", "宝箱"}
TRIGGER_KINDS = {"Plate", "ToggleSwitch", "PurpleCandle", "HeavyAnchor", "GazeEye", "Act2Control", "Act2PhaseLever",
                 "压力板", "交替开关", "鲸脑翻面拉杆", "紫烛", "重锚", "凝视深渊眼"}
TARGET_KINDS = {"Gate", "KeyDoor", "AcidRaft", "ToggleBlock", "Act2Platform", "Act2PhaseBlock", "MirrorBridge", "ShrimpDropPlatform",
                "闸门", "钥匙锁门", "钥匙门", "酸液浮台", "交替方块", "红蓝块", "移动平台", "镜中桥", "虾炮吊台"}
PUZZLE_INTERACT = TRIGGER_KINDS | TARGET_KINDS | {"Act4Pulse", "搏心乐师", "Crate", "Salt", "LoosePlug", "EchoMimic", "骨箱", "盐块", "弹性骨栓", "镜像替身灵"}
HAZARD_KINDS = {"Spike", "鱼骨刺", "尖刺", "ElectricJelly", "发光水母", "RollingUrchin", "滚动海胆", "Act2AcidDrop", "胃酸滴", "GlowSwarm", "荧光飞虫群"}
GROUNDED_KINDS = {"Plate", "压力板", "Altar", "祭坛", "Crate", "骨箱", "Salt", "盐块", "KeyChest", "钥匙宝箱", "宝箱"}


def _load_tsj_meta(bindings: list[tuple[int, Path]]) -> tuple[dict[int, int], dict[int, int], int | None]:
    terrain_map, fluid_map = {0: 0}, {0: 0}
    arch_first = None
    for first, tsj_path in bindings:
        if not tsj_path.is_file():
            continue
        if tsj_path.name == "鲸腔建筑与中景.tsj":
            arch_first = first
        tdoc = json.loads(tsj_path.read_text(encoding="utf-8"))
        for t in tdoc.get("tiles", []):
            pr = properties(t)
            gid = first + int(t["id"])
            if "terrain_kind" in pr:
                terrain_map[gid] = int(pr["terrain_kind"])
            if "fluid_kind" in pr:
                fluid_map[gid] = int(pr["fluid_kind"])
    return terrain_map, fluid_map, arch_first


def _obj_cells(geom: dict, ox: int, oy: int, tw: int, th: int, w: int, h: int) -> set[tuple[int, int]]:
    x, y = geom["x"] + ox, geom["y"] + oy
    l, t = max(0, math.floor(x / tw)), max(0, math.floor(y / th))
    if (x < 0 and x + geom["width"] <= 0) or (y < 0 and y + geom["height"] <= 0):
        return set()
    r = min(w, max(l + 1, math.ceil((x + geom["width"]) / tw)))
    b = min(h, max(t + 1, math.ceil((y + geom["height"]) / th)))
    return {(i, j) for j in range(t, b) for i in range(l, r)}


def mirror_axis(props, entities):
    """返回重力翻面的像素轴。普通镜面水不改变重力。"""
    if temple_realm(props) == "lower":
        return 0  # 整间倒挂，所有台阶按向上的重力检查。
    raw = int(props.get("mirror_y", -1))
    if raw < 0 or not (props.get("brain_mirror") or any(_flip_lever(e) for e in entities)):
        return None
    return raw * 16 if 0 < raw <= 40 else raw


def _flip_lever(e):
    return (e["kind"] in ("ToggleSwitch", "交替开关", "鲸脑翻面拉杆")
            and e["props"].get("lever_mode") == "mirror_flip")


def _indicator(e):
    return e["kind"] in ("PurpleCandle", "紫烛") and e["props"].get("indicator_only") is True


def _mirror_geometry(axis, entities, phys, w, h):
    """单向翻面候选边与双面桥台。只证明几何可能性，箱子、机关时序由实走验证。"""
    links, bridges = {}, set()
    if axis is None:
        return links, bridges
    ceilings = list(_ceiling_edges(phys, w))
    for e in entities:
        if e["kind"] not in ("MirrorBridge", "镜中桥"):
            continue
        # 只用初始瞬间的两面，不能把移动平台的整段行程当成实墙。
        gm = e["geom"]
        center = gm["y"] + gm["h"] / 2
        for y in (center, 2 * axis - center):
            rect = dict(x=gm["x"], y=y - gm["h"] / 2, width=gm["w"], height=gm["h"])
            bridges.update(_obj_cells(rect, 0, 0, 16, 16, w, h))
    for e in entities:
        if not _flip_lever(e):
            continue
        gm = e["geom"]
        x, y = gm["x"] + gm["w"]/2, gm["y"] + gm["h"]/2
        sign = 1 if y <= axis else -1
        if sign < 0:
            edge = max((b for l, r, b in ceilings if l < x < r and axis < b <= gm["y"] + gm["h"] + 2), default=None)
            if edge is not None:
                y = edge + gm["h"]/2
        # Lever.can_interact 的水平容差 18 px，脚底距拉杆中心 8±6 px。
        for col in range(max(0, math.floor((x-18)/16)), min(w, math.ceil((x+18)/16))):
            feet = y + sign * 8
            row = math.floor((feet - sign * 8) / 16)
            support = row + sign
            if not (0 <= row < h and 0 <= support < h):
                continue
            if not phys[support*w+col] and (col, support) not in bridges:
                continue
            if abs((support + (sign < 0))*16 - feet) > 6:
                continue
            target = math.floor((2*axis - (row + 0.5)*16)/16)
            links.setdefault((col, row), set()).add((col, target))
    return links, bridges


def _neighbors(cell, links):
    x, y = cell
    for dx, dy in DIRECTIONS:
        yield x + dx, y + dy
    if links:
        yield from sorted(links.get(cell, ()))


def _flood(seeds, passable: set[tuple[int, int]], links=None) -> set[tuple[int, int]]:
    seen = set(seeds) & passable
    q = deque(seen)
    while q:
        for nb in _neighbors(q.popleft(), links):
            if nb in passable and nb not in seen:
                seen.add(nb)
                q.append(nb)
    return seen


def _components(cells: set[tuple[int, int]]) -> list[set[tuple[int, int]]]:
    rem = set(cells)
    out = []
    while rem:
        c = _flood([next(iter(rem))], rem)
        rem -= c
        out.append(c)
    return out


def _largest_empty_rect(blocked: set[tuple[int, int]], w: int, h: int) -> tuple[int, tuple[int, int, int, int]]:
    """最大直方图算法求最大无遮挡纯空矩形 (area, (x, y, bw, bh))，专抓派大星大肚腩圆洞！"""
    heights = [0] * w
    best_area = 0
    best_box = (0, 0, 0, 0)
    for y in range(h):
        for x in range(w):
            heights[x] = 0 if (x, y) in blocked else (heights[x] + 1)
        stack = []
        for x in range(w + 1):
            cur = heights[x] if x < w else 0
            start = x
            while stack and stack[-1][1] > cur:
                sx, sh = stack.pop()
                bw = x - sx
                if bw >= 11 and sh >= 7 and bw * sh > best_area:
                    best_area = bw * sh
                    best_box = (sx, y - sh + 1, bw, sh)
                start = sx
            stack.append((start, cur))
    return best_area, best_box


def _check_trim_and_chains(layers: dict, phys_grid: list[int], w: int, h: int, arch_first: int | None) -> list[str]:
    """G13 & G14: 100% 零容忍几何穿帮硬错误（45°斜切角/拱角/平台斜撑悬空反弯，吊链断头未接实顶）。"""
    if arch_first is None:
        return []
    errors = []

    def is_solid(cx: int, cy: int) -> bool:
        return 0 <= cx < w and 0 <= cy < h and phys_grid[cy * w + cx] in (1, 2, 3, 4, 6, 7)

    def is_deck(cx: int, cy: int) -> bool:
        return 0 <= cx < w and 0 <= cy < h and phys_grid[cy * w + cx] in (1, 2, 3, 4, 5, 6, 7, 8)

    if "前景修饰" in layers:
        tdata = layers["前景修饰"].get("data", [])
        for idx, raw in enumerate(tdata):
            gid = int(raw) & 0x0FFFFFFF
            if gid < arch_first or gid >= arch_first + 400:
                continue
            tid = gid - arch_first
            gx, gy = tid % 20, (tid // 20) % 10
            x, y = idx % w, idx // w
            if (gx, gy) in ((0, 7), (4, 7)) and not (is_solid(x, y - 1) and is_solid(x - 1, y)):
                errors.append(f"前景修饰穿帮 ({x},{y})：左上 45° 斜切/石拱角必须同时贴紧上方与左侧实心墙")
            elif (gx, gy) in ((1, 7), (5, 7)) and not (is_solid(x, y - 1) and is_solid(x + 1, y)):
                errors.append(f"前景修饰穿帮 ({x},{y})：右上 45° 斜切/石拱角必须同时贴紧上方与右侧实心墙")
            elif (gx, gy) == (2, 7) and not (is_solid(x, y + 1) and is_solid(x - 1, y)):
                errors.append(f"前景修饰穿帮 ({x},{y})：左下 45° 斜坡角必须同时贴紧下方与左侧实心墙")
            elif (gx, gy) == (3, 7) and not (is_solid(x, y + 1) and is_solid(x + 1, y)):
                errors.append(f"前景修饰穿帮 ({x},{y})：右下 45° 斜坡角必须同时贴紧下方与右侧实心墙")
            elif (gx, gy) == (6, 7) and not (is_deck(x, y - 1) and is_solid(x - 1, y)):
                errors.append(f"前景修饰穿帮 ({x},{y})：左向平台斜撑上方须有平台/实梁且左侧须贴实墙（严禁半空浮木架）")
            elif (gx, gy) == (7, 7) and not (is_deck(x, y - 1) and is_solid(x + 1, y)):
                errors.append(f"前景修饰穿帮 ({x},{y})：右向平台斜撑上方须有平台/实梁且右侧须贴实墙（严禁半空浮木架）")
            elif (gx, gy) in ((8, 7), (9, 9)) and not is_solid(x, y - 1):
                errors.append(f"前景修饰穿帮 ({x},{y})：钟乳刺/垂苔正上方须为实心洞顶")
            elif (gx, gy) in ((9, 7), (8, 9)) and not is_solid(x, y + 1):
                errors.append(f"前景修饰穿帮 ({x},{y})：石笋/藤壶正下方须为实心地面")

    for lname in ("中景背景墙", "前景修饰"):
        if lname not in layers:
            continue
        ldata = layers[lname].get("data", [])
        chain_cells = set()
        for idx, raw in enumerate(ldata):
            gid = int(raw) & 0x0FFFFFFF
            if arch_first <= gid < arch_first + 400:
                tid = gid - arch_first
                if (tid % 20, (tid // 20) % 10) in ((6, 8), (7, 8)):
                    chain_cells.add((idx % w, idx // w))
        for cx, cy in sorted(chain_cells):
            if (cx, cy - 1) not in chain_cells and cy > 0 and not is_solid(cx, cy - 1):
                errors.append(f"{lname}吊链穿帮 ({cx},{cy})：铁链/椎骨索最顶格正上方 ({cx},{cy-1}) 不是实心洞顶")
    return errors


def _phase_tank(comp, fluids, entities):
    """仅识别 jelly_phase_niche.gd 实际驱动的封闭水母显示龛。"""
    if len(comp) != 4 or any(fluids.get(cell) != 1 for cell in comp):
        return False
    notes = [e for e in entities if e["kind"] == "DesignNote"]
    phases = {e["props"].get("jelly_phase") for e in notes}
    lamps = {e["props"].get("countdown_index") for e in notes if e["cells"] & comp}
    if not {0, 1} <= phases or not {0, 1, 2, 3} <= lamps:
        return False
    for e in entities:
        channel = e["props"].get("jelly_niche_channel")
        if channel and e["kind"] == "ElectricJelly" and e["cells"] & comp:
            return any(b["kind"] == "ToggleBlock" and b["props"].get("channel") == channel
                       for b in entities)
    return False


def _remote_chamber(comp, entities, reachable):
    """只认可隔墙控制且有实际响应端的机构。单个箱子、拉杆或备注不能证明房间有用。"""
    inside = [e for e in entities if e["cells"] & comp]
    outside = [e for e in entities if e["cells"] & reachable]

    def channels(group, kinds):
        return {e["props"]["channel"] for e in group if e["kind"] in kinds and e["props"].get("channel")}

    switches = channels(outside, {"ToggleSwitch", "交替开关"})
    if any(e["kind"] in ("Crate", "骨箱") for e in inside):
        if (channels(inside, {"ToggleBlock", "交替方块", "红蓝块"}) & switches and
                channels(inside, {"Plate", "压力板"}) & channels(
                    [e for e in outside if e["props"].get("requires_plates")], {"Gate", "闸门"})):
            return True
    if any(e["kind"] in ("Act3WindJelly", "风道机关水母") for e in inside):
        signals = channels([e for e in inside if e["props"].get("jelly_sensor")], {"ToggleSwitch", "交替开关"})
        fans = [e for e in inside if not e["props"].get("visual_only")]
        gates = [e for e in outside if e["props"].get("jelly_signal")]
        if (channels(fans, {"Act3LungFan", "肺腔生物风扇"}) & switches and
                signals and signals <= channels(gates, {"Act3SlowGate", "缓归移动机关"})):
            return True
    return False


def _wind_panel(chambers, entities, reachable):
    """风之祭坛由外侧拨杆遥控。仅识别完整转子阵列及同组四叶镂空，普通封洞仍报错。"""
    def markers(area, role, field):
        return {e["props"].get(field) for e in entities if e["kind"] == "DesignNote"
                and e["props"].get("abc_role") == role and e["cells"] & area}
    levers = markers(reachable, "lever", "abc_id")
    if levers != set("ABCDE") or not any(
            e["kind"] in ("Gate", "闸门") and e["cells"] & reachable for e in entities):
        return set()
    panel = next((c for c in chambers if markers(c, "rotor", "abc_id") == levers
                  and markers(c, "fan", "index") == set(range(1, 10))), None)
    if not panel:
        return set()
    artwork = set(panel)
    # 四片三角叶围绕同一格中心旋转对称。缺一片就交由 G06 复查。
    blade = {(x, y) for x in range(3) for y in range(3-x)}
    parts = {frozenset(c) for c in chambers if len(c) == len(blade)}
    for part in parts:
        left, top = min(part)
        if {(x-left, y-top) for x, y in part} != blade:
            continue
        cx, cy = left, top+3
        shape = part
        for _ in range(3):
            shape = frozenset((cx-(y-cy), cy+(x-cx)) for x, y in shape)
            if shape not in parts:
                break
        else:
            for _ in range(4):
                artwork.update(shape)
                shape = frozenset((cx-(y-cy), cy+(x-cx)) for x, y in shape)
    # 控制列和转盘之间仅一格宽的竖向灯槽，两侧均有实岩隔断。
    left = min(x for x, y in panel)
    levers_x = max(x for e in entities if e["props"].get("abc_role") == "lever"
                   for x, y in e["cells"] & reachable)
    for part in parts:
        if len({x for x, y in part}) == 1 and levers_x+1 < min(part)[0] < left-1:
            artwork.update(part)
    return artwork


def _carved_spout(comp, smooth, entities):
    """鲸眼砖雕上方的倒三角刻槽，两侧必须有对称的光滑硬壁包边。"""
    if len(comp) != 4 or not any(e["kind"] in ("GazeEye", "凝视深渊眼") and not e["props"].get("channel")
                                 for e in entities):
        return False
    x, y = min(comp)
    if comp != {(x, y), (x+1, y), (x+2, y), (x+1, y+1)}:
        return False
    return all((x+1+side*(2-row), y+row) in smooth for side in (-1, 1) for row in range(3))


def _dark_passages(rects):
    """多个相接的暗区可组成折线暗道。只合并有重叠或共边的区段。"""
    pending = list(rects)
    while pending:
        passage = set(pending.pop())
        while True:
            border = passage | {p for cell in passage for p in _neighbors(cell, None)}
            index = next((i for i, rect in enumerate(pending) if rect & border), None)
            if index is None:
                break
            passage.update(pending.pop(index))
        yield passage


def _check_anti_patrick_and_cavities(
    w: int, h: int, phys: list[int], fluids: dict, props: dict,
    spawns: set, doors: set, rewards: set, puzzles: set, dark_rects: list[set], gate_cells: set, entities=(), reviewed_ends=()
) -> list[str]:
    warns = []
    solid_wall = {(i % w, i // w) for i, k in enumerate(phys) if k in (1, 3, 4, 6, 7)}
    brittle = {(i % w, i // w) for i, k in enumerate(phys) if k == 2}
    oneway = {(i % w, i // w) for i, k in enumerate(phys) if k in (5, 8)}
    all_cells = {(x, y) for y in range(h) for x in range(w)}
    open_all = all_cells - solid_wall
    open_pre_break = open_all - brittle - gate_cells

    axis = mirror_axis(props, entities)
    links, bridges = _mirror_geometry(axis, entities, phys, w, h)
    indicators = {cell for e in entities if _indicator(e) and e["props"].get("sync_key") for cell in e["cells"]}
    # G06: 墙内封闭死腔 (即使打碎所有脆岩与开闸门，仍和任何出生点/出口不连通的墙内气泡 >= 2 格)
    entry_seeds = (spawns | doors) & open_all
    if entry_seeds:
        reachable_max = _flood(entry_seeds, open_all, links)
        chambers = _components(open_all - reachable_max)
        artwork = _wind_panel(chambers, entities, reachable_max) if props.get("abc_zone") == "C" else set()
        smooth = {(i % w, i // w) for i, material in enumerate(phys) if material == 7}
        for comp in chambers:
            if len(comp) < 2 or comp <= indicators or _phase_tank(comp, fluids, entities):
                continue
            display = comp <= artwork or _carved_spout(comp, smooth, entities)
            if comp & rewards or not (display or _remote_chamber(comp, entities, reachable_max)):
                warns.append(f"[空穴硬指标 G06] 墙内存在无法进入的封闭死腔 {min(comp)}（共 {len(comp)} 格，必须填实为厚岩）")

    # G07a: 脆岩背后的独立支腔必须有出口/收集品/机关
    if brittle and entry_seeds:
        base_reach = _flood(entry_seeds & open_pre_break, open_pre_break, links)
        for comp in _components((open_all - brittle) - base_reach):
            if len(comp) >= 2 and not (comp & (doors | spawns | rewards | puzzles)):
                warns.append(f"[空穴硬指标 G07] 脆岩后方支腔 {min(comp)} 为无意义空穴（打碎后无出口、无收集品、无机关）")

    # G07b: DarkPocket 必须覆盖或紧邻回报/出口/机关
    meaningful = doors | spawns | rewards | puzzles
    for dcells in _dark_passages(dark_rects):
        near = {
            (x + dx, y + dy) for x, y in dcells
            for dy in range(-2, 3) for dx in range(-2, 3)
        }
        if not (near & meaningful):
            warns.append(f"[空穴硬指标 G07] DarkPocket 暗区 {min(dcells)} 为空壳盲洞（内部无奇异橘子/红橘子/捷径/机关）")

    # G08: 深盲肠无意义死胡同 (从出生↔出口/机关/跳台活跃动线分叉出去、含可站立地面且深入 >=5 格却无任何回报/机关的死胡同盲肠)
    def gravity(row):
        return -1 if axis is not None and (row + 0.5)*16 > axis else 1

    supports = solid_wall | oneway | bridges
    standable = {(x, y) for x, y in open_all if (x, y + gravity(y)) in supports}
    # 风道本身是河豚的通路，隔墙远控的壁画和拨杆是玩家会主动接近的目标。
    routes = {cell for e in entities for cell in e["cells"]
              if (e["kind"] in ("Act3LungFan", "肺腔生物风扇") and not e["props"].get("visual_only"))
              or (props.get("abc_zone") and e["kind"] == "DesignNote"
                  and e["props"].get("abc_role") in ("lever", "mural"))}
    key_nodes = list((routes | meaningful | oneway | bridges | brittle | set(fluids.keys())) & open_all)
    active_route = set(key_nodes)
    for kx, ky in key_nodes:
        step = gravity(ky)
        for yy in range(ky, h if step > 0 else -1, step):
            if (kx, yy) not in open_all or gravity(yy) != step:
                break
            active_route.add((kx, yy))
    # 用从入口出发到所有关键锚点的最短路构成房间活跃主干网
    # 每个入口单独走。多源同时扩散只算到最近入口，会把连接两扇门的走廊当作死路。
    root_seeds = (spawns & open_all) or (doors & open_all) or key_nodes[:1]
    for start in root_seeds:
        parent = {start: None}
        q = deque([start])
        while q:
            u = q.popleft()
            for nb in _neighbors(u, links):
                if nb in open_all and nb not in parent:
                    parent[nb] = u
                    q.append(nb)
        for target in key_nodes:
            cur = target
            while cur is not None and cur in parent:
                active_route.add(cur)
                cur = parent[cur]
    if active_route:
        dist = {c: 0 for c in active_route}
        q = deque(active_route)
        while q:
            cx, cy = q.popleft()
            for dx, dy in DIRECTIONS:
                nb = (cx + dx, cy + dy)
                if nb in open_all and nb not in dist:
                    dist[nb] = dist[(cx, cy)] + 1
                    q.append(nb)
        far_void = {c for c, d in dist.items() if d >= 4}
        for comp in _components(far_void):
            dead_floors = comp & standable
            if dead_floors and len(comp) >= 6 and max(dist[c] for c in dead_floors) >= 5:
                deepest = max(dead_floors, key=lambda c: (dist[c], c))
                if f"{deepest[0]},{deepest[1]}" in reviewed_ends:
                    continue
                warns.append(f"[空穴硬指标 G08] 发现无意义死胡同空穴 {deepest}（偏离主干动线深达 {dist[deepest]} 格、共 {len(comp)} 格却无任何出口/机关/奖励）")

    # Domain A: 反「派大星他家」多层多舱硬指标（豁免显式声明的 boss / sanctuary 释放大厅与超窄纯竖井）
    rtype = str(props.get("room_type", props.get("room_archetype", ""))).lower()
    if rtype in ("boss", "sanctuary", "释放厅") or props.get("visual_theme") == "frutiger_aero":
        return warns

    # G01: 最大无遮挡纯空大肚腩上限 (不允许 >= 12x7 且面积 >= 96 格无实墙/无跳台/无水面的大空洞)
    visual_splitters = solid_wall | brittle | oneway | bridges | gate_cells | set(fluids.keys())
    # 交替平台有实体图像和相位轮廓，但不能视作永久实墙参与连通性检查。
    visual_splitters.update(cell for e in entities if e["kind"] in ("ToggleBlock", "交替方块", "红蓝块")
                            for cell in e["cells"])
    # 真正分割画面的风带、石刻和转盘是场景主体。纯备注和全屏雾层不算。
    visual_splitters.update(cell for e in entities for cell in e["cells"]
                            if (e["kind"] in ("Act3LungFan", "肺腔生物风扇") and not e["props"].get("visual_only"))
                            or (props.get("abc_zone") and e["kind"] == "DesignNote"
                                and e["props"].get("abc_role") in ("mural", "rotor", "fan")))
    max_area, (bx, by, bw, bh) = _largest_empty_rect(visual_splitters, w, h)
    if max_area >= 96:
        warns.append(f"[反派大星硬指标 G01] 房间中央存在 {bw}×{bh}={max_area} 格无分层大空洞 @({bx},{by})（上限 <96 格，须用复式实心隔层、垂岩柱或分层跳台切分）")

    # G02: 纵向复式叠层率 (有效列中拥有 >=2 层上下分隔空气层的列占比 >= 35%，且实心岩叠层 >= 16%)
    deck_cols, solid_deck_cols, total_cols = 0, 0, max(1, w - 4)
    for x in range(2, w - 2):
        segs_all, in_a = 0, False
        segs_sol, in_s = 0, False
        for y in range(1, h - 1):
            a_all = (x, y) not in (solid_wall | brittle | oneway)
            a_sol = (x, y) not in (solid_wall | brittle)
            if a_all and not in_a:
                segs_all += 1
            if a_sol and not in_s:
                segs_sol += 1
            in_a, in_s = a_all, a_sol
        if segs_all >= 2:
            deck_cols += 1
        if segs_sol >= 2:
            solid_deck_cols += 1
    if deck_cols / total_cols < 0.35 or solid_deck_cols / total_cols < 0.16:
        warns.append(f"[反派大星硬指标 G02] 纵向复式叠层不足（叠层列 {deck_cols/total_cols:.1%}，实岩隔层列 {solid_deck_cols/total_cols:.1%}，分别至少需 35% 和 16%）")

    # G03: 横向分栏节律 (有效行中被实墙/脆岩切成 >=2 段的行占比 >= 42% 且行均栏数 >= 1.65)
    row_bays = []
    for y in range(2, h - 2):
        segs, in_a = 0, False
        for x in range(1, w - 1):
            is_a = (x, y) not in (solid_wall | brittle)
            if is_a and not in_a:
                segs += 1
            in_a = is_a
        if segs > 0:
            row_bays.append(segs)
    multi_bay = sum(1 for s in row_bays if s >= 2) / max(1, len(row_bays))
    avg_bay = sum(row_bays) / max(1, len(row_bays))
    if multi_bay < 0.42 or avg_bay < 1.65:
        warns.append(f"[反派大星硬指标 G03] 横向缺乏分栏隔断（多栏行 {multi_bay:.1%}，行均 {avg_bay:.2f} 栏，分别至少需 42% 和 1.65 栏）")

    # G04: 单屏多舱或内生实心骨架 (独立腔室 >=2 或 距外框>=3格的内生实心墙 >=14 格)
    chambers = [c for c in _components(open_pre_break) if len(c) >= 6]
    inner_solid = sum(1 for (sx, sy) in solid_wall if 3 <= sx < w - 3 and 3 <= sy < h - 3)
    if len(chambers) < 2 and inner_solid < 14:
        warns.append(f"[反派大星硬指标 G04] 缺乏多舱穿插与内生岩骨（独立腔室={len(chambers)}, 内生实岩={inner_solid}<14 格，像外框挖单洞）")

    return warns


def _ceiling_edges(phys, width):
    """与 room_grid.gd 的矩形合并顺序一致，跨同材质格缝也能命中支撑面。"""
    grid = list(phys)
    for i, kind in enumerate(grid):
        if not kind:
            continue
        y, x = divmod(i, width)
        w = h = 1
        if kind != 2:
            while x + w < width and grid[i + w] == kind:
                w += 1
            if kind not in (5, 8):
                while grid[i + h * width:i + h * width + w] == [kind] * w:
                    h += 1
        for row in range(i, i + h * width, width):
            grid[row:row + w] = [0] * w
        bottom = y * 16 + {5: 4, 8: 13}.get(kind, h * 16)
        yield x * 16, (x + w) * 16, bottom


def _check_puzzles_and_flow(
    w: int, h: int, phys: list[int], fluids: dict, props: dict,
    entities: list[dict], spawns: set, doors: set, reviewed_links=()
) -> list[str]:
    warns = []
    solid_or_ow = {(i % w, i // w) for i, k in enumerate(phys) if k in (1, 2, 3, 4, 5, 6, 7, 8)}
    solid_wall = {(i % w, i // w) for i, k in enumerate(phys) if k in (1, 3, 4, 6, 7)}
    open_all = {(x, y) for y in range(h) for x in range(w)} - solid_wall
    toggle_cells = set()
    for e in entities:
        if e["kind"] in ("ToggleBlock", "交替方块", "红蓝块", "Act2PhaseBlock", "AcidRaft", "酸液浮台", "Act2Platform"):
            toggle_cells.update(e["cells"])

    axis = mirror_axis(props, entities)
    mirror = axis is not None
    ceilings = list(_ceiling_edges(phys, w)) if mirror else []
    triggers, gates, crates, plates, hazards = [], [], [], [], set()
    grounded_crates, pending_crates = [], []
    target_channels = set()
    puzzle_types = set()

    for e in entities:
        k = e["kind"]
        cx, cy = e["center"]
        ch = str(e["props"].get("channel", ""))
        if k in REWARD_KINDS - GROUNDED_KINDS and not e["cells"]:
            warns.append(f"[流程硬指标 G12] {k}#{e['id']} 回报未覆盖房内格子，请检查对象坐标")
        if k in HAZARD_KINDS:
            hazards.update(e["cells"])
        static_bridge = k in ("MirrorBridge", "镜中桥") and not any(
            e["props"].get(name, 0) for name in ("move_dx", "move_dy"))
        if k in PUZZLE_INTERACT and not _indicator(e) and not static_bridge:
            puzzle_types.add(k)
        if k in TARGET_KINDS and ch:
            target_channels.add(ch)
        if k in ("Gate", "闸门"):
            gates.append(e)
        if k in TRIGGER_KINDS and not _indicator(e):
            triggers.append(e)
        if k in ("Crate", "骨箱"):
            crates.append(e)
        if k in ("Plate", "压力板"):
            plates.append(e)

        # G12a: 贴地实体悬空穿帮检查
        if k in GROUNDED_KINDS:
            gm = e["geom"]
            if not e["cells"]:
                warns.append(f"[流程硬指标 G12] {k}#{e['id']} 贴地机关未覆盖房内格子，检查位置 ({gm['x']:g}, {gm['y']:g}) 与尺寸")
                continue
            inverted = mirror and k not in ("Salt", "盐块") and gm["y"] + gm["h"] / 2 > axis
            xs = {x for x, _ in e["cells"]}
            if inverted:
                # 镜面下方箱子向上落。祭坛、压板和宝箱会按中心线吸附镜面下的实顶。
                if k in ("Crate", "骨箱"):
                    top = min(y for _, y in e["cells"]) - 1
                    supported = any((x, top) in solid_wall or (x, top) in toggle_cells for x in xs)
                else:
                    center_x = gm["x"] + gm["w"] / 2
                    supported = any(left < center_x < right and axis < bottom <= gm["y"] + gm["h"] + 2
                                    for left, right, bottom in ceilings)
                reason = "上方无镜像重力支撑"
            else:
                bot_y = max(y for _, y in e["cells"]) + 1
                supported = (bot_y >= h) or any(
                    (x, bot_y) in solid_or_ow or (x, bot_y) in toggle_cells or (x, bot_y) in fluids or (x, bot_y - 1) in fluids
                    for x in xs
                )
                reason = "底部无实墙/跳台/浮台支撑"
            # 普通骨箱贴着红线放置时可在两侧来回换向，作为可踩踏的动态支点。
            # 只认可完整一格且正贴轴的箱子，其他悬空箱及固定机关仍必须有支撑。
            if mirror and k in ("Crate", "骨箱") and gm["h"] == 16 and gm["w"] == 16:
                if (gm["y"] if inverted else gm["y"] + gm["h"]) == axis:
                    opposite = {(x, y + (-1 if inverted else 1)) for x, y in e["cells"]}
                    supported |= bool(opposite) and opposite <= open_all - solid_or_ow
            if not mirror and k in ("Crate", "骨箱"):
                if supported:
                    grounded_crates.append(gm)
                else:
                    pending_crates.append(e)
            elif not supported:
                warns.append(f"[流程硬指标 G12] 贴地机关悬空穿帮：{k} @({cx},{cy}) {reason}")

    # 普通重力下从已落地的骨箱向上逐层检查。只认物理面接触，不能用图块外框或同格代替。
    while grounded_crates and pending_crates:
        base = grounded_crates.pop()
        for e in pending_crates.copy():
            box = e["geom"]
            if (abs(box["y"] + box["h"] - base["y"]) < 0.01
                    and box["x"] < base["x"] + base["w"] and base["x"] < box["x"] + box["w"]):
                grounded_crates.append(box)
                pending_crates.remove(e)
    for e in pending_crates:
        cx, cy = e["center"]
        warns.append(f"[流程硬指标 G12] 贴地机关悬空穿帮：{e['kind']} @({cx},{cy}) 底部无实墙/跳台/浮台或落地骨箱支撑")

    # G12b: 出生点贴脸杀 (距尖刺/水母/海胆/胃酸 <= 1 格)
    acid_cells = {c for c, fk in fluids.items() if fk == 2}
    lethal = hazards | acid_cells
    for sx, sy in sorted(spawns):
        if any(abs(sx - lx) + abs(sy - ly) <= 1 for lx, ly in lethal):
            warns.append(f"[流程硬指标 G12] 出生点贴脸杀：Spawn @({sx},{sy}) 紧贴尖刺/水母/胃酸 (≤1格)")

    # G12c: 出口与出生点网格断路
    if spawns and doors:
        links, _ = _mirror_geometry(axis, entities, phys, w, h)
        reach = _flood(spawns & open_all, open_all, links)
        for dx, dy in sorted(doors):
            if (dx, dy) in open_all and (dx, dy) not in reach:
                warns.append(f"[流程硬指标 G12] 流程断路：出口格 @({dx},{dy}) 即使破岩开门仍与出生点不连通")

    # G12d & G09: 断链死门 + 门把手贴门白送伪谜题
    has_box_or_echo = any(e["kind"] in ("Crate", "骨箱", "Salt", "盐块", "EchoMimic", "镜像替身灵") for e in entities)
    dark_room = bool(props.get("dark_room", False))
    free_walk = open_all - {c for g in gates for c in g["cells"]} - {(i % w, i // w) for i, k in enumerate(phys) if k == 2}

    multi_plate_ids = set()
    for g in gates:
        gch = str(g["props"].get("channel", ""))
        gid_str = str(g["id"])
        gx, gy = g["center"]
        matched = [
            t for t in triggers
            if (gch and str(t["props"].get("channel", "")) == gch)
            or str(t["props"].get("linked_gate_id", "")) == gid_str
        ]
        if int(g["props"].get("requires_plates", 0)) > 0 and not matched:
            warns.append(f"[流程硬指标 G12] 疑似断链死门：Gate @({gx},{gy}) [channel={gch}] 房内无匹配压板/开关")
        required = int(g["props"].get("requires_plates", 0))
        gate_plates = [t["id"] for t in matched if t["kind"] in ("Plate", "压力板")]
        if required > 1 and len(gate_plates) >= required:
            multi_plate_ids.update(gate_plates)
        for t in matched:
            tx, ty = t["center"]
            if f"{tx},{ty}>{gx},{gy}" in reviewed_links:
                continue
            is_plate = t["kind"] in ("Plate", "压力板")
            needs_weight = is_plate and has_box_or_echo
            if abs(tx - gx) + abs(ty - gy) <= 6 and abs(ty - gy) <= 2 and not dark_room and not needs_weight:
                walk_reach = _flood({(tx, ty)} & free_walk, free_walk)
                if any(abs(gx - wx) + abs(gy - wy) <= 1 for wx, wy in walk_reach):
                    warns.append(f"[伪谜题硬指标 G09] 门把手伪谜题：{t['kind']} @({tx},{ty}) 贴在 Gate @({gx},{gy}) 旁平地白送 (距离≤6格无高低差/障碍)")

    # G10: 平地直推两步弱智推箱
    for c in crates:
        cx, cy = c["center"]
        for p in plates:
            # 单箱推到一块板并不能解开多板闸门。
            if p["id"] in multi_plate_ids:
                continue
            px, py = p["center"]
            step = -1 if mirror and (py + 0.5) * 16 > axis else 1
            if abs(cy - py) <= 1 and 1 <= abs(cx - px) <= 7:
                x0, x1 = min(cx, px), max(cx, px)
                flat_floor = all((x, py + step) in solid_or_ow and (x, py) in free_walk for x in range(x0, x1 + 1))
                if flat_floor:
                    warns.append(f"[伪谜题硬指标 G10] 平地无脑推箱：Crate @({cx},{cy}) 与 Plate @({px},{py}) 同层平坦直推无断崖/机关变奏")

    # G11: 单屏机制杂烩 或 同频道平地机械点名重复
    if (w, h) == (32, 18) and len(puzzle_types) >= 6:
        warns.append(f"[伪谜题硬指标 G11] 单屏机制大杂烩（塞入 {len(puzzle_types)} 类机关，违反 1 屏 1 核心决策点）")
    by_ch = {}
    for t in triggers:
        ch = str(t["props"].get("channel", ""))
        if ch:
            by_ch.setdefault((t["kind"], ch), []).append(t["center"])
    for (tk, ch), pts in by_ch.items():
        if len(pts) >= 3 and (max(y for _, y in pts) - min(y for _, y in pts)) <= 1:
            warns.append(f"[伪谜题硬指标 G11] 机械重复点名：同频道 {len(pts)} 个 {tk}[{ch}] 排在同一水平线毫无空间层次")

    # G12b: 门闸/交替方块/收集物嵌墙穿帮检测 (允许 <=3.5px 贴地接触，严禁插入实心墙体)
    clip_kinds = {"ToggleBlock", "交替方块", "红蓝块", "Gate", "闸门", "GlassWall", "玻璃墙", "Orange", "橘子", "SpecialOrange", "奇异橘子"}
    for e in entities:
        if e["kind"] not in clip_kinds or "geom" not in e:
            continue
        gm = e["geom"]
        x0, y0 = math.floor((gm["x"] + 3.5) / 16.0), math.floor((gm["y"] + 3.5) / 16.0)
        x1, y1 = math.floor((gm["x"] + gm["w"] - 3.5) / 16.0), math.floor((gm["y"] + gm["h"] - 3.5) / 16.0)
        hits = [(cx, cy) for cy in range(max(0, y0), min(h - 1, y1) + 1)
                for cx in range(max(0, x0), min(w - 1, x1) + 1) if (cx, cy) in solid_wall]
        if hits:
            warns.append(f"[流程硬指标 G12] {e['kind']}#{e['id']} 物理体嵌入实心墙体穿帮 {hits[:3]}（须调整尺寸或移入空腔）")

    return warns


def _check_visual_richness(layers: dict, phys: list[int], arch_first: int | None) -> list[str]:
    warns = []
    used_gids = set()
    for lyr in layers.values():
        if lyr.get("type") == "tilelayer":
            used_gids.update(int(g) & 0x0FFFFFFF for g in lyr.get("data", []) if int(g) & 0x0FFFFFFF)
    if len(used_gids) < 28:
        warns.append(f"[造景硬指标 G15] 房间图块单调：仅使用 {len(used_gids)} 种图块（硬指标 ≥28 种，请运行 dress_room.py 分区精装）")

    # 前景实墙材质分布 (区分 legacy / 有机粗岩 / 古神白石 / 沉船木铁)
    tdata = layers.get("地形墙体", {}).get("data", [])
    style_counts = Counter()
    for idx, k in enumerate(phys):
        if k == 1 and idx < len(tdata):
            style_counts[hard_wall_style(tdata[idx], arch_first)] += 1
    total_hard = sum(style_counts.values())
    if total_hard >= 40:
        top_style, top_n = style_counts.most_common(1)[0]
        if top_n / total_hard > 0.86:
            warns.append(f"[造景硬指标 G15] 前景墙体材质单一：{top_style} 占比 {top_n/total_hard:.0%}>86%（按本幕构图分区，检查主材、辅材和过渡处）")

    air_n = max(1, sum(1 for k in phys if k == 0))
    mid_data = layers.get("中景背景墙", {}).get("data", [])
    mid_n = sum(1 for idx, g in enumerate(mid_data) if (int(g) & 0x0FFFFFFF) and idx < len(phys) and phys[idx] == 0)
    mid_pct = mid_n * 100.0 / air_n
    if mid_pct < 18.0:
        warns.append(f"[造景硬指标 G16] 缺少动物井式中景背景墙：仅覆盖空腔 {mid_pct:.1f}%（硬指标 18%–70%）")
    elif mid_pct > 70.0:
        warns.append(f"[造景硬指标 G16] 中景背景墙糊死过满：覆盖空腔 {mid_pct:.1f}%>70%（须留出镂空肋窗或远景视差呼吸口）")
    return warns


def _filter_exempt_warnings(warns: list[str], exempts: dict[str, str], whitebox: bool = False) -> list[str]:
    active_tags = set(exempts.keys())
    if whitebox or "whitebox" in active_tags:
        active_tags.update({"G15", "G16"})
    if not active_tags:
        return warns
    kept = []
    for w in warns:
        if any(f" {tag}]" in w for tag in active_tags):
            continue
        kept.append(w)
    return kept


def evaluate_hard_metrics(room_path: Path, doc: dict, force_hard: bool = False, whitebox: bool = False) -> dict:
    w, h = doc["width"], doc["height"]
    tw, th = doc["tilewidth"], doc["tileheight"]
    props = properties(doc)
    rid = str(props.get("id", room_path.stem))
    act = props.get("act", 0)
    formal = "正式关卡" in room_path.parts

    bindings = map_bindings(room_path, doc)
    terrain_map, fluid_map, arch_first = _load_tsj_meta(bindings)
    layers = {l["name"]: l for l in doc.get("layers", []) if "name" in l}
    phys = [terrain_map.get(int(g) & 0x0FFFFFFF, 0) for g in layers.get("地形墙体", {}).get("data", [0] * (w * h))]
    fluids = {}
    if "流体与风道" in layers:
        for idx, raw in enumerate(layers["流体与风道"].get("data", [])):
            fk = fluid_map.get(int(raw) & 0x0FFFFFFF, 0)
            if fk:
                fluids[(idx % w, idx // w)] = fk

    ent_layer = layers.get("机关与实体", {"objects": []})
    ox, oy = int(ent_layer.get("offsetx", 0)), int(ent_layer.get("offsety", 0))
    spawns, doors, rewards, puzzles, gate_cells = set(), set(), set(), set(), set()
    dark_rects, parsed_entities = [], []
    door_count = 0

    for inst in ent_layer.get("objects", []):
        obj, eprops, tile = resolve_object(room_path, inst, bindings)
        kind = str(obj.get("type") or obj.get("class") or "")
        geom = body_geometry(obj, tile)
        cells = _obj_cells(geom, ox, oy, tw, th, w, h)
        cx = max(0, min(w - 1, int((geom["x"] + ox + geom["width"] * 0.5) // tw)))
        cy = max(0, min(h - 1, int((geom["y"] + oy + geom["height"] * 0.5) // th)))
        parsed_entities.append({
            "id": inst.get("id", 0), "kind": kind, "props": eprops, "cells": cells, "center": (cx, cy),
            "geom": {"x": geom["x"] + ox, "y": geom["y"] + oy, "w": geom["width"], "h": geom["height"]},
        })
        if kind in ("Spawn", "出生点"):
            spawns.update(cells)
        elif kind in ("ExitDoor", "出口"):
            doors.update(cells)
            door_count += 1
        elif kind in ("DarkPocket", "暗线黑幕区"):
            dark_rects.append(cells)
        else:
            if kind in REWARD_KINDS or (kind == "DesignNote" and props.get("numbered_stomach") and "mirror_shard" in eprops):
                rewards.update(cells)
            if kind in PUZZLE_INTERACT:
                puzzles.update(cells)
            if kind in ("Gate", "闸门"):
                gate_cells.update(cells)

    exempts, ex_errs = parse_design_exemptions(props.get("design_exemptions", ""))
    errors = ex_errs + _check_trim_and_chains(layers, phys, w, h, arch_first)
    warns = []
    warns.extend(_check_anti_patrick_and_cavities(w, h, phys, fluids, props, spawns, doors, rewards, puzzles, dark_rects, gate_cells,
                                             parsed_entities, reviewed_positions(exempts, "G08")))
    warns.extend(_check_puzzles_and_flow(w, h, phys, fluids, props, parsed_entities, spawns, doors,
                                        reviewed_positions(exempts, "G09")))

    # 对精装房、第 3~6 幕正式在建房（非 0 出口初始占位空桩）或 --hard 显式开启视觉与全项硬指标
    is_unbuilt_act36_stub = (formal and act in (3, 4, 5, 6) and door_count == 0 and arch_first is None
                             and rid in ("A3_01", "A4_01", "A5_01", "A6_01"))
    enforce = force_hard or (arch_first is not None) or (formal and act in (3, 4, 5, 6) and not is_unbuilt_act36_stub)
    if enforce and props.get("visual_theme") != "frutiger_aero":
        # ldtk_room.gd / room_grid.gd: 神殿双材质着色，隐藏旧中景和前景修饰。
        axis = temple_axis_px(props, min((y*16 for (_, y), fk in fluids.items() if fk == 6), default=-1))
        realm = temple_realm(props)
        if realm:
            # 单界房在 Godot 中也会隐藏普通中景，检查该侧专属墙材。
            side = "表界" if realm == "upper" else "里界"
            first = next((gid for gid, path in bindings if path.stem == "墙面2x2材质_第五幕" + side), None)
            walls = layers["地形墙体"]["data"]
            if first is None or not any(first <= (int(gid) & 0x0FFFFFFF) < first + 200 for gid in walls):
                warns.append(f"[造景硬指标 G15] 单界神殿缺少{side}专属墙材")
        elif axis > 0:
            if axis >= h*16 or not any(phys[:w*(axis//16)]) or not any(phys[w*math.ceil(axis/16):]):
                warns.append("[造景硬指标 G15] 双层神殿须在房间内设置镜轴，且上下两侧均有地形")
        else:
            warns.extend(_check_visual_richness(layers, phys, arch_first))

    warns = _filter_exempt_warnings(warns, exempts, whitebox=whitebox)
    solid_wall = {(i % w, i // w) for i, k in enumerate(phys) if k in (1, 3, 4, 6, 7)}
    brittle = {(i % w, i // w) for i, k in enumerate(phys) if k == 2}
    open_pre = {(x, y) for y in range(h) for x in range(w)} - solid_wall - brittle - gate_cells
    chambers = len([c for c in _components(open_pre) if len(c) >= 6])
    return {"axis": mirror_axis(props, parsed_entities), "errors": errors, "warnings": warns, "exemptions": exempts, "enforce": enforce, "chambers": chambers,
            "act": act, "formal": formal, "is_stub": is_unbuilt_act36_stub}
