#!/usr/bin/env python3
"""生成《鲸魂曲》零配置开箱即用「常用预设模板/」（25 个全中文预配属性 .tj 模板）。"""
import shutil
import sys
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import build_tiled_world as build
from sprite_tiles import object_gid

OUT = HERE / "常用预设模板"


def make_preset(folder, filename, kind, label, w, h, props_dict, custom_gid=None):
    members = []
    for k, v in props_dict.items():
        t = "object" if k == "linked_gate_id" else None
        members.append(build.prop(k, v, t))
    obj = dict(name=label, type=kind, **{"class": build.NAMES[kind]}, width=w, height=h, properties=members)
    tpl = dict(type="template", object=obj)
    gid = custom_gid if custom_gid is not None else object_gid(kind, props_dict)
    if gid:
        ref = next(r for r in reversed(build.REFS) if gid >= r["firstgid"])
        ts_name = Path(ref["source"]).name
        # 位于 常用预设模板/<分类>/xxx.tj（距工程根 2 层）-> ../../tilesets/<图集名>.tsj
        tpl["tileset"] = dict(firstgid=1, source=f"../../tilesets/{ts_name}")
        obj["gid"] = gid - ref["firstgid"] + 1
    dest = OUT / folder / f"{filename}.tj"
    dest.parent.mkdir(parents=True, exist_ok=True)
    build.write(dest, tpl)


def main():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True, exist_ok=True)

    c1 = "01_灵体与能力祭坛"
    make_preset(c1, "灵体_手枪虾(解锁虾炮)", "Spirit", "手枪虾灵", 16, 16, {"animal": "shrimp", "is_mirror_reveal": False})
    make_preset(c1, "灵体_河豚(解锁膨胀)", "Spirit", "河豚灵", 16, 16, {"animal": "puffer", "is_mirror_reveal": False})
    make_preset(c1, "灵体_章鱼(解锁吸附)", "Spirit", "章鱼灵", 16, 16, {"animal": "octopus", "is_mirror_reveal": False})
    make_preset(c1, "祭坛_普通存档点", "Altar", "存档祭坛", 16, 16, {"ability": "", "act": 1})
    make_preset(c1, "祭坛_给手枪虾能力", "Altar", "手枪虾祭坛", 16, 16, {"ability": "shrimp", "act": 2})
    make_preset(c1, "祭坛_给河豚能力", "Altar", "河豚祭坛", 16, 16, {"ability": "puffer", "act": 3})
    make_preset(c1, "祭坛_给章鱼能力", "Altar", "章鱼祭坛", 16, 16, {"ability": "octopus", "act": 4})

    c2 = "02_四向鱼骨刺与补给"
    make_preset(c2, "鱼骨刺_朝上(地刺)", "Spike", "地刺", 16, 16, {"direction": "up"}, custom_gid=513)
    make_preset(c2, "鱼骨刺_朝下(顶刺)", "Spike", "顶刺", 16, 16, {"direction": "down"}, custom_gid=514)
    make_preset(c2, "鱼骨刺_朝左(贴右墙)", "Spike", "朝左侧刺", 16, 16, {"direction": "left"}, custom_gid=515)
    make_preset(c2, "鱼骨刺_朝右(贴左墙)", "Spike", "朝右侧刺", 16, 16, {"direction": "right"}, custom_gid=516)
    make_preset(c2, "回血红橘子", "Orange", "红橘子", 16, 16, {"orange_id": "orange_1"})
    make_preset(c2, "可推硬骨箱", "Crate", "硬骨箱", 16, 16, {"channel": "ch1"})

    c3 = "03_成套联动机关(拖一对即用)"
    make_preset(c3, "单板套装_压力板(ch1)", "Plate", "压板(ch1)", 16, 16, {"channel": "ch1", "linked_gate_id": 0})
    make_preset(c3, "单板套装_闸门1板开(ch1)", "Gate", "闸门(1板ch1)", 16, 48, {"channel": "ch1", "requires_plates": 1})
    make_preset(c3, "双板套装_压力板(ch2)", "Plate", "压板(ch2)", 16, 16, {"channel": "ch2", "linked_gate_id": 0})
    make_preset(c3, "双板套装_闸门2板开(ch2)", "Gate", "闸门(2板ch2)", 16, 48, {"channel": "ch2", "requires_plates": 2})
    make_preset(c3, "紫烛套装_紫烛(candle1)", "PurpleCandle", "紫烛(candle1)", 16, 16, {"channel": "candle1"})
    make_preset(c3, "紫烛套装_全亮开门闸门(candle1)", "Gate", "全烛开门(candle1)", 16, 48, {"channel": "candle1", "requires_plates": 0})
    make_preset(c3, "胃酸套装_可溶盐块(acid1)", "Salt", "盐块(acid1)", 16, 16, {"channel": "acid1"})
    make_preset(c3, "胃酸套装_酸液浮台升4格(acid1)", "AcidRaft", "酸液浮台(acid1)", 48, 16, {"channel": "acid1", "range_px": 64})
    make_preset(c3, "重锚套装_巨型重锚(anchor1)", "HeavyAnchor", "重锚(anchor1)", 16, 16, {"channel": "anchor1", "is_final": False})
    make_preset(c3, "重锚套装_拔锚开门闸门(anchor1)", "Gate", "拔锚开门(anchor1)", 16, 48, {"channel": "anchor1", "requires_plates": 0})

    c4 = "04_四向房间出口与出生点"
    make_preset(c4, "出生点(默认start)", "Spawn", "出生点", 16, 16, {"spawn_id": "start"})
    make_preset(c4, "出口_向右去隔壁(3格高)", "ExitDoor", "右出口", 16, 48, {"target_room": "A1_02", "target_spawn": "start", "direction": "right"})
    make_preset(c4, "出口_向左去隔壁(3格高)", "ExitDoor", "左出口", 16, 48, {"target_room": "A1_01", "target_spawn": "start", "direction": "left"})
    make_preset(c4, "出口_向上爬竖井(3格宽)", "ExitDoor", "上出口", 48, 16, {"target_room": "A1_02", "target_spawn": "start", "direction": "up"})
    make_preset(c4, "出口_向下跳竖井(3格宽)", "ExitDoor", "下出口", 48, 16, {"target_room": "A1_01", "target_spawn": "start", "direction": "down"})

    print(f"PRESETS_OK: {len(list(OUT.rglob('*.tj')))} ready-to-drop Chinese preset templates generated!")


if __name__ == "__main__":
    main()
