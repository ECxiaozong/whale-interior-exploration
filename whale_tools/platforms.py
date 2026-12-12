"""逐入口比较当前平台权限、全部单向、全部可下穿三种静态候选。"""
from collections import Counter
from pathlib import Path

from .reach import Map, LIMITS, abilities, cells, route
from .room import Room
from .world import world


def compare(room, spawn, powers):
    board = Map(room, spawn)
    current = board.search(powers)
    rigid = board.search(powers, drop_policy="none") if room.tiles.drop_gids else current
    opened = board.search(powers, drop_policy="all")
    relies, protected = [], []
    for obj in board.objects:
        if obj["kind"] not in ("ExitDoor", "SpecialOrange", "KeyChest"):
            continue
        goal = cells(obj["body_px"])
        fields = obj["fields"]
        target = dict(id=obj["id"], kind=obj["kind"], target=fields.get("target_room",
                      fields.get("variant", fields.get("channel"))))
        if not goal.isdisjoint(current) and goal.isdisjoint(rigid):
            paths, output = current, relies
        elif not goal.isdisjoint(opened) and goal.isdisjoint(current):
            paths, output = opened, protected
        else:
            continue
        drops = [step["at"] for step in route(paths, goal) if step["action"] == "drop"]
        output.append(dict(target, drops=drops))
    return dict(spawn=spawn, authored=board.authored, start=board.start, relocated=board.authored != board.start,
                requires_drop=relies, blocked_by_oneway=protected)


def audit(ability="base"):
    powers = abilities(ability)
    rooms = []
    counts = Counter()
    maps = world().data["maps"]
    for entry in maps:
        room = Room(Path(entry["fileName"]).stem)
        strips = list(room.tiles.platforms())
        if not strips:
            continue
        counts.update(p["material"] for p in strips)
        starts = [e["fields"]["spawn_id"] for e in room.entities() if e["kind"] == "Spawn"]
        routes = [compare(room, start, powers) for start in starts]
        rooms.append(dict(room=room.rid, platforms=strips, routes=routes))
    return dict(model="static", limitations=LIMITS, ability=ability, world_rooms=len(maps),
                platform_rooms=len(rooms), segments=dict(counts),
                entrances=sum(len(r["routes"]) for r in rooms), rooms=rooms)
