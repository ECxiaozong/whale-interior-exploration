"""从搭图工具箱获取模板，按玩法矩形定位，保留旧对象的模板继承。"""
from copy import deepcopy
from functools import cache
import math
from pathlib import Path

import build_tiled_mechanisms as art
from build_tiled_world import prop
from tiled_object_geometry import (body_geometry, map_bindings, properties, resolve_object,
                                   tile_geometry, MECHANISM_TILESET)
from .storage import read

DEFAULTS = {"Crate": "可推硬骨箱", "Plate": "单板开门_压力板（放1块）", "Gate": "单板开门_闸门",
            "Altar": "祭坛_普通存档点", "ToggleSwitch": "交替开关", "DarkPocket": "暗道区域（走近显现）",
            "AnglerLure": "垂吊鮟鱇灯_短须光源(18px)", "Spike": "鱼骨刺_朝上(地刺)"}


def canonical_kind(kind):
    return "Plate" if kind == "PressurePlate" else art.CLASS_ALIASES.get(kind, kind)


@cache
def catalog():
    result = {}
    for path in sorted(art.TOOLBOX.rglob("*.tj")):
        doc = read(path)
        obj = doc["object"]
        kind = canonical_kind(obj.get("type") or obj["class"])
        result.setdefault(kind, {})[path.stem] = path
    return result


def describe(kind):
    return {name: read(path)["object"] for name, path in catalog()[canonical_kind(kind)].items()}


def choose(kind, name, fields):
    templates = catalog()[kind]
    if name:
        return templates[name]
    if kind == "ExitDoor":
        for path in templates.values():
            if properties(read(path)["object"])["direction"] == fields.get("direction"):
                return path
        raise ValueError("ExitDoor 需要 direction=left/right/up/down")
    if kind == "SpecialOrange" and fields.get("variant"):
        return next((p for p in templates.values()
                     if properties(read(p)["object"])["variant"] == fields["variant"]),
                    next(iter(templates.values())))
    if kind in DEFAULTS:
        return templates[DEFAULTS[kind]]
    if len(templates) == 1:
        return next(iter(templates.values()))
    raise ValueError(f"{kind} 有多种模板，请用 --template 指定，见 entity describe {kind}")


def set_fields(instance, kind, fields):
    types = {p["name"]: p["type"] for obj in describe(kind).values()
             for p in obj.get("properties", [])} if kind in catalog() else {}
    if kind == "Gate":
        types["unlock_key"] = "string"
    if kind == "Plate":
        types["hold_seconds"] = "float"
    values = {p["name"]: p for p in instance.get("properties", [])}
    types.update({k: v["type"] for k, v in values.items()})
    for key, value in fields.items():
        t = types.get(key)
        if t == "float" and type(value) is int:
            value = float(value)
        expected = {"string": str, "bool": bool, "object": int, "int": int,
                    "float": float, "color": str, "file": str}
        if type(value) is not expected.get(t):
            raise ValueError(f"{kind}.{key} 应为 {t or '已登记的模板字段'}，收到 {value!r}")
        if t == "float" and not math.isfinite(value):
            raise ValueError(f"{key} 必须为有限数")
        values[key] = prop(key, value, t)
        if kind == "Gate" and key == "gate_mode":
            from build_tiled_world import GATE_ENUM
            if value not in GATE_ENUM["values"]:
                raise ValueError(f"未知闸门行为 {value}")
            values[key]["propertytype"] = GATE_ENUM["name"]
    if fields:
        instance["properties"] = list(values.values())


def firstgid(doc, owner, name):
    refs = map_bindings(owner, doc)
    for first, path in refs:
        if path.name == name:
            return first
    end = 1
    for first, path in refs:
        ts = read(path)
        end = max(end, first + max([ts.get("tilecount", 0)] + [t["id"]+1 for t in ts.get("tiles", [])]))
    doc["tilesets"].append(dict(firstgid=end, source="../../tilesets/" + name))
    return end


