"""WhaleForge v1 project operations shared by the CLI and project checks."""
import json
import math
import os
import stat
import tempfile
from collections import Counter
from pathlib import Path
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
SIZE = 16
TILES = frozenset(".SH-B")
SOLID = frozenset("SHB")
TYPES = {
    "spawn": (1, 1, {}),
    "exit": (1, 2, {"toRoom": "", "toSpawnId": "", "label": ""}),
    "checkpoint": (1, 2, {"state": "benign"}),
    "spike": (1, 1, {"dir": "up"}),
    "acid": (4, 2, {"risePerSalt": 2, "channel": "A1"}),
    "wind": (4, 3, {"dir": "right", "strength": 1, "active": True, "channel": ""}),
    "bone_box": (1, 1, {}),
    "salt_block": (1, 1, {"channel": ""}),
    "float_platform": (3, 1, {"channel": "A1"}),
    "pressure_plate": (1, 1, {"channel": "G1", "delay": 1.5}),
    "gate": (1, 3, {"channel": "G1", "requireCount": 2}),
    "bone_plug": (1, 2, {"channel": "W1"}),
    "candle": (1, 1, {"lit": False}),
    "teeth": (2, 2, {"period": 2.4, "phase": 0}),
    "mirror_line": (1, 1, {}),
}
TYPES.update({
    "mural": (3, 4, {'pattern': 'orange', 'flag': ''}),
    "water": (5, 3, {}),
    "spirit": (2, 3, {'ability': 'shrimp'}),
    "orange": (1, 1, {}),
    "heavy_anchor": (2, 3, {'channel': '', 'flag': ''}),
    "trapdoor": (3, 1, {'channel': '', 'flag': ''}),
    "valve": (1, 3, {'channel': '', 'flag': ''}),
    "vent": (2, 2, {'channel': '', 'flag': ''}),
    "lever": (1, 2, {'channel': '', 'flag': ''}),
    "moving_platform": (3, 1, {'axis': 'x', 'distance': 3, 'period': 3}),
    "crumble_platform": (3, 1, {}),
    "acid_rain": (2, 5, {'period': 3}),
    "slick": (1, 3, {'hard': False}),
    "fake_wall": (2, 3, {}),
    "mirror_platform": (4, 1, {}),
    "mirror_wall": (1, 3, {}),
    "brain": (3, 3, {}),
    "final_tooth": (2, 4, {}),
    "spirit_echo": (2, 2, {'ability': 'octopus'}),
    "lore": (2, 2, {'text': ''}),
    "whale_head": (3, 2, {}),
})
TYPES["tongue"] = (5, 2, {})
DECOS = frozenset("bg_eye deco_torch deco_candle deco_mushroom deco_vine deco_lamp deco_bone".split())
HANGING = frozenset({"deco_lamp", "deco_vine"})


