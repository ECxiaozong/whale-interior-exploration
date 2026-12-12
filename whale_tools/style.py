"""房间视觉诊断和全图路线筛查。候选需要结合意图与实机复核。"""
from collections import Counter, defaultdict
from copy import deepcopy
from pathlib import Path

from dress_room import ACTS, STYLE_ROOT, dress_document, scene_mode
from hard_room_metrics import evaluate_hard_metrics
from inspect_rooms import parse_room
from validate_room_design import Report, check_branch_parts
from tiled_object_geometry import hard_wall_style, properties, terrain_tint

from . import storage
from .room import Room
from .tiles import WALL, FLOW
from .world import world

PASSIVE = {"Spawn", "ExitDoor", "DecorProp", "DesignNote", "AnglerLure", "DarkPocket"}


def _lung_parts(room, issues):
    layers = [layer for layer in room.data["layers"] if layer.get("class") == "Scenery"
              and layer.get("type") == "objectgroup" and properties(layer).get("lung_forest")]
    if not layers:
        return []
    report = Report(room.path)
    details = []
    for layer in layers:
        name = layer["name"]
        theme = properties(layer)["lung_forest"]
        refs = [ref for ref in room.data["tilesets"]
                if Path(ref["source"]).name == name + ".scenery.tsj"]
        if len(refs) != 1:
            issues.append(f"{name} 缺少唯一同名场景图集")
            continue
        ref = refs[0]
        path = (room.path.parent / ref["source"]).resolve()
        if not path.is_relative_to((room.path.parents[2] / "tilesets").resolve()) or not path.is_file():
            issues.append(f"{name} 部件图集路径无效")
            continue
        atlas = storage.read(path)
        check_branch_parts(layer, atlas, path.parent, ref["firstgid"], report)
        sacs = {t["id"] + ref["firstgid"] for t in atlas.get("tiles", [])
                if isinstance(t, dict) and t.get("type", t.get("class")) == "LungSac" and type(t.get("id")) == int}
        visible = [o for o in layer.get("objects", []) if o.get("visible", True)]
        details.append(dict(layer=name, theme=theme, parts=len(visible),
                            sacs=sum(o.get("gid") in sacs for o in visible)))
    issues.extend(report.errors)
    return details


def style(room):
    props = properties(room.data)
    mode = scene_mode(room.data, room.path)
    if mode == "aero":
        return dict(room=room.rid, profile="鲸背隐藏区", issues=[], custom=True, scene=mode, recipe="独立造景")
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
        material = hard_wall_style(raw, base)
        materials[material] += 1
        if material != "legacy":
            wrong_panel += ((raw & 0x0fffffff) - base >= 200) != (act == 5)
    placement = [w for w in metrics["warnings"] if "G12]" in w]
    issues = list(metrics["errors"])
    scenery = _lung_parts(room, issues) if act == 3 else []
    issues.extend(w for w in metrics["warnings"] if "G15]" in w or "G16]" in w)
    if act in (2, 3) and room.tiles.layers[WALL].get("tintcolor") != terrain_tint(props):
        issues.append(f"Tiled 地形墙体缺少{profile['name']}分幕色 {terrain_tint(props)}")
    if act == 3 and sum(materials.values()) and materials["stone"] * 2 < sum(materials.values()):
        issues.append("肺腔白石不足硬骨的一半，复核竖肋和胃袋过渡区")
    mirror = mode == "temple"
    if not mirror and wrong_panel:
        issues.append(f"{wrong_panel} 格硬骨使用了其他幕的建筑面板")
    if props.get("shader_id") != act:
        issues.append(f"着色器 {props.get('shader_id')} 与幕号 {act} 不同，请核对是否为刻意变调")
    if not mirror and not any(room.tiles.layers.get("中景背景墙", {}).get("data", [])):
        issues.append("没有铺设中景背景墙")
    hidden = [name for name in ("中景背景墙", "前景修饰")
              if mirror and any(room.tiles.layers.get(name, {}).get("data", []))]
    recipe = "专用" if (STYLE_ROOT / "rooms" / (room.rid + ".json")).is_file() else "按幕"
    return dict(room=room.rid, scene=mode, scenery=scenery, profile=profile["name"], signature=profile["signature"],
                lighting=profile["light"], examples=profile["examples"], materials=dict(materials),
                recipe="双界专属" if mirror else recipe, hidden_layers=hidden,
                mirror=mirror, placement=placement, issues=issues)


def audit(act=None):
    rows = []
    layouts = defaultdict(list)
    rebuild_review = []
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
        visual = style(room)
        if visual["scene"] == "cavern":
            # 只读预测，区分编辑器上的现有铺法和按当前配方重铺的结果。
            try:
                proposal = dress_document(deepcopy(room.data), room.path)
                visual["rebuild_changes"] = proposal["rebuild_changes"]
                if "message" in proposal and any(proposal["rebuild_changes"].values()):
                    rebuild_review.append(room.rid)
            except ValueError as exc:
                visual["issues"].append(str(exc))
        rows.append(visual | dict(screens=screens, archetype=info["arch"], exits=exits,
                    actions=actions, space=space, review=flags))
    by_id = {r["room"]: r for r in rows}
    pairs = set()
    for r in rows:
        if "仅通行，复核过渡节奏" in r["review"]:
            for target in r["exits"]:
                if target in by_id and "仅通行，复核过渡节奏" in by_id[target]["review"]:
                    pairs.add(tuple(sorted((r["room"], target))))
    return dict(count=len(rows), rebuild_review=rebuild_review,
                placement_review=[r["room"] for r in rows if r.get("placement")],
                hidden_layers=[r["room"] for r in rows if r.get("hidden_layers")],
                style_review=[r["room"] for r in rows if r["issues"]],
                route_review=[r["room"] for r in rows if r["review"]],
                same_layout=[ids for ids in layouts.values() if len(ids)>1],
                linked_passages=sorted(pairs), rooms=rows)
