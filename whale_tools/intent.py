"""可选设计意图与可执行的局部路线断言。"""
from pathlib import Path
from . import storage
from .reach import ABILITIES, LIMITS, Map, abilities, route, target_cells


def template(rid):
    return dict(room=rid, theme="", purpose="", required_abilities=[], design_constraints=[],
                expected_route=[], forbidden_routes=[], checks=[])


def validate(room, data):
    if not isinstance(data, dict) or data.get("room") != room.rid:
        raise ValueError(f"意图必须指定 room={room.rid}")
    unknown = data.keys() - template(room.rid).keys() - {"revision", "playtests", "arrivals", "crossings"}
    if unknown:
        raise ValueError(f"未知意图字段 {sorted(unknown)}")
    result = template(room.rid) | data
    for key in ("theme", "purpose"):
        if not isinstance(result[key], str):
            raise ValueError(f"{key} 应为文本")
    for key in ("design_constraints", "expected_route", "forbidden_routes", "required_abilities"):
        if not isinstance(result[key], list) or not all(isinstance(s,str) and s.strip() for s in result[key]):
            raise ValueError(f"{key} 应为非空字符串组成的列表")
    if not set(result["required_abilities"]) <= set(ABILITIES):
        raise ValueError(f"能力必须取自 {ABILITIES}")
    if "revision" in data and (not isinstance(data["revision"], str) or len(data["revision"]) != 64):
        raise ValueError("revision 须为字符串")
    if "playtests" in data:
        from .checks import scripts_for
        names = data["playtests"]
        if not isinstance(names, list) or any(not isinstance(n, str) or not n or not scripts_for(room.rid, n)
                                              for n in names):
            raise ValueError(f"{room.rid} 的 playtests 必须引用实际提到该房的带标记脚本")
    if not isinstance(result["checks"], list):
        raise ValueError("checks 必须为数组")
    for item in result["checks"]:
        if not isinstance(item, dict) or set(item) != {"spawn","target","ability","expect"}:
            raise ValueError("每项 checks 需包含 spawn、target、ability、expect")
        if item["expect"] not in ("reachable","blocked") or not isinstance(item["ability"], str):
            raise ValueError("expect 应为 reachable 或 blocked，ability 应为能力名")
        if not isinstance(item["spawn"], str) or type(item["target"]) not in (int, str):
            raise ValueError("spawn 应为出生点名，target 应为实体 ID 或格坐标")
        Map(room, item["spawn"])
        abilities(item["ability"])
        target_cells(room, item["target"])
    for field in ("arrivals", "crossings"):
        if field in data and not isinstance(data[field], list):
            raise ValueError(f"{field} 必须为数组")
    entities = list(room.entities()) if data.get("arrivals") or data.get("crossings") else []
    for item in data.get("arrivals", []):
        if (not isinstance(item, dict) or set(item) != {"source", "spawn", "floor_frames"}
                or not isinstance(item["source"], str) or not item["source"]
                or type(item["floor_frames"]) is not int or not 15 <= item["floor_frames"] <= 600
                or not any(e["kind"] == "Spawn" and e["fields"]["spawn_id"] == item["spawn"] for e in entities)):
            raise ValueError("arrivals 须指定来源房、有效出生点及 15 到 600 的连续站稳帧数")
    for item in data.get("crossings", []):
        if (not isinstance(item, dict) or set(item) != {"door", "script", "orders"}
                or type(item["door"]) is not int or not any(
                    e["kind"] == "ExitDoor" and e["id"] == item["door"] for e in entities)
                or item["script"] not in data.get("playtests", [])
                or not isinstance(item["orders"], list)):
            raise ValueError("crossings 须引用本房出口 ID、已声明的实走脚本及解锁顺序数组")
        for order in item["orders"]:
            if (not isinstance(order, list) or not order or not all(isinstance(k, str) and k for k in order)
                    or len(set(order)) != len(order) or set(order) != set(item["orders"][0])):
                raise ValueError("orders 每项须为相同一组非重复解锁键的排列")
    return result


