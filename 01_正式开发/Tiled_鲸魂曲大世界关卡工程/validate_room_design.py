#!/usr/bin/env python3
"""静态检查 Tiled 房间、目录或世界。--strict 将设计警告也计为失败。"""
import argparse
import json
import math
import re
from collections import Counter, deque
from dataclasses import dataclass, field
from pathlib import Path

from hard_room_metrics import evaluate_hard_metrics, parse_design_exemptions, reviewed_positions
from tiled_object_geometry import properties as obj_props, terrain_tint, body_geometry, map_bindings, resolve_object

DEFAULT_WORLD = Path(__file__).resolve().parent / "正式关卡/正式大世界.world"
SIZES = {(32, 18), (64, 18), (96, 18), (32, 36), (64, 36)}
REWARDS = {"Orange", "SpecialOrange", "ExitDoor", "Altar", "DecorProp", "橘子", "奇异橘子", "出口", "祭坛", "装饰与补充物"}
DIRECTIONS = ((1, 0), (-1, 0), (0, 1), (0, -1))


@dataclass
class Report:
    path: Path
    rid: str = ""
    area: str = ""
    pixels: tuple = ()
    act: int = 0
    chambers: int = 1
    formal_active_act36: bool = False
    errors: list = field(default_factory=list)
    candle_sources: set = field(default_factory=set)
    candle_indicators: set = field(default_factory=set)
    warnings: list = field(default_factory=list)


def read_json(path):
    with path.open(encoding="utf-8") as stream:
        data = json.load(stream)
    if not isinstance(data, dict):
        raise ValueError("顶层必须是 JSON 对象")
    return data