def read_json(path):
    def invalid_constant(value):
        raise ValueError(f"非法 JSON 数值 {value}")

    return json.loads(Path(path).read_text(encoding="utf-8-sig"), parse_constant=invalid_constant)


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as stream:
            temporary = Path(stream.name)
            json.dump(value, stream, ensure_ascii=False, indent=2, allow_nan=False)
            stream.write("\n")
        if path.exists():
            temporary.chmod(stat.S_IMODE(path.stat().st_mode))
        os.replace(temporary, path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def number(value):
    try:
        return type(value) in (int, float) and math.isfinite(value)
    except OverflowError:
        return False


def identifier(value):
    return isinstance(value, str) and bool(value.strip()) and ":" not in value


def props(item):
    return {**TYPES[item["type"]][2], **item.get("props", {})}


def entity_size(entity):
    w, h, _ = TYPES[entity["type"]]
    return entity.get("w", w), entity.get("h", h)


def deco_size(deco):
    size = deco.get("scale", 1)
    return size, size * (2 if deco.get("auto") and deco["type"] in HANGING else 1)


def bounds(item, size):
    x, y = item["x"], item["y"]
    return x, y, x + size[0], y + size[1]


def within(room, box):
    x, y, right, bottom = box
    return x >= 0 and y >= 0 and right <= room["cols"] and bottom <= room["rows"]


def room_right(room):
    return room["worldX"] + room["cols"]


def room_bottom(room):
    return room["worldY"] + room["rows"]


def rooms_overlap(a, b):
    return (a["worldX"] < room_right(b) and room_right(a) > b["worldX"]
            and a["worldY"] < room_bottom(b) and room_bottom(a) > b["worldY"])


def layout_rooms(rooms):
    positioned = [room for room in rooms if "worldX" in room and "worldY" in room]
    if len(positioned) == len(rooms):
        return rooms
    column_width = max(room["cols"] for room in rooms) + 2
    row_height = max(room["rows"] for room in rooms) + 2
    result = []
    for room in rooms:
        if "worldX" in room and "worldY" in room:
            result.append(room)
            continue
        overview = room.get("overview")
        overview = overview if isinstance(overview, dict) else {}
        x, y = overview.get("x"), overview.get("y")
        right = max(map(room_right, positioned)) if positioned else 0
        placed = {
            **room,
            "worldX": room.get("worldX", math.floor(x * column_width / 328 + .5) if number(x) else right),
            "worldY": room.get("worldY", math.floor(y * row_height / 242 + .5) if number(y) else 0),
        }
        while blockers := [other for other in positioned if rooms_overlap(placed, other)]:
            placed["worldX"] = max(map(room_right, blockers))
        positioned.append(placed)
        result.append(placed)
    return result


def room_tile(rooms, room):
    def at(x, y):
        if 0 <= x < room["cols"] and 0 <= y < room["rows"]:
            return room["terrain"][y][x]
        wx, wy = x + room["worldX"], y + room["worldY"]
        for other in rooms:
            if other["worldX"] <= wx < room_right(other) and other["worldY"] <= wy < room_bottom(other):
                return other["terrain"][wy - other["worldY"]][wx - other["worldX"]]
        return None
    return at


def edge_links(rooms):
    links = []

    def scan(a, b, axis, coordinate, start, end):
        first = room_tile([a], a)
        second = room_tile([b], b)
        first_open = start
        for cell in range(start, end + 1):
            x, y = (coordinate, cell) if axis == "x" else (cell, coordinate)
            if (cell < end
                and first(x - (axis == "x") - a["worldX"], y - (axis == "y") - a["worldY"]) == "."
                and second(x - b["worldX"], y - b["worldY"]) == "."):
                continue
            if cell > first_open:
                links.append({"from": a["id"], "to": b["id"], "axis": axis,
                              "coordinate": coordinate, "start": first_open, "end": cell})
            first_open = cell + 1

    for index, a in enumerate(rooms):
        for b in rooms[index + 1:]:
            top, bottom = max(a["worldY"], b["worldY"]), min(room_bottom(a), room_bottom(b))
            left, right = max(a["worldX"], b["worldX"]), min(room_right(a), room_right(b))
            for first, second in ((a, b), (b, a)):
                if room_right(first) == second["worldX"]:
                    scan(first, second, "x", second["worldX"], top, bottom)
            for first, second in ((a, b), (b, a)):
                if room_bottom(first) == second["worldY"]:
                    scan(first, second, "y", second["worldY"], left, right)
    return links


def structure(project):
    if (
        not isinstance(project, dict) or project.get("format") != "whaleforge"
        or type(project.get("version")) is not int or project["version"] != 1
        or type(project.get("tileSize")) is not int or project["tileSize"] != SIZE
        or not isinstance(project.get("rooms"), list) or not project["rooms"]
    ):
        return ["工程须为非空的 WhaleForge v1（16 像素格）"]
    errors, ids = [], set()
    for room in project["rooms"]:
        if not isinstance(room, dict) or not identifier(room.get("id")):
            errors.append("房间缺少有效 ID")
            continue
        rid = room["id"]
        if rid in ids:
            errors.append(f"房间 ID 重复：{rid}")
        ids.add(rid)
        cols, rows = room.get("cols"), room.get("rows")
        terrain = room.get("terrain")
        if (
            not isinstance(room.get("name"), str) or not room["name"].strip()
            or type(cols) is not int or type(rows) is not int or min(cols, rows) < 1
            or not isinstance(terrain, list) or len(terrain) != rows
            or any(not isinstance(row, str) or len(row) != cols or not set(row) <= TILES for row in terrain)
        ):
            errors.append(f"{rid} 的房名、尺寸或地形网格无效")
        if any(axis in room and type(room[axis]) is not int for axis in ("worldX", "worldY")):
            errors.append(f"{rid} 的世界坐标须为整数格")
        item_ids = set()
        for field, types in (("entities", TYPES), ("decos", DECOS)):
            if not isinstance(room.get(field), list):
                errors.append(f"{rid} 缺少 {field} 数组")
                continue
            for item in room[field]:
                if not isinstance(item, dict) or not identifier(item.get("id")):
                    errors.append(f"{rid}/{field} 含无效 ID")
                    continue
                loc = f'{rid}/{item["id"]}'
                if item["id"] in item_ids:
                    errors.append(f"{loc} ID 重复")
                item_ids.add(item["id"])
                if not isinstance(item.get("type"), str) or item["type"] not in types:
                    errors.append(f"{loc} 类型无效")
                    continue
                size = entity_size(item) if field == "entities" else (item.get("scale", 1),)
                if not all(number(item.get(axis)) for axis in ("x", "y")) or not all(
                    number(dimension) and dimension > 0 for dimension in size
                ):
                    errors.append(f"{loc} 的坐标或尺寸无效")
                if field == "entities":
                    actual = item.get("props", {})
                    if not isinstance(actual, dict):
                        errors.append(f"{loc} 的 props 须为对象")
                    else:
                        errors.extend(entity_prop_errors(item["type"], actual, loc))
                elif item.get("layer", "bg") not in ("bg", "fg") or type(item.get("auto", False)) is not bool:
                    errors.append(f"{loc} 的装饰图层或 auto 标记无效")
    return errors


def entity_prop_errors(kind, actual, loc):
    errors = []
    for key, default in TYPES[kind][2].items():
        if key not in actual:
            continue
        value = actual[key]
        if (number(default) and not number(value)) or (
            not number(default) and not isinstance(value, type(default))
        ):
            errors.append(f"{loc} 的 {key} 类型无效")
    if "dir" in actual and actual["dir"] not in ("up", "down", "left", "right"):
        errors.append(f"{loc} 的方向无效")
    if "channel" in actual and not isinstance(actual["channel"], str):
        errors.append(f"{loc} 的频道须为文本")
    if kind == "gate" and "requireCount" in actual and (
        type(actual["requireCount"]) is not int or actual["requireCount"] < 1
    ):
        errors.append(f"{loc} 的压板数量须为正整数")
    return errors


def validate(project):
    errors = structure(project)
    if errors:
        return errors
    room_index = {room["id"]: room for room in project["rooms"]}
    for rid, room in room_index.items():
        entities = room["entities"]
        if not any(e["type"] == "spawn" for e in entities):
            errors.append(f"{rid} 缺少出生点")
        channels = {}
        for entity in entities:
            channels.setdefault(entity["type"], Counter())[props(entity).get("channel", "")] += 1
        for entity in entities:
            kind, data = entity["type"], props(entity)
            loc = f'{rid}/{entity["id"]}'
            if not within(room, bounds(entity, entity_size(entity))):
                errors.append(f"{loc} 超出房间")
            if kind == "spawn" and within(room, bounds(entity, entity_size(entity))):
                w, h = entity_size(entity)
                xs, ys = int(entity["x"]), int(entity["y"])
                if any(
                    room["terrain"][y][x] in SOLID
                    for y in range(ys, math.ceil(entity["y"] + h))
                    for x in range(xs, math.ceil(entity["x"] + w))
                ):
                    errors.append(f"{loc} 的出生点被墙占用")
            if kind == "exit":
                target = room_index.get(data["toRoom"])
                if not target or not any(
                    e["type"] == "spawn" and e["id"] == data["toSpawnId"]
                    for e in target["entities"]
                ):
                    errors.append(f"{loc} 未连接到有效出生点")
            if kind in ("gate", "bone_plug", "salt_block"):
                channel = data.get("channel", "")
                peer = {"gate": "pressure_plate", "bone_plug": "wind", "salt_block": "acid"}[kind]
                counts = channels.get(peer, {})
                if kind == "gate" and room.get("act"):
                    counts = sum((channels.get(t, Counter()) for t in ("pressure_plate", "acid", "vent", "lever", "valve", "trapdoor", "heavy_anchor", "candle")), Counter())
                # 在早期工程中，未填频道的盐块可落入任一池；单频道房间可直接推断。
                if kind == "salt_block" and not channel and len(counts) == 1:
                    channel = next(iter(counts))
                if not channel or counts.get(channel, 0) < data.get("requireCount", 1):
                    errors.append(f"{loc} 缺少同频道的 {peer}（{channel or '未指定频道'}）")
        for deco in room["decos"]:
            if not within(room, bounds(deco, deco_size(deco))):
                errors.append(f'{rid}/{deco["id"]} 的装饰超出房间')
    return errors


def get_room(project, rid):
    for room in project["rooms"]:
        if room["id"] == rid:
            return room
    raise ValueError(f"找不到房间 {rid}")


def get_entity(room, eid, kind=None):
    for entity in room["entities"]:
        if entity["id"] == eid and (kind is None or entity["type"] == kind):
            return entity
    raise ValueError(f'{room["id"]} 中找不到 {kind or "实体"} {eid}')


def new_entity(room, kind, x, y, w=None, h=None, extra=None):
    default_w, default_h, defaults = TYPES[kind]
    if kind == "mirror_line":
        default_w = room["cols"] - x
    return {
        "id": f"{kind}_{uuid4().hex[:8]}", "type": kind, "x": x, "y": y,
        "w": default_w if w is None else w, "h": default_h if h is None else h,
        "props": {**defaults, **(extra or {})},
    }


def spawn_cell(room, x, y):
    cols, rows, terrain = room["cols"], room["rows"], room["terrain"]
    cells = (
        (abs(cx - x) + abs(cy - y) + (
            0 if cy + 1 < rows and terrain[cy + 1][cx] in "SHB-" else cols + rows
        ), cy, cx)
        for cy, line in enumerate(terrain)
        for cx, tile in enumerate(line) if tile == "."
    )
    best = min(cells, default=None)
    if best is None:
        raise ValueError("没有空地可放出生点")
    _, cy, cx = best
    return cx, cy


def add_room(project, rid, name, cols, rows, border):
    if not identifier(rid) or any(room["id"] == rid for room in project["rooms"]):
        raise ValueError(f"房间 ID 无效或重复：{rid}")
    if not name.strip() or min(cols, rows) < (3 if border != "." else 1):
        raise ValueError("请输入房名，带边框的房间宽和高至少为 3 格")
    terrain = [
        border * cols if y in (0, rows - 1) else border + "." * (cols - 2) + border
        for y in range(rows)
    ] if border != "." else ["." * cols for _ in range(rows)]
    room = {"id": rid, "name": name.strip(), "cols": cols, "rows": rows,
            "terrain": terrain, "entities": [], "decos": []}
    room["entities"].append(new_entity(room, "spawn", *spawn_cell(room, min(2, cols - 1), max(0, rows - 2))))
    project["rooms"].append(room)
    return room


def resize_room(room, cols, rows):
    old = room["terrain"]
    room.update(cols=cols, rows=rows, terrain=[
        (old[y] if y < len(old) else "")[:cols].ljust(cols, ".") for y in range(rows)
    ])
    cropped, removed = [], []
    kept = []
    for entity in room["entities"]:
        box = bounds(entity, entity_size(entity))
        if within(room, box):
            kept.append(entity)
            continue
        if entity["type"] == "spawn":
            x, y = spawn_cell(room, min(max(box[0], 0), cols - 1), min(max(box[1], 0), rows - 1))
            entity.update(x=x, y=y, w=1, h=1)
        else:
            left, top, right, bottom = max(0, box[0]), max(0, box[1]), min(cols, box[2]), min(rows, box[3])
            if left >= right or top >= bottom:
                removed.append(entity["id"])
                continue
            entity.update(x=left, y=top, w=right-left, h=bottom-top)
        cropped.append(entity["id"])
        kept.append(entity)
    room["entities"] = kept
    for deco in room["decos"]:
        if not within(room, bounds(deco, deco_size(deco))):
            removed.append(deco["id"])
    room["decos"] = [item for item in room["decos"] if within(room, bounds(item, deco_size(item)))]
    return {"cropped": cropped, "removed": removed}


def disconnect(project, rid, spawn_id=None):
    changed = []
    for room in project["rooms"]:
        for entity in room["entities"]:
            p = entity.get("props", {})
            if entity["type"] == "exit" and p.get("toRoom") == rid and (
                spawn_id is None or p.get("toSpawnId") == spawn_id
            ):
                p.update(toRoom="", toSpawnId="")
                changed.append({"room": room["id"], "exit": entity["id"]})
    return changed


def inspect_project(project, rid=None):
    errors = validate(project)
    if structure(project):
        return {"valid": False, "errors": errors, "rooms": [], "exits": [], "edgeLinks": []}
    rooms, exits = [], []
    world = layout_rooms(project["rooms"])
    links = edge_links(world)
    for room in world:
        counts = Counter("".join(room["terrain"]))
        if rid in (None, room["id"]):
            rooms.append({
                "id": room["id"], "name": room["name"], "cols": room["cols"], "rows": room["rows"],
                "worldX": room["worldX"], "worldY": room["worldY"],
                "terrain": {name: counts[tile] for tile, name in
                            zip(".SH-B", ("empty", "soft_wall", "hard_wall", "oneway", "breakable"))},
                "entities": dict(Counter(entity["type"] for entity in room["entities"])),
                "decos": dict(Counter(deco["type"] for deco in room["decos"])),
            })
        for entity in room["entities"]:
            if entity["type"] == "exit":
                data = props(entity)
                exits.append({"room": room["id"], "exit": entity["id"],
                              "toRoom": data["toRoom"], "toSpawnId": data["toSpawnId"]})
    if rid is not None and not rooms:
        raise ValueError(f"找不到房间 {rid}")
    pending, seen = [project["rooms"][0]["id"]], set()
    while pending:
        room = pending.pop()
        if room in seen:
            continue
        seen.add(room)
        pending.extend(edge["toRoom"] for edge in exits if edge["room"] == room and edge["toRoom"])
        pending.extend(link["to"] if link["from"] == room else link["from"]
                       for link in links if room in (link["from"], link["to"]))
    return {"valid": not errors, "errors": errors, "rooms": rooms, "exits": exits,
            "edgeLinks": [link for link in links if rid is None or rid in (link["from"], link["to"])],
            "unreachableRooms": [room["id"] for room in project["rooms"] if room["id"] not in seen]}