def read(room):
    path = room.path.with_suffix(".intent.json")
    return validate(room, storage.read(path)) if path.exists() else None


def save(room, source, **options):
    path = room.path.with_suffix(".intent.json")
    if source is None and path.exists():
        raise ValueError("意图文件已存在，修改请用 intent set")
    data = validate(room, storage.read(source) if source else draft(room))
    if source:
        data["revision"] = revision(room)
    room.file.check_version()
    doc = storage.Document(path, None if path.exists() else data)
    doc.data = data
    return storage.save_all(doc, **options)


def audit(room, items=None):
    if items is None:
        items = (read(room) or {}).get("checks")
    if not items:
        raise ValueError("缺少可执行 checks，请在意图中声明，或用 room cheese --target 指定疑似绕行目标")
    results = []
    searches = {}
    for item in items:
        board = Map(room, item["spawn"])
        key = (board.spawn, item["ability"])
        if key not in searches:
            searches[key] = board.search(abilities(item["ability"]))
        path = route(searches[key], target_cells(room,item["target"]))
        ok = bool(path) == (item["expect"] == "reachable")
        results.append(item | dict(spawn=board.spawn, authored_cell=board.authored,
                                   start_cell=board.start, matched=ok, candidate=path))
    return dict(model="static", limitations=LIMITS, passed=all(r["matched"] for r in results), checks=results)


def examples():
    return [storage.read(p) for p in sorted(Path(__file__).with_name("examples").glob("*.intent.json"))]


def cheese(room, target, spawn, ability):
    if target is not None:
        item = dict(spawn=spawn, ability=ability, target=target, expect="blocked")
        return audit(room, [item]) | {"source": "command"}
    if spawn or ability != "base":
        raise ValueError("指定能力或入口时也需指定 --target")
    data = read(room)
    source = "intent"
    if data is None:
        source = "example"
        data = next((d for d in examples() if d["room"] == room.rid), None)
    if not data or not data["checks"]:
        raise ValueError("没有路线断言，请提供 --target 或在设计意图中添加 checks")
    return audit(room, validate(room, data)["checks"]) | {"source": source}


def revision(room):
    """只跟踪玩法相关内容。同材质自动接边和纯造景不会让说明过期。"""
    import hashlib
    import json
    from tiled_object_geometry import properties
    from .tiles import WALL, FLOW
    meta = {k: v for k, v in properties(room.data).items()
            if k not in ("bgm_track", "shader_id", "design_exemptions")}
    objects = [o for o in room.entities() if o["kind"] not in ("DecorProp", "DesignNote")]
    payload = [meta, room.tiles.w, room.tiles.h, room.tiles.grid[WALL], room.tiles.grid[FLOW], objects]
    if room.tiles.drop_gids:
        drops = [i for i in range(room.tiles.w * room.tiles.h) if room.tiles.can_drop(i)]
        if drops:
            payload.append(drops)
    return hashlib.sha256(json.dumps(payload, sort_keys=True, ensure_ascii=False).encode()).hexdigest()


def facts(room):
    from .checks import scripts_for
    from tiled_object_geometry import properties
    notes = properties(room.data)
    items = list(room.entities())
    channels = {}
    for e in items:
        channel = e["fields"].get("channel")
        if channel:
            channels.setdefault(channel, []).append(dict(id=e["id"], kind=e["kind"]))
    return dict(
        notes={k: notes[k] for k in ("showcase_title", "showcase_goal", "design_note", "design_anti_cheese")
               if notes.get(k)},
        entrances=[e["fields"]["spawn_id"] for e in items if e["kind"] == "Spawn"],
        exits=[dict(id=e["id"], **e["fields"]) for e in items if e["kind"] == "ExitDoor"],
        channels={key: members for key, members in channels.items() if len(members) > 1},
        mechanisms=sorted({e["kind"] for e in items} - {"ExitDoor", "Spawn", "DecorProp", "DesignNote"}),
        scripts=[p.name for p in scripts_for(room.rid)])