def tile_cells(layer, width, height):
    if (layer.get("type"), layer.get("width"), layer.get("height")) != ("tilelayer", width, height):
        raise ValueError(f"{layer['name']} 图层类型或尺寸错误")
    data = layer.get("data")
    if not isinstance(data, list) or len(data) != width * height:
        raise ValueError(f"{layer['name']} 图块数量错误")
    if any(type(v) is not int or not 0 <= v <= 0xffffffff for v in data):
        raise ValueError(f"{layer['name']} 含有非法 GID")
    return {(i % width, i // width) for i, v in enumerate(data) if v & 0x1fffffff}


def thin_edges(solid, width, height, shadows=frozenset()):
    # 忽略四角；少量出口和局部薄壁不构成整边薄框。
    edges = {
        "上": [(x, 0, 0, 1) for x in range(1, width - 1)],
        "下": [(x, height - 1, 0, -1) for x in range(1, width - 1)],
        "左": [(0, y, 1, 0) for y in range(1, height - 1)],
        "右": [(width - 1, y, -1, 0) for y in range(1, height - 1)],
    }
    def thin(x, y, dx, dy):
        def cell(depth):
            return x + dx * depth, y + dy * depth
        if cell(0) not in solid or cell(1) in solid:
            return False
        # 边界暗道允许 1–2 格净宽，内侧须有连续两格岩体隔开主厅。
        if cell(1) in shadows and any(cell(d) in solid and cell(d+1) in solid for d in (2, 3)):
            return False
        return True

    return [name for name, samples in edges.items() if samples and
            sum(thin(*sample) for sample in samples) >= 0.75 * len(samples)]


def gravity_steps(solid, width, height, doors, axis):
    """镜轴两侧分别按自身重力检查，返回原地图坐标。空中无法跨越致死红线。"""
    for lip, base in critical_steps(solid, width, height, doors):
        if axis is None or base[1] * 16 <= axis:
            yield lip, base
    if axis is None:
        return

    def reflect(point):
        return point[0], height - 1 - point[1]

    for lip, base in critical_steps(set(map(reflect, solid)), width, height, set(map(reflect, doors))):
        if (height - base[1]) * 16 >= axis:
            yield reflect(lip), reflect(base)


def critical_steps(solid, width, height, doors):
    """从台沿向外看至七格间隙，只比较可直接抵达的台面或坑的对岸。坐标为支撑格。"""
    def landable(x, y):
        return (0 < x < width - 1 and 1 < y < height and (x, y) in solid
                and (x, y - 1) not in solid and (x, y - 1) not in doors)

    hits = set()
    for x, y in sorted(solid):
        if not landable(x, y):
            continue
        # 一格矮道的过梁以及出口触发区的顶沿不是攀升标尺。
        if (x, y + 1) in doors or ((x, y + 1) not in solid and (x, y + 2) in solid):
            continue
        for step in (-1, 1):
            lowest = height + 1
            for distance in range(1, 9):
                nx = x + step * distance
                if not 0 < nx < width - 1 or (nx, y - 1) in solid or (nx, y) in solid:
                    break
                floor = next((row for row in range(y + 1, height) if (nx, row) in solid), height)
                if any((nx, row) in doors for row in range(y - 1, floor)):
                    break
                # 第一列给出崖脚；跨沟时只看比沟底高的第一个落脚点。
                if distance == 1 or floor < lowest:
                    if floor - y in (3, 6, 8) and landable(nx, floor):
                        hits.add(((x, y), (nx, floor)))
                    if distance > 1:
                        break
                lowest = min(lowest, floor)
    return sorted(hits)


def flood(seeds, allowed, limit=None):
    seen = set(seeds) & allowed
    queue = deque((cell, 0) for cell in seen)
    while queue:
        (x, y), depth = queue.popleft()
        if depth == limit:
            continue
        for dx, dy in DIRECTIONS:
            cell = x + dx, y + dy
            if cell in allowed and cell not in seen:
                seen.add(cell)
                queue.append((cell, depth + 1))
    return seen


def components(cells):
    remaining = set(cells)
    while remaining:
        component = flood([next(iter(remaining))], remaining)
        remaining -= component
        yield component


def empty_secrets(fake, air, rewards, spawns):
    # 移除假墙入口后，与出生区分开的连通空腔即为墙后区域。
    passages = air - fake
    pockets = list(components(passages))
    main = [p for p in pockets if p & spawns]
    if not main and pockets:
        main = [max(pockets, key=len)]
    for wall in components(fake):
        near = flood(wall, passages | (wall & air), limit=4)
        if near & rewards:
            continue
        if any(p not in main and p & near and p & rewards for p in pockets):
            continue
        yield min(wall)


def object_cells(obj, layer, tw, th):
    x = obj["x"] + layer.get("offsetx", 0)
    y = obj["y"] + layer.get("offsety", 0)
    w, h = obj["width"], obj["height"]
    left, top = math.floor(x / tw), math.floor(y / th)
    right = max(left + 1, math.ceil((x + w) / tw))
    bottom = max(top + 1, math.ceil((y + h) / th))
    return {(i, j) for j in range(top, bottom) for i in range(left, right)}


def check_branch_parts(layer, atlas, folder, first, report):
    """独立部件可移动、复用，位置和动画保持原生像素。"""
    def error(message):
        report.errors.append(f'场景层 {layer["name"]} {message}')
    tiles = atlas.get("tiles")
    if (not isinstance(tiles,list) or not tiles or "image" in atlas
            or layer.get("draworder") != "index" or not layer.get("objects")
            or obj_props(layer).get("lung_forest") not in ("maple","fork","silver","tide","airway")):
        return error("肺林图片集合需要有效部件、对象顺序和林冠标记")
    parts = {}
    for tile in tiles:
        if not isinstance(tile, dict):
            return error("部件定义无效")
        image = tile.get("image")
        key = tile.get("id")
        if (type(key) != int or key < 0 or key in parts or not isinstance(image,str)
                or Path(image).name != image or not image.endswith(".png") or not (folder / image).is_file()):
            return error("部件编号重复或素材路径无效")
        import struct
        with (folder / image).open("rb") as f:
            header = f.read(24)
        size = tile.get("imagewidth"),tile.get("imageheight")
        if (len(header) != 24 or header[:8] != bytes.fromhex("89504e470d0a1a0a")
                or struct.unpack(">II",header[16:]) != size):
            return error(f"部件尺寸与原图不符 {image}")
        parts[key] = size
    for tile in tiles:
        frames = tile.get("animation", [])
        if not isinstance(frames, list):
            return error("动画帧必须为列表")
        if tile.get("type", tile.get("class")) == "LungSac":
            attrs = obj_props(tile)
            w, h = parts[tile["id"]]
            x, y = attrs.get("light_x", w//2), attrs.get("light_y", h//2)
            if (len(frames) < 4 or type(x) != int or type(y) != int
                    or not 0 <= x < w or not 0 <= y < h):
                return error("肺泡至少四帧，灯位须位于部件内")
        for frame in frames:
            if (not isinstance(frame, dict) or type(frame.get("tileid")) != int
                    or parts.get(frame.get("tileid")) != parts[tile["id"]]
                    or type(frame.get("duration")) != int or frame["duration"] <= 0):
                return error("肺泡帧尺寸或时长无效")
    for o in layer["objects"]:
        if (type(o.get("gid")) != int or parts.get(o["gid"]-first) != (o.get("width"),o.get("height"))
                or o.get("rotation",0) or any(type(o.get(k)) != int for k in ("x","y"))):
            return error(f'对象 {o.get("id")} 需要原始尺寸、整数坐标和有效部件')


def inspect_room(doc, report, force_hard=False, whitebox=False):
    w, h, tw, th = (doc[k] for k in ("width", "height", "tilewidth", "tileheight"))
    if any(type(v) is not int or v <= 0 for v in (w, h, tw, th)):
        raise ValueError("房间或瓦片尺寸无效")
    report.pixels = w * tw, h * th
    props = {v["name"]: v["value"] for v in doc.get("properties", [])}
    exempts, ex_errs = parse_design_exemptions(props.get("design_exemptions", ""))
    if not report.path.is_file():
        report.errors.extend(ex_errs)
    rid = props.get("id")
    if isinstance(rid, str) and rid.strip():
        report.rid = rid
    else:
        report.errors.append("房间 id 为空或类型错误")
    shader = props.get("shader_id")
    if type(shader) is not int or not 1 <= shader <= 8:
        report.errors.append("shader_id 须为 1–8 的整数")
    # 蝶翼圣龛采用原稿格数，其他房间沿用标准尺寸。
    if (w, h) not in SIZES and not (rid == "A3_14" and (w, h) == (39, 23)):
        report.errors.append(f"房型尺寸 {w}×{h} 不合规")
    single = (w, h) == (32, 18)
    mode = props.get("camera_mode", "auto")
    if mode not in ("auto", "lock", "follow", "snap"):
        report.errors.append(f"未知 camera_mode {mode}")
    elif mode != "auto" and ((single and mode != "lock") or (not single and mode == "lock")) and "camera_mode" not in exempts:
        report.warnings.append(f"镜头 {mode}，此房建议使用 {'lock' if single else 'snap 或 follow'}")

    refs = doc.get("tilesets")
    if not refs:
        report.errors.append("缺少瓦片集引用")
    formal = "正式关卡" in report.path.parts
    sources = {ref["source"] for ref in (refs or [])}
    has_arch_set = "../../tilesets/鲸腔建筑与中景.tsj" in sources
    if formal:
        if "backgroundcolor" in doc:
            report.errors.append("正式地图应省略 backgroundcolor")
        tint = terrain_tint(props)
        terrain = next((layer for layer in doc["layers"] if layer["name"] == "地形墙体"), {})
        legacy_palette = has_arch_set and props.get("act") not in (2, 3) and "tintcolor" not in terrain
        if tint and terrain.get("tintcolor") != tint and not legacy_palette:
            report.errors.append(f"地形墙体的 tintcolor 应为 {tint}")
    scenery = set()
    for layer in doc["layers"]:
        if layer.get("class") != "Scenery":
            continue
        matches = [s for s in sources if re.fullmatch(r"\.\./\.\./tilesets/[\w-]+/[\w-]+\.scenery\.tsj", s)
                   and Path(s).name == layer["name"] + ".scenery.tsj"]
        if len(matches) == 1 and layer.get("type") == "objectgroup":
            source = matches[0]
            scenery.add(source)
            atlas_path = report.path.parent / source
            if atlas_path.is_file():
                first = next(r.get("firstgid",0) for r in refs if r["source"] == source)
                check_branch_parts(layer, read_json(atlas_path), atlas_path.parent, first, report)
        elif len(matches) != 1 or layer.get("type") != "tilelayer" or len(layer.get("data", [])) != w*h:
            report.errors.append(f'场景层 {layer["name"]} 应与同名图集一一对应且覆盖全房')
        else:
            source = matches[0]
            scenery.add(source)
            atlas_path = report.path.parent / source
            if not atlas_path.is_file():
                continue  # Report missing files with the other tileset errors below.
            atlas = json.loads(atlas_path.read_text(encoding="utf-8"))
            image = atlas.get("image", "")
            first = next(r.get("firstgid", 0) for r in refs if r["source"] == source)
            if (not image or Path(image).name != image or not (atlas_path.parent / image).is_file()
                    or atlas.get("tilewidth") != 16 or atlas.get("tileheight") != 16
                    or not first or not atlas.get("columns") or not atlas.get("tilecount")):
                report.errors.append(f'场景图集尺寸、贴图或编号无效 {source}')
                continue
            # Tiled 也把带类型的静帧写进 tiles。肺泡只标记光源，不占动画序列。
            tiles = atlas.get("tiles", [])
            animated = [t for t in tiles if t.get("type") != "LungSac" or "animation" in t]
            starts = {tile["id"] for tile in animated}
            sacs = [t.get("id") for t in tiles if t.get("type") == "LungSac"]
            if sacs and (not obj_props(layer).get("lung_forest") or len(sacs) != len(set(sacs))
                         or any(type(i) is not int or not 64*len(animated) <= i < atlas["tilecount"] for i in sacs)
                         or any(t.get("type") == "LungSac" for t in animated)):
                report.errors.append(f'肺泡光源须标记在肺林的独立静态图格上 {source}')
            if starts != set(range(0, 64*len(animated), 64)) or any(
                    [(frame.get("tileid"), frame.get("duration")) for frame in tile.get("animation", [])]
                    != [(tile["id"] + index, 80) for index in range(64)] for tile in animated):
                report.errors.append(f'场景动画须为连续的 64 帧，每帧 80 毫秒 {source}')
            for raw in layer["data"]:
                if not raw:
                    continue
                local = (int(raw) & 0x0fffffff) - first
                if not 0 <= local < atlas["tilecount"] or (local < len(animated)*64 and local not in starts):
                    report.errors.append(f'场景层 {layer["name"]} 引用了错误的图块或动画中间帧 {raw}')
                    break
    if formal and refs:
        extras = {"../../tilesets/双向瓣膜.tsj", "../../tilesets/常用机关.tsj", "../../tilesets/鲸腔建筑与中景.tsj"}
        if props.get("act") == 5:
            extras.update(f"../../tilesets/{name}.tsj" for name in (
                "墙面2x2材质_第五幕表界", "墙面2x2材质_第五幕里界", "第五幕双界单向平台", "第五幕双界机关"))
        if len(sources - scenery - extras) != 8:
            report.errors.append("正式关卡须引用八套基础瓦片集")
    for ref in refs or []:
        source = ref["source"]
        if (formal and source not in scenery and not re.fullmatch(r"\.\./\.\./tilesets/[^/\\]+\.tsj", source)
                or Path(source).is_absolute() or not (report.path.parent / source).is_file()):
            report.errors.append(f"瓦片集路径无效 {source}")

    layers = {layer["name"]: layer for layer in doc["layers"]}
    solid = tile_cells(layers["地形墙体"], w, h)
    air = {(x, y) for y in range(h) for x in range(w)} - solid
    ratio = len(air) / (w * h)
    report.area = f"{len(air)}/{w*h} 格，开放 {ratio:.2%}"
    open_sky = props.get("visual_theme") == "frutiger_aero"
    if "open_area" not in exempts:
        if open_sky:
            if ratio < 0.60:
                report.warnings.append("开放天空面积低于 60%")
        else:
            # 单屏大厅可用 room_type=hall/boss 标记；多屏默认采用大厅范围。
            standard = single and props.get("room_type") not in ("hall", "boss", "大厅", "Boss")
            upper = 0.40 if standard else 0.60
            if standard and ratio > 0.55:
                report.warnings.append("开放面积超过 55%，疑似空方盒")
            elif not 0.25 <= ratio <= upper:
                report.warnings.append(f"开放面积超出建议范围 25%–{upper:.0%}")
    shadows = set()
    entities = layers["机关与实体"]
    rewards, doors, spawns = set(), set(), set()
    spawn_ids, door_sigs = Counter(), Counter()
    bindings = map_bindings(report.path, doc)
    for instance in entities["objects"]:
        obj, op, tile = resolve_object(report.path, instance, bindings)
        kind = obj.get("type") or obj.get("class")
        geom = body_geometry(obj, tile)
        cells = object_cells(geom, entities, tw, th)
        if kind in ("PurpleCandle", "紫烛"):
            key = op.get("sync_key")
            if op.get("indicator_only") is True:
                if not isinstance(key, str) or not key.strip():
                    report.errors.append(f"只读紫烛 #{instance.get('id')} 缺少 sync_key")
                else:
                    report.candle_indicators.add(key)
            elif key:
                report.candle_sources.add(key)
        if kind in REWARDS:
            rewards.update(cells)
        if kind in ("ExitDoor", "出口"):
            doors.update(cells)
            sig = (int(round(geom["x"])), int(round(geom["y"])), int(round(geom["width"])), int(round(geom["height"])),
                   str(op.get("direction", "")), str(op.get("target_room", "")))
            door_sigs[sig] += 1
        if kind in ("Spawn", "出生点"):
            spawns.update(cells)
            sid = str(op.get("spawn_id", "")).strip()
            if sid:
                spawn_ids[sid] += 1
        if kind in ("DarkPocket", "暗线黑幕区"):
            shadows.update(cells)
    for (dx, dy, _dw, _dh, ddir, dtarget), cnt in sorted(door_sigs.items()):
        if cnt > 1:
            report.errors.append(f"重复堆叠的出口 ExitDoor ({ddir} -> {dtarget}) @({dx},{dy})（共 {cnt} 份重叠，请清理冗余对象）")
    for sid, cnt in sorted(spawn_ids.items()):
        if cnt > 1:
            report.errors.append(f"重复的出生点 spawn_id '{sid}'（共 {cnt} 处重复，请保持唯一）")
    if not open_sky and "thin_edge" not in exempts:
        thin = thin_edges(solid, w, h, shadows)
        if thin:
            report.warnings.append(f"{'、'.join(thin)}侧为一格薄框")

    hard = evaluate_hard_metrics(report.path, doc, force_hard=force_hard, whitebox=whitebox) if report.path.is_file() else None
    if "critical_step" not in exempts:
        reviewed = reviewed_positions(exempts, "critical_step")
        for lip, base in gravity_steps(solid, w, h, doors, hard["axis"] if hard else None):
            if f"{base[0]},{base[1]}>{lip[0]},{lip[1]}" in reviewed:
                continue
            report.warnings.append(f"疑似 {abs(base[1]-lip[1])} 格临界台 {base} → {lip}（格坐标）")
    if "伪装假墙" in layers:
        fake = tile_cells(layers["伪装假墙"], w, h)
        for coord in empty_secrets(fake, air, rewards, spawns):
            report.warnings.append(f"K14 假墙 {coord} 附近或墙后缺少回报")

    if hard:
        report.errors.extend(hard["errors"])
        report.act = int(hard["act"]) if isinstance(hard["act"], int) else 0
        report.chambers = hard["chambers"]
        report.formal_active_act36 = bool(hard["formal"] and report.act in (3, 4, 5, 6) and not hard["is_stub"])
        if hard["enforce"]:
            report.warnings.extend(hard["warnings"])


def check_world(path):
    entries = read_json(path)["maps"]
    if not isinstance(entries, list) or not entries:
        raise ValueError("世界没有房间")
    result = []
    for entry in entries:
        room = path.parent / entry["fileName"]
        rect = tuple(entry[k] for k in ("x", "y", "width", "height"))
        if any(type(n) is not int for n in rect) or min(rect[2:]) <= 0:
            raise ValueError(f"{room.name} 的世界坐标或尺寸错误")
        result.append((room.resolve(), rect))
    return result


INPUT_ERRORS = (OSError, ValueError, KeyError, TypeError, AttributeError)


def scan(target, force_hard=False, whitebox=False):
    target = target.resolve()
    worlds = []
    paths = set()
    if target.is_dir():
        worlds = sorted(target.rglob("*.world"))
        paths.update(p.resolve() for p in target.rglob("*.tmj"))
    elif target.suffix == ".world":
        worlds = [target]
    elif target.suffix == ".tmj":
        paths.add(target)
    else:
        return [Report(target, errors=["目标须为 .tmj、.world 或目录"])]
    # 单查某一幕或房间时也读取正式世界作为参照，只展示所选房间。
    selected = None
    formal = next((p for p in target.parents if p.name == "正式关卡"), None)
    if paths and formal and (formal / "正式大世界.world").is_file():
        selected = paths.copy()
        worlds.append(formal / "正式大世界.world")
    reports = {}
    errors = []
    layouts = []
    for world in worlds:
        try:
            entries = check_world(world)
            layouts.append((world, entries))
            paths.update(path for path, _ in entries)
        except INPUT_ERRORS as exc:
            errors.append(Report(world, errors=[f"无法读取世界（{exc}）"]))
    ids = {}
    for path in sorted(paths):
        report = reports[path] = Report(path)
        try:
            inspect_room(read_json(path), report, force_hard=force_hard, whitebox=whitebox)
        except INPUT_ERRORS as exc:
            report.errors.append(f"无法解析房间（{exc}）")
        if report.rid:
            ids.setdefault(report.rid, []).append(report)
    # G05: 整幕多舱借道配额（第 3~6 幕一旦正式房间数 >= 3，全幕须有 >= 35% 房间含 >= 2 个独立空气腔室）
    by_act = {}
    for r in reports.values():
        if r.formal_active_act36:
            by_act.setdefault(r.act, []).append(r)
    for act_no, act_reports in by_act.items():
        if len(act_reports) >= 3:
            multi = sum(1 for r in act_reports if r.chambers >= 2)
            if multi / len(act_reports) < 0.35:
                msg = f"[反派大星整幕硬指标 G05] 第 {act_no} 幕 {len(act_reports)} 间房中仅 {multi} 间含多舱穿插（<35%，须设计跨屏借道上层廊或悬念预览舱）"
                for r in act_reports:
                    if r.chambers < 2:
                        r.warnings.append(msg)
    for rid, group in ids.items():
        if len(group) > 1:
            for report in group:
                report.errors.append(f"房间 id 重复 {rid}")
    for world, entries in layouts:
        sources = {key for path, _ in entries for key in reports[path].candle_sources}
        seen = set()
        for index, (path, (x, y, w, h)) in enumerate(entries):
            report = reports[path]
            for key in sorted(report.candle_indicators - sources):
                report.errors.append(f"{world.name} 只读紫烛 {key} 缺少可点亮的同步源")
            if path in seen:
                report.errors.append(f"{world.name} 重复注册同一房间 id")
            seen.add(path)
            if report.pixels and report.pixels != (w, h):
                report.errors.append(f"{world.name} 登记尺寸与房间不一致")
            for other, (ox, oy, ow, oh) in entries[:index]:
                if x < ox + ow and ox < x + w and y < oy + oh and oy < y + h:
                    report.errors.append(f"{world.name} 与 {other.name} 重叠")
                    if path != other:
                        reports[other].errors.append(f"{world.name} 与 {path.name} 重叠")
    shown = [r for p, r in reports.items() if selected is None or p in selected]
    return errors + shown or [Report(target, errors=["未找到房间"])]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("targets", nargs="*", type=Path, help="房间、目录或 .world（可传多个）")
    parser.add_argument("--strict", action="store_true", help="设计警告也返回非零退出码")
    parser.add_argument("--hard", action="store_true", help="对任意旧幕房间也强制启用全部 16 项反派大星/空穴/伪谜题/造景硬指标")
    parser.add_argument("--whitebox", action="store_true", help="白模结构核销阶段：跳过 G15/G16 视觉精装门禁，仅严查空间几何/伪谜题/穿帮硬伤")
    args = parser.parse_args(argv)
    targets = args.targets or [DEFAULT_WORLD]
    failed = False
    for t in targets:
        for report in scan(t, force_hard=args.hard, whitebox=args.whitebox):
            status = "FAIL" if report.errors else "WARN" if report.warnings else "PASS"
            print(f"[{status}] {report.rid or report.path.name}  {report.area}")
            for issue in report.errors:
                print(f"  错误  {issue}")
            for issue in report.warnings:
                print(f"  警告  {issue}")
            failed |= bool(report.errors or (args.strict and report.warnings))
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
