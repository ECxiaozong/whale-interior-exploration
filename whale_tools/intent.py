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
    unknown = data.keys() - template(room.rid).keys()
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
    return result


def read(room):
    path = room.path.with_suffix(".intent.json")
    return validate(room, storage.read(path)) if path.exists() else None


def save(room, source, **options):
    path = room.path.with_suffix(".intent.json")
    if source is None and path.exists():
        raise ValueError("意图文件已存在，修改请用 intent set")
    data = validate(room, storage.read(source) if source else template(room.rid))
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
