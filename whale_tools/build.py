"""一次提交一间房的操作。仅使用 Room 和世界注册 API，不另存项目格式。"""
from .room import Room
from .world import register_room


def _keys(data, allowed):
    if not isinstance(data, dict):
        raise ValueError("需要 JSON 对象")
    extra = data.keys() - set(allowed)
    if extra:
        raise ValueError(f"未知字段 {sorted(extra)}")


def _coords(values, length=2):
    if not isinstance(values, list) or len(values) != length or any(type(x) is not int for x in values):
        raise ValueError(f"需要 {length} 个整数的数组")
    return tuple(values)


def _apply(room, item):
    _keys(item, ("op", "rect", "material", "fluid", "text", "at", "id", "kind", "size", "fields", "template"))
    op = item["op"]
    if op in ("paint", "carve", "water"):
        _keys(item, ["op", "rect"] + {"paint": ["material"], "carve": [], "water": ["fluid"]}[op])
        rect = _coords(item["rect"], 4)
        if op == "paint":
            room.paint(item["material"], *rect)
        elif op == "carve":
            room.carve(*rect)
        else:
            room.water(*rect, fluid=item.get("fluid", "water"))
    elif op == "stamp":
        _keys(item, ("op", "text", "at"))
        if not isinstance(item["text"], str):
            raise ValueError("text 须为 ASCII 字符串")
        room.stamp(item["text"], *_coords(item.get("at", [0, 0])))
    elif op in ("add", "update", "remove"):
        if op != "add" and type(item["id"]) is not int:
            raise ValueError("id 须为整数")
        if op == "remove":
            _keys(item, ("op", "id"))
            room.remove(item["id"])
            return
        fields = item.get("fields", {})
        if not isinstance(fields, dict):
            raise ValueError("fields 应为属性对象")
        size = _coords(item["size"]) if "size" in item else None
        if op == "add":
            _keys(item, ("op", "kind", "at", "size", "template", "fields"))
            return room.add(item["kind"], *_coords(item["at"]), size=size, template=item.get("template"), **fields)
        _keys(item, ("op", "id", "at", "size", "fields"))
        room.update(item["id"], at=_coords(item["at"]) if "at" in item else None, size=size, **fields)
    else:
        raise ValueError(f"未知操作 {op}")


def build(rid, plan, *, dry_run=True, detail=False):
    """默认预览，查完最后一个操作和所有关联后再一次性保存。"""
    _keys(plan, ("create", "steps", "register", "intent"))
    if "create" in plan:
        spec = plan["create"]
        _keys(spec, ("size", "fill", "camera"))
        room = Room.create(rid, _coords(spec.get("size", [32, 18])), spec.get("fill", "hard"), spec.get("camera"))
    else:
        room = Room(rid)
    if not isinstance(plan.get("steps"), list) or not plan["steps"]:
        raise ValueError("steps 应为非空数组")
    added = []
    for i, item in enumerate(plan["steps"], 1):
        try:
            oid = _apply(room, item)
        except (ValueError, KeyError, TypeError, IndexError) as exc:
            raise ValueError(f"{rid} 第 {i} 步失败，未写入文件。{exc}") from exc
        if oid is not None:
            added.append(dict(step=i, id=oid))
    options = dict(dry_run=dry_run, detail=detail, intent=plan.get("intent"))
    if "register" in plan:
        result = register_room(room, *_coords(plan["register"]), **options)
    else:
        result = room.save(**options)
    return dict(room=rid, added=added, **result)