class Entities:
    @property
    def objects(self):
        return self.tiles.layers["机关与实体"]["objects"]

    def resolve(self, obj):
        return resolve_object(self.path, obj, map_bindings(self.path, self.data))

    def entities(self):
        for obj in self.objects:
            merged, fields, tile = self.resolve(obj)
            kind = canonical_kind(merged.get("type") or merged.get("class"))
            yield dict(id=obj["id"], kind=kind, fields=fields, body_px=body_geometry(merged, tile))

    def add(self, kind, x, y, *, template=None, size=None, **fields):
        kind = canonical_kind(kind)
        path = choose(kind, template, fields)
        doc = read(path)
        obj = doc["object"]
        oid = max(self.data.get("nextobjectid", 1),
                  1 + max((o["id"] for l in self.data["layers"] for o in l.get("objects", [])), default=0))
        obj.update(id=oid, visible=True, type=kind, x=0, y=0)
        if kind == "ExitDoor" and not {"target_room", "target_spawn"} <= fields.keys():
            raise ValueError("出口需显式指定 target_room 与 target_spawn，双向门建议使用 room connect")
        if kind == "Altar":
            fields.setdefault("act", self.act)
        if kind in ("SpecialOrange", "Orange"):
            fields.setdefault("orange_id", f"{self.rid}_orange_{oid}")
        if kind == "Act5Downwind" and self.act != 5:
            raise ValueError("向下风只支持第五幕")
        if "gid" in obj:
            ref = doc["tileset"]
            obj["gid"] += firstgid(self.data, self.path, Path(ref["source"]).name) - ref["firstgid"]
        self.place(obj, (x, y), size, fields)
        self.objects.append(obj)
        if kind in ("Gate", "Plate"):
            # 新增对象时只为同频道唯一的闸门补引用，不覆盖已有的显式关联。
            channel = properties(obj)["channel"]
            same = [e for e in self.entities() if e["fields"].get("channel") == channel]
            gates = [e["id"] for e in same if e["kind"] == "Gate"]
            if len(gates) == 1:
                for e in same:
                    if e["kind"] == "Plate" and (kind == "Gate" or e["id"] == oid):
                        if not e["fields"].get("linked_gate_id"):
                            set_fields(self.objects[self.index(e["id"])], "Plate", {"linked_gate_id": gates[0]})
        self.data["nextobjectid"] = oid + 1
        return oid

    def place(self, obj, at, size, fields):
        merged, base, tile = self.resolve(obj)
        kind = canonical_kind(merged.get("type") or merged.get("class"))
        if self.tiles.layers["机关与实体"].get("locked"):
            raise ValueError("机关与实体图层已锁定")
        set_fields(obj, kind, fields)
        body = body_geometry(merged, tile)
        if at:
            body.update(x=at[0]*16, y=at[1]*16)
        if size:
            body.update(width=size[0]*16, height=size[1]*16)
        for key, dim, limit in (("x", "width", self.tiles.w), ("y", "height", self.tiles.h)):
            if not 0 <= body[key] < body[key]+body[dim] <= limit*16:
                raise ValueError(f"{kind}#{obj['id']} 碰撞体超界 {body}")
        if kind == "SpecialOrange":
            variant = (base | fields)["variant"]
            if variant <= 0:
                raise ValueError("奇异橘子编号必须为正整数")
            for path in self.path.parent.parent.glob("*/*.tmj"):
                doc = read(path)
                for layer in doc["layers"]:
                    for other in layer.get("objects", []):
                        if path == self.path and other["id"] == obj["id"]:
                            continue
                        if other.get("template") or properties(other).get("variant") == variant:
                            o, vals, _ = resolve_object(path, other, map_bindings(path, doc))
                            if canonical_kind(o.get("type") or o.get("class")) == kind and vals.get("variant") == variant:
                                raise ValueError(f"奇异橘子 {variant} 已在 {path.stem} 使用")
        if merged.get("gid", 0) & 0xf0000000 or merged.get("rotation", 0):
            if at or size:
                raise ValueError("翻转或旋转对象请在 Tiled 中移动")
            return
        sample = art.variant_for(merged | body, base | fields, self.act)
        if sample:
            sheet = read(art.SHEET)
            match = art.preview_tile(sample, {art.tile_sample(t): t for t in sheet["tiles"]})
            if match:
                tile = match
                obj["gid"] = firstgid(self.data, self.path, MECHANISM_TILESET) + tile["id"]
        if tile:
            obj.update(tile_geometry(body, tile))
        else:
            obj.update(body)
            if merged.get("gid"):
                obj["y"] += body["height"]

    def update(self, oid, *, at=None, size=None, **fields):
        i = self.index(oid)
        obj = deepcopy(self.objects[i])
        self.place(obj, at, size, fields)
        self.objects[i] = obj

    def index(self, oid):
        for i, obj in enumerate(self.objects):
            if obj["id"] == oid:
                return i
        raise ValueError(f"{self.rid} 没有对象 #{oid}")

    def remove(self, oid):
        if self.tiles.layers["机关与实体"].get("locked"):
            raise ValueError("机关与实体图层已锁定")
        self.objects.pop(self.index(oid))

    def check_links(self):
        seen = set()
        entities = {e["id"]: e for e in self.entities()}
        if len(entities) != len(self.objects):
            raise ValueError(f"{self.rid} 存在重复的对象 ID")
        for obj in entities.values():
            kind, fields = obj["kind"], obj["fields"]
            if kind == "Plate" and fields.get("linked_gate_id"):
                gate = entities.get(fields["linked_gate_id"])
                if not gate or gate["kind"] != "Gate" or gate["fields"]["channel"] != fields["channel"]:
                    raise ValueError(f"压力板 #{obj['id']} 缺少同频道目标闸门")
            if kind in ("Spawn", "SpecialOrange"):
                key = (kind, fields["spawn_id" if kind == "Spawn" else "variant"])
                if key in seen or not key[1]:
                    raise ValueError(f"重复或无效编号 {key}")
                seen.add(key)
