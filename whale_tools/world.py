"""世界坐标使用格，.world 序列化使用像素。"""
from pathlib import Path

from layout import overlap
from tiled_object_geometry import properties, resolve_object
from . import storage
from .room import Room
from .tiles import WALL

OPPOSITE = {"left": "right", "right": "left", "up": "down", "down": "up"}


def world():
    return storage.Document(storage.FORMAL / "正式大世界.world")


def box(entry):
    return tuple(entry[k] for k in ("x", "y", "width", "height"))


def check_doors(room, entries):
    """保护已注册的出生点和跨房出口。只读其他地图的逻辑对象。"""
    names = {Path(m["fileName"]).stem: m["fileName"] for m in entries}
    if room.rid not in names:
        return
    spawns = set()
    incoming = []
    outgoing = []
    for rid, name in names.items():
        path = storage.FORMAL / name
        doc = room.data if rid == room.rid else storage.read(path)
        for layer in doc["layers"]:
            for obj in layer.get("objects", []):
                kind = obj.get("type") or obj.get("class")
                if obj.get("template"):
                    obj, fields, _ = resolve_object(path, obj, [])
                    kind = obj.get("type") or obj.get("class")
                else:
                    fields = properties(obj)
                if kind in ("Spawn", "出生点"):
                    spawns.add((rid, fields["spawn_id"]))
                if kind in ("出口", "ExitDoor"):
                    target = (fields["target_room"], fields["target_spawn"])
                    if rid == room.rid:
                        outgoing.append(target)
                    elif target[0] == room.rid:
                        incoming.append(target)
    if not any(rid == room.rid for rid, _ in spawns):
        raise ValueError(f"{room.rid} 已注册，至少保留一个出生点")
    for target in incoming + outgoing:
        if target not in spawns:
            raise ValueError(f"出口指向不存在的出生点 {target}")


def register(rid, x, y, **options):
    return register_room(Room(rid), x, y, **options)


def register_room(room, x, y, *, intent=None, **options):
    rid = room.rid
    if room.path != storage.room_path(rid):
        raise ValueError("不能跨沙盒注册房间")
    doc = world()
    room.check_links()
    if type(x) is not int or type(y) is not int:
        raise ValueError("世界位置必须为整数格")
    for e in room.entities():
        if e["kind"] == "Spawn":
            b = e["body_px"]
            cx, cy = (int((b[k]+b[d]/2)//16) for k, d in (("x","width"), ("y","height")))
            if room.tiles.grid[WALL][room.tiles.rect(cx, cy, 1, 1)[0]]:
                raise ValueError(f"出生点 #{e['id']} 位于墙内 ({cx},{cy})")
    entry = dict(fileName=room.path.relative_to(storage.FORMAL).as_posix(), x=x*16, y=y*16,
                 width=room.tiles.w*16, height=room.tiles.h*16)
    for other in doc.data["maps"]:
        path = storage.FORMAL / other["fileName"]
        if path.stem == rid or properties(storage.read(path))["id"] == rid:
            raise ValueError(f"{rid} 已注册")
        if min(overlap(box(entry), box(other))) > 0:
            raise ValueError(f"与 {path.stem} 重叠")
    doc.data["maps"].append(entry)
    check_doors(room, doc.data["maps"])
    from .intent import documents
    return storage.save_all(room.file, doc, *documents(room, intent), **options)


def mouth(room, target, side, at, depth):
    tiles = room.tiles
    w, h = tiles.w, tiles.h
    if depth < 2 or depth >= (w if side in ("left", "right") else h):
        raise ValueError("门洞深度至少 2 格，且不能贯穿全房")
    x, y, dw, dh, sx, sy = {
        "right": (w-1, at, 1, 3, w-2, at+2), "left": (0, at, 1, 3, 1, at+2),
        "down": (at, h-1, 3, 1, at+1, h-2), "up": (at, 0, 3, 1, at+1, 1)
    }[side]
    cut = (w-depth if side == "right" else x, h-depth if side == "down" else y,
           depth if dw == 1 else 3, depth if dh == 1 else 3)
    tiles.rect(*cut)
    landing = {"left": (depth, at, 1, 3), "right": (w-depth-1, at, 1, 3),
               "up": (at, depth, 3, 1), "down": (at, h-depth-1, 3, 1)}[side]
    if any(tiles.grid[WALL][i] for i in tiles.rect(*landing)):
        raise ValueError(f"{room.rid} 洞口内侧未接入净空，先 carve 或调整 --depth")
    for e in room.entities():
        body = e["body_px"]
        if min(overlap(tuple(v*16 for v in cut), box(body))) > 0:
            raise ValueError(f"{room.rid} 门洞与 {e['kind']}#{e['id']} 重叠")
    room.carve(*cut)
    room.add("Spawn", sx, sy, spawn_id=f"from_{target.rid}")
    room.add("ExitDoor", x, y, size=(dw, dh), direction=side, target_room=target.rid,
             target_spawn=f"from_{room.rid}")
    room.check_links()


def connect(source, target, side, at, depth=2, **options):
    if source == target or source[:2] != target[:2]:
        raise ValueError("只连接同幕两间不同的房间")
    doc = world()
    boxes = {Path(m["fileName"]).stem: box(m) for m in doc.data["maps"]}
    a, b = Room(source), Room(target)
    for room in (a, b):
        if room.rid not in boxes:
            raise ValueError(f"{room.rid} 请先 world register")
        rect = boxes[room.rid]
        if any(v % 16 for v in rect) or rect[2:] != (room.tiles.w*16, room.tiles.h*16):
            raise ValueError(f"{room.rid} 世界尺寸或坐标与网格不符")
    x, y, w, h = boxes[source]
    u, v, s, t = boxes[target]
    if not {"left": u+s == x, "right": x+w == u, "up": v+t == y, "down": y+h == v}[side]:
        raise ValueError("指定方向没有共墙")
    offset = y-v if side in ("left", "right") else x-u
    mouth(a, b, side, at, depth)
    mouth(b, a, OPPOSITE[side], at + offset//16, depth)
    from .intent import documents
    return storage.save_all(doc, a.file, b.file, *documents(a), *documents(b), **options)
