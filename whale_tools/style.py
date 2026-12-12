"""房间视觉诊断和全图路线筛查。候选需要结合意图与实机复核。"""
from collections import Counter, defaultdict
from pathlib import Path

from dress_room import ACTS, STYLE_ROOT
from hard_room_metrics import evaluate_hard_metrics
from inspect_rooms import parse_room
from tiled_object_geometry import properties, terrain_tint

from . import storage
from .room import Room
from .tiles import WALL, FLOW
from .world import world

PASSIVE = {"Spawn", "ExitDoor", "DecorProp", "DesignNote", "AnglerLure", "DarkPocket"}


def style(room):
    props = properties(room.data)
    if room.rid.startswith("FA_") or props.get("visual_theme") == "frutiger_aero":
        return dict(room=room.rid, profile="鲸背隐藏区", issues=[], custom=True)
    act = room.act
    profile = ACTS[str(act)]
    metrics = evaluate_hard_metrics(room.path, room.data, force_hard=True)
    wall = room.tiles.layers[WALL]["data"]
    base = next((t["firstgid"] for t in room.data["tilesets"]
                 if Path(t["source"]).stem == "鲸腔建筑与中景"), None)
    materials = Counter()
    wrong_panel = 0
    for raw, kind in zip(wall, room.tiles.grid[WALL], strict=True):
        if kind != 1:
            continue
        gid = raw & 0x0fffffff
        if base is None or not base <= gid < base + 400:
            materials["legacy"] += 1
            continue
        panel, tile = divmod(gid - base, 200)
        wrong_panel += (panel == 1) != (act == 5)
        materials["beam" if tile >= 100 else "rock" if tile % 20 < 10 else "stone"] += 1
    issues = list(metrics["errors"])
    issues.extend(w for w in metrics["warnings"] if "G15]" in w or "G16]" in w)
    if act in (2, 3) and room.tiles.layers[WALL].get("tintcolor") != terrain_tint(props):
        issues.append(f"Tiled 地形墙体缺少{profile['name']}分幕色 {terrain_tint(props)}")
    if act == 3 and sum(materials.values()) and materials["stone"] * 2 < sum(materials.values()):
        issues.append("肺腔白石不足硬骨的一半，复核竖肋和胃袋过渡区")
    mirror = act == 5 and (metrics["axis"] is not None or 6 in room.tiles.grid[FLOW])
    if not mirror and wrong_panel:
        issues.append(f"{wrong_panel} 格硬骨使用了其他幕的建筑面板")
    if props.get("shader_id") != act:
        issues.append(f"着色器 {props.get('shader_id')} 与幕号 {act} 不同，请核对是否为刻意变调")
    if not mirror and not any(room.tiles.layers.get("中景背景墙", {}).get("data", [])):
        issues.append("没有铺设中景背景墙")
    return dict(room=room.rid, profile=profile["name"], signature=profile["signature"],
                lighting=profile["light"], examples=profile["examples"], materials=dict(materials),
                recipe="专用" if (STYLE_ROOT/"rooms"/(room.rid+".json")).is_file() else "按幕",
                mirror=mirror, issues=issues)


def audit(act=None):
    rows = []
    layouts = defaultdict(list)
    for entry in world().data["maps"]:
        path = storage.FORMAL / entry["fileName"]
        if act is not None and not path.stem.startswith(f"A{act}_"):
            continue
        room = Room(path.stem)
        info = parse_room(path)
        entities = list(room.entities())
        exits = sorted({e["fields"]["target_room"] for e in entities if e["kind"] == "ExitDoor"})
        actions = sorted({e["kind"] for e in entities if e["kind"] not in PASSIVE})
        size = room.tiles.w, room.tiles.h
        key = size, tuple(room.tiles.grid[WALL]), tuple(room.tiles.grid[FLOW])
        layouts[key].append(room.rid)
        screens = size[0]*size[1] // (32*18)
        space = info["space"]
        flags = []
        if not exits:
            flags.append("无出口，核对建设状态")
        elif len(exits) <= 2 and not actions and not any(room.tiles.grid[FLOW]):
            flags.append("仅通行，复核过渡节奏")
        if screens > 1 and space["geom_open_pct"] < 20:
            flags.append("大房间窄通道")
        if space["geom_open_pct"] > 55 and info["arch"] not in ("Sanctuary", "Hub"):
            flags.append("大面积留白，核对房间用途")
        rows.append(style(room) | dict(screens=screens, archetype=info["arch"], exits=exits,
                    actions=actions, space=space, review=flags))
    by_id = {r["room"]: r for r in rows}
    pairs = set()
    for r in rows:
        if "仅通行，复核过渡节奏" in r["review"]:
            for target in r["exits"]:
                if target in by_id and "仅通行，复核过渡节奏" in by_id[target]["review"]:
                    pairs.add(tuple(sorted((r["room"], target))))
    return dict(count=len(rows), style_review=[r["room"] for r in rows if r["issues"]],
                route_review=[r["room"] for r in rows if r["review"]],
                same_layout=[ids for ids in layouts.values() if len(ids)>1],
                linked_passages=sorted(pairs), rooms=rows)