def draft(room):
    info = facts(room)
    notes = info["notes"]
    result = template(room.rid)
    result.update(theme=notes.get("showcase_title", ""),
                  purpose=notes.get("design_note") or notes.get("showcase_goal", ""),
                  design_constraints=[notes["design_anti_cheese"]] if notes.get("design_anti_cheese") else [])
    return result


def describe(room):
    path = room.path.with_suffix(".intent.json")
    data = storage.read(path) if path.exists() else draft(room)
    problems = []
    try:
        data = validate(room, data)
    except (KeyError, TypeError, ValueError) as exc:
        problems.append(str(exc))
    if not isinstance(data, dict):
        raise ValueError(f"{path.name} 应为 JSON 对象")
    missing = [k for k in ("purpose", "expected_route", "forbidden_routes") if not data.get(k)]
    if not data.get("checks") and not data.get("playtests"):
        missing.append("checks/playtests")
    stale = bool(data.get("revision") and data["revision"] != revision(room))
    state = ("invalid" if problems else "suggested" if not path.exists()
             else "stale" if stale else "draft" if missing else "recorded")
    return dict(intent=data, intent_state=state, missing=missing, problems=problems, evidence=facts(room))


def documents(room, supplied=None):
    """与地图原子保存。已有设计目标只允许显式更新，不能自动认可改图。"""
    path = room.path.with_suffix(".intent.json")
    if supplied is not None:
        if not isinstance(supplied, dict):
            raise ValueError("intent 须为设计意图对象")
        doc = storage.Document(path, None if path.exists() else template(room.rid))
        if not supplied:
            raise ValueError("施工文件的 intent 不能为空")
        data = validate(room, doc.data | supplied)
        doc.data = data | {"revision": revision(room)}
        return [doc]
    if path.exists():
        doc = storage.Document(path)
        validate(room, doc.data)  # 施工不能悄悄移除已引用的入口或目标
        return [doc]
    if not room.file.changes() or not room.rid.startswith(("A3_", "A4_", "A5_", "A6_")):
        return []
    locks = {"Gate", "Plate", "ToggleSwitch", "KeyDoor", "PurpleCandle", "MirrorBridge",
             "ToggleBlock", "HeavyAnchor", "ShyGate", "GazeEye", "EchoMimic", "LoosePlug"}
    if not any(e["kind"] in locks for e in room.entities()):
        return []
    return [storage.Document(path, draft(room))]


def confirm(room, write=False):
    """仅在 Agent 复核路线后调用。禁止用无效断言重新绑定地图版本。"""
    path = room.path.with_suffix(".intent.json")
    doc = storage.Document(path)
    data = validate(room, doc.data)
    if not data["purpose"] or not data["expected_route"] or not data["forbidden_routes"]:
        raise ValueError("请先补充设计目的、预期和禁止路线")
    if not data["checks"] and not data.get("playtests"):
        raise ValueError("请先提供静态断言或实走脚本")
    if data["checks"] and not audit(room, data["checks"])["passed"]:
        raise ValueError("路线断言未通过，不能确认")
    doc.data["revision"] = revision(room)
    room.file.check_version()
    return storage.save_all(doc, dry_run=not write, detail=True)


def issues(room):
    """汇总在验收和沙盒合入时应阻断的真实回归。草稿不伪装成实走结果。"""
    design = read(room)
    if not design:
        return []
    errors = []
    if design.get("revision") and design["revision"] != revision(room):
        errors.append("玩法布局已变化，请核对意图和路线后用 intent confirm 或 intent set 更新")
    if design["checks"] and not audit(room, design["checks"])["passed"]:
        errors.append("设计意图中的静态路线检查未通过")
    return errors
