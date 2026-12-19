#!/usr/bin/env python3
"""从关卡源文件生成可离线编辑的《鲸魂曲》Tiled 世界。"""
import argparse
import json
import shutil
import sys
import tempfile
from pathlib import Path

from PIL import Image

sys.dont_write_bytecode = True
from sprite_tiles import HEROES, CREATURES, EFFECTS, PROP_SLOTS, object_gid, sprite_sets

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
LDTK = ROOT / "99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程"
ART = ROOT / "02_权威美术与音频资产/场景瓦片与视差背景包"
BLUEPRINT = ROOT / "04_策划文档与会议纪要/完整关卡策划蓝图/rooms_blueprint.json"
ATLAS = ("tilesets/wall_2x2_autotile_sheet.png", "tilesets/fluid_water_acid_sheet.png", "props/props_sheet.png")
PREVIEW_ATLAS = ("godot_wall_preview.png", "godot_fluid_preview.png")
SETS = ("墙面2x2材质", "流体与风道", "机关道具", "主角与形态参考", "NPC与Boss精灵", "主角像素帧", "NPC与Boss图集", "特效与UI图标")
WALL = ("硬骨墙", "脆岩", "柔肉", "黏液", "单向骨台", "封口门牙", "不碎光滑硬壁", "下沿单向骨台")
LOW_PLANK_SLOT = 198
SMOOTH_WALL_SLOT = 199  # 手绘瓦片，固定 GID 200；不参加 LDtk 六套自动接边。
FLUID = ("清水", "胃酸", "上升风", "向左风", "向右风", "镜面水")
FLUID_SLOTS = ((0,1,0),(1,3,1),(2,4,2),(3,5,3),(4,1,4),(5,2,5),
               (6,3,4),(7,5,4),(8,6,3),(9,2,9))
NAMES = dict(Spawn="出生点", ExitDoor="出口", Crate="骨箱", Plate="压力板", Gate="闸门",
             Orange="橘子", Altar="祭坛", Spike="尖刺", HeavyAnchor="重锚", Spirit="动物灵",
             AbyssalEye="深渊巨眼", WhaleGhostTrigger="鲸魂触发", HoldoutGate="断后门",
             MirrorBridge="镜中桥", PurpleCandle="紫烛", Salt="盐块", AcidRaft="酸液浮台")
OBJECT_LABELS = NAMES | dict(
    SpecialOrange="奇异橘子", DecorProp="装饰与补充物", LoosePlug="弹性骨栓", ElectricJelly="发光水母",
    AnglerLure="垂吊鮟鱇灯", GazeEye="凝视深渊眼", LurkingEye="猩红潜伏眼", ShyGate="离屏害羞门", EchoMimic="镜像替身灵",
    ToggleSwitch="交替开关", ToggleBlock="交替方块", RollingUrchin="滚动海胆", DarkPocket="暗线黑幕区",
    Sunbeam="丁达尔光柱", DesignNote="设计备注", KeyChest="钥匙宝箱", KeyDoor="钥匙锁门",
    AeroBubble="晶泡跳台", Act2Solid="实体地形", Act2AcidPool="胃酸池", Act2PhaseBlock="相位墙", Act2Platform="移动平台",
    ShrimpDropPlatform="虾炮吊台", Act2Control="胃袋控制件", Act2AcidDrop="胃酸滴", Act2PhaseLever="相位拉杆",
    GlassWall="玻璃墙", PelicanBoss="鹈鹕首领", Act5WindUrchin="风道海胆", Act5Downwind="向下风（第五幕专用）",
    Act3FogBreath="肺息黑雾", Act3PufferShrine="河豚授能演出", Act3LungFan="肺腔生物风扇",
    Act3WindJelly="风道机关水母", Act3SlowGate="缓归移动机关", Act3Seesaw="肺腔跷跷板",
    Act3MirrorV14="错位倒影控制器", Act3JellyBoss="电母首领", Act4Pulse="搏心乐师", GlowSwarm="荧光飞虫群",
    Act4PumpPad="搏动心肌", Act4PulseBell="飞奏骨钟",
    CounterweightAnchor="配重锚", CounterweightTray="配重托盘",
)
# 第四幕新类供正式工程升级时选择导出，保持旧版 30 房参考工程的类型目录不变。
ACT4_INSTRUMENT_LABELS = dict(
    Act4Monolith="交响乐器碑", Act4ChordNode="和弦共鸣器", Act4EchoRelay="回声延时器", Act4OrganValve="管风琴音阀",
)
OBJECT_NAME_ALIASES = {"设计便签":"DesignNote","备注占位":"DesignNote","宝箱":"KeyChest","钥匙门":"KeyDoor",
                       "鲸脑翻面拉杆":"ToggleSwitch"}
OBJECT_COLORS = {
    "Spawn":"#a9b9cb", "ExitDoor":"#7eafff", "Crate":"#75d5e9", "Plate":"#ffd36d",
    "Gate":"#ff8975", "HoldoutGate":"#ff8975", "ShyGate":"#ff8975", "KeyDoor":"#ff8975",
    "ToggleSwitch":"#c4a1ff", "Act2PhaseLever":"#c4a1ff", "Act2Control":"#c4a1ff",
    "ToggleBlock":"#859cff", "Act2PhaseBlock":"#859cff", "Act2Platform":"#6ecce9", "ShrimpDropPlatform":"#a58968",
    "Orange":"#ffaa63", "SpecialOrange":"#e692ff", "Altar":"#ffe1a2", "KeyChest":"#ffd36d",
    "PurpleCandle":"#dc8bff", "AnglerLure":"#80e6d6", "Sunbeam":"#a3e7f6", "DarkPocket":"#aa9cd4",
    "Spike":"#ff7e7e", "RollingUrchin":"#ff7e7e", "Act5WindUrchin":"#ff7e7e", "ElectricJelly":"#e988fa",
    "Act2AcidPool":"#b9e66f", "Act2AcidDrop":"#b9e66f", "AcidRaft":"#83dca6",
    "GazeEye":"#e797ae", "LurkingEye":"#ae425a", "AbyssalEye":"#e797ae", "EchoMimic":"#91c8ff",
    "AeroBubble":"#70f5ff", "DecorProp":"#81baab", "DesignNote":"#c9b0dc",
    "GlassWall":"#8be8ff", "PelicanBoss":"#ff7494",
    "Act3FogBreath":"#596d82", "Act3PufferShrine":"#7be0c4", "Act3LungFan":"#7fd4ff",
    "Act3WindJelly":"#e988fa", "Act3SlowGate":"#ff9f7f", "Act3Seesaw":"#d6b37c",
    "Act3MirrorV14":"#91c8ff", "Act3JellyBoss":"#ff7494", "Act4Pulse":"#ff8975", "GlowSwarm":"#e988fa",
    "Act4Monolith":"#ffe28a", "Act4ChordNode":"#7cf6e4", "Act4EchoRelay":"#ff8b78", "Act4OrganValve":"#f4b565",
    "Act4PumpPad":"#ff786d", "Act4PulseBell":"#7bffe5",
    "CounterweightAnchor":"#d9a65a", "CounterweightTray":"#83dca6",
}
IDS = tuple(f"R{i:02}" for i in range(1, 31)) + ("SEA",)
ACT_DIRS = (
    ("01_第一幕_口腔", tuple(f"R{i:02}" for i in range(1, 5))),
    ("02_第二幕_胃袋", tuple(f"R{i:02}" for i in range(5, 11))),
    ("03_第三幕_肺腔", tuple(f"R{i:02}" for i in range(11, 17))),
    ("04_第四幕_心脏", tuple(f"R{i:02}" for i in range(17, 22))),
    ("05_第五幕_鲸脑", tuple(f"R{i:02}" for i in range(22, 27))),
    ("06_第六幕_逃亡与海面", tuple(f"R{i:02}" for i in range(27, 31)) + ("SEA",)),
)
ROOM_DIR = {rid: folder for folder, rids in ACT_DIRS for rid in rids}


WORLD_REL = "示例/01_30房大世界参考/30房大世界参考.world"


def room_rel(rid):
    return f"示例/01_30房大世界参考/{ROOM_DIR[rid]}/{rid}.tmj"


def world_room_rel(rid):
    return f"{ROOM_DIR[rid]}/{rid}.tmj"


OVERVIEW = "00_Tiled_30房无缝拼接大世界总览图.png"
VERSION = dict(version="1.10", tiledversion="1.12.2")
FIRST = (1, 257, 513, 769, 897, 1025, 1281, 1537)
PROJECT = "whale_requiem.tiled-project"
PALETTE = "搭图工具箱"
EXTENSIONS = "extensions"
AUTHORED_DIRS = (PALETTE, "常用预设模板", EXTENSIONS)
PROJECT_FOLDERS = [PALETTE, "正式关卡", "示例", "tilesets", "assets"]
REFS = [dict(firstgid=n, source=f"../../../tilesets/{s}.tsj") for n, s in zip(FIRST, SETS)]
OFFSETS = (1, 2, 5, 8, 7, 6, 3, 0)  # 王氏瓦片从上边起顺时针八个位置


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def write(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def prop(name, value, kind=None):
    return dict(name=name, type=kind or {int:"int", float:"float", str:"string", bool:"bool"}[type(value)], value=value)


def fields(obj):
    return {f["__identifier"]: f["__value"] for f in obj["fieldInstances"]}


def source():
    project = read(LDTK / "whale_requiem.ldtk")
    levels = {v["identifier"]: read(LDTK / v["externalRelPath"]) for v in project["levels"]}
    blueprint = {v["id"]: v for v in read(BLUEPRINT)["rooms"]}
    if set(levels) != set(IDS) or set(blueprint) != set(IDS[:-1]):
        raise ValueError("源房间清单发生变化")
    return project, levels, blueprint


def base_set(index):
    path = ART / ATLAS[index]
    with Image.open(path) as im:
        w, h = im.size
    return dict(**VERSION, type="tileset", name=SETS[index], tilewidth=16, tileheight=16,
                columns=w//16, tilecount=w*h//256, imagewidth=w, imageheight=h,
                image="../assets/"+path.name, margin=0, spacing=0)


def tile_meta(slot, name, code, kind, description, art):
    tile = {"id":slot, "type":name, "class":name, "properties":[prop(code, kind), prop("说明", description)]}
    if slot != art:
        tile["animation"] = [dict(tileid=art, duration=1000)]
    return tile


def lower_plank_tile():
    tile = tile_meta(LOW_PLANK_SLOT, WALL[7], "terrain_kind", 8,
                     "位于格子下沿的单向骨台，可从下方跳穿，不遮挡害羞鬼视线", LOW_PLANK_SLOT)
    tile["properties"].append(prop("kind", "单向骨台_下"))
    return tile


def wall_set(groups, levels):
    sheet = base_set(0)
    sheet["image"] = "../assets/" + PREVIEW_ATLAS[0]
    masks = {}
    for kind, group in enumerate(groups, 1):
        for rule in group["rules"]:
            art = rule["tileRectsIds"][0][0]
            masks[kind, art] = [int(rule["pattern"][index] == kind) for index in OFFSETS]
    # 四套原画各有 47 种接边。剩余 12 个实存格可作为同图异义的单帧瓦片。
    lookup = {(k, a):a for k, a in masks if k <= 4}
    used = set(lookup.values())
    free = iter(sorted(set(range(sheet["tilecount"])) - used - {LOW_PLANK_SLOT, SMOOTH_WALL_SLOT}))
    specials = set()
    for level in levels.values():
        layer = next(l for l in level["layerInstances"] if l["__identifier"] == "Terrain")
        for t in layer["autoLayerTiles"]:
            x, y = t["px"]
            kind = layer["intGridCsv"][y//16*layer["__cWid"] + x//16]
            if kind > 4:
                specials.add((kind, t["t"]))
    for pair in sorted(specials):
        try:
            lookup[pair] = next(free)
        except StopIteration:
            raise ValueError("图集备用格不足以保留新增的特殊材质图形") from None
    colors = ("#dfdcc0", "#89b9dc", "#d37987", "#8fa576", "#d1b788", "#f1baac")
    sheet["tiles"], sheet["wangsets"] = [], []
    occupied = set(lookup.values()) | {LOW_PLANK_SLOT, SMOOTH_WALL_SLOT}
    for slot in sorted(set(range(sheet["tilecount"])) - occupied):
        x, y = slot % 20, slot // 20
        kind = ((1, 3), (2, 4))[y//5][x//10]
        # 保留旧地图存过的 GID，但不让面板余位参与地形接边。
        sheet["tiles"].append(tile_meta(
            slot, WALL[kind-1], "terrain_kind", kind, "兼容旧地图的材质图块", slot))
    for kind, name in enumerate(WALL[:len(groups)], 1):
        tiles = []
        for (k, art), slot in sorted(lookup.items()):
            if k == kind:
                sheet["tiles"].append(tile_meta(slot, name, "terrain_kind", kind, name+"的自动接边图块", slot))
                wangid = masks[k, art]
                if kind in (5, 6) and not any(wangid):
                    # 保留原 GID，补出能在空白单格落笔的完整图块。
                    wangid = [1]*8
                tiles.append(dict(tileid=slot, wangid=wangid))
        icon = next((t["tileid"] for t in tiles if all(t["wangid"])), tiles[0]["tileid"])
        sheet["wangsets"].append(dict(name=name, type="mixed", tile=icon,
            colors=[dict(name=name, color=colors[kind-1], probability=1, tile=icon)], wangtiles=tiles))
    sheet["tiles"].append(lower_plank_tile())
    sheet["wangsets"].append(dict(name=WALL[7], type="mixed", tile=LOW_PLANK_SLOT,
        colors=[dict(name=WALL[7], color=colors[4], probability=1, tile=LOW_PLANK_SLOT)],
        wangtiles=[dict(tileid=LOW_PLANK_SLOT, wangid=[1]*8)]))
    sheet["tiles"].append(tile_meta(SMOOTH_WALL_SLOT, WALL[6], "terrain_kind", 7,
                                    "虾炮反冲五格，墙体不碎，章鱼无法吸附", SMOOTH_WALL_SLOT))
    sheet["wangsets"].append(dict(name=WALL[6], type="mixed", tile=SMOOTH_WALL_SLOT,
        colors=[dict(name=WALL[6], color="#96cce0", probability=1, tile=SMOOTH_WALL_SLOT)],
        wangtiles=[dict(tileid=SMOOTH_WALL_SLOT, wangid=[1]*8)]))
    sheet["tiles"].sort(key=lambda t:t["id"])
    return sheet, lookup


def fluid_set():
    sheet = base_set(1)
    sheet["image"] = "../assets/" + PREVIEW_ATLAS[1]
    sheet["tiles"] = [tile_meta(i, FLUID[k-1], "fluid_kind", k, FLUID[k-1], i) for i,k,_ in FLUID_SLOTS]
    sheet["wangsets"] = []
    for kind, (name, color) in enumerate(zip(FLUID, ("#5cb9f1","#a7ca68","#d4e8ff","#b9ddff","#8fbded","#89b1da")), 1):
        slot = next(index for index, material, _ in FLUID_SLOTS if material == kind)
        sheet["wangsets"].append(dict(name=name, type="mixed", tile=slot,
            colors=[dict(name=name, color=color, probability=1, tile=slot)],
            wangtiles=[dict(tileid=slot, wangid=[1]*8)]))
    return sheet, {(k,a):i for i,k,a in FLUID_SLOTS}


def props_set():
    sheet = base_set(2)
    labels = {}
    for sprite in read(ART / "props/props_sheet.json")["sprites"].values():
        for frame in sprite["frames"]:
            x,y,w,h = frame["rect"]
            for row in range(y//16, (y+h)//16):
                for col in range(x//16, (x+w)//16):
                    labels[row*sheet["columns"]+col] = sprite["label"]
    sheet["tiles"] = []
    for i in range(sheet["tilecount"]):
        name = labels.get(i, "空白格")
        sheet["tiles"].append({"id":i, "type":name, "class":name, "properties":[prop("说明", name)]})
    sheet["objectalignment"] = "bottomleft"
    for kind,slot in PROP_SLOTS.items():
        sheet["tiles"][slot]["properties"].append(prop(NAMES[kind],True))
    return sheet


def convert_objects(instances, ids):
    result = []
    for e in instances:
        kind = e["__identifier"]
        label = NAMES[kind]
        values = fields(e)
        name = label
        if kind == "ExitDoor":
            name += "→"+values["target_room"]
        elif kind == "Spawn" and values["spawn_id"].startswith("from_"):
            name += "（来自"+values["spawn_id"][5:].upper()+"）"
        properties = []
        for field in e["fieldInstances"]:
            k,v = field["__identifier"],field["__value"]
            if field["__type"] == "Float":
                v = float(v)
            if k == "linked_gate":
                properties.append(prop("linked_gate_id", ids[v["entityIid"]], "object"))
            else:
                properties.append(prop(k, v))
        w,h = e["width"], e["height"]
        x = e["px"][0] - w*e["__pivot"][0]
        y = e["px"][1] - h*e["__pivot"][1]
        gid = object_gid(kind,values)
        result.append({**({"gid":gid} if gid else {}), "id":ids[e["iid"]], "name":name, "class":label, "type":kind, "x":x,"y":y+h if gid else y,
                       "width":w,"height":h,"rotation":0,"visible":True,"properties":properties})
    return result


def make_map(level, lookups, ids):
    layers = {l["__identifier"]:l for l in level["layerInstances"]}
    rid = level["identifier"]
    w,h = level["pxWid"]//16, level["pxHei"]//16
    exported = []
    for i, (key, label) in enumerate(zip(("Terrain","Fluids","Entities"), ("地形墙体","流体与风道","机关与实体"))):
        layer = layers[key]
        out = {"id":i+1, "class":key, "name":label, "visible":True, "opacity":1, "x":0, "y":0}
        if key == "Entities":
            out.update(type="objectgroup", draworder="topdown", objects=convert_objects(layer["entityInstances"], ids))
        else:
            data = [0]*(w*h)
            for t in layer["autoLayerTiles"]:
                x,y = t["px"]
                idx = y//16*w + x//16
                k = layer["intGridCsv"][idx]
                flips = ((t["f"] & 1)<<31) | ((t["f"] & 2)<<29)
                data[idx] = (FIRST[i]+lookups[i][k, t["t"]]) | flips
            out.update(type="tilelayer", width=w, height=h, data=data)
        exported.append(out)
    return dict(**VERSION, type="map", orientation="orthogonal", renderorder="right-down",
        tilewidth=16,tileheight=16,width=w,height=h,infinite=False,compressionlevel=-1,
        backgroundcolor=level["__bgColor"], properties=[prop("id",rid)]+[prop(k,v) for k,v in fields(level).items()],
        layers=exported, tilesets=REFS, nextlayerid=4, nextobjectid=1+max(ids.values()))


GATE_MODES = ["沿用旧配置", "持续门", "限时门", "解谜门", "永久捷径门"]
GATE_ENUM = dict(name="闸门行为", type="enum", storageType="string", values=GATE_MODES, valuesAsFlags=False)


def editor_files(out, definitions, *, act4_instruments=False):
    classes = []
    members_by_kind = {
        "Act4Monolith": [prop("stem_id", "bass"), prop("channel", "")],
        "Act4ChordNode": [prop("channel", "perm_stem_bass"), prop("role", "pedal"),
                          prop("puffer_only", False), prop("hold_seconds", 6.)],
        "Act4EchoRelay": [prop("channel", "perm_stem_perc"), prop("role", "gong"),
                          prop("flight_beats", 2.), prop("sync_beat", 1.), prop("window_beats", .45)],
        "Act4OrganValve": [prop("channel", "perm_stem_lead"), prop("valve_index", 0)],
        "Act4PumpPad": [prop("launch_dx", 0.), prop("launch_dy", -1.), prop("launch_tiles", 9.5),
                        prop("beat_stride", 2), prop("beat_offset", 0.)],
        "Act4PulseBell": [prop("channel", ""), prop("note_index", 0), prop("order_index", 0), prop("beat_stride", 2),
                          prop("beat_offset", 0.), prop("boost_dx", 1.), prop("boost_dy", -.65), prop("boost_tiles", 5.8)],
        "Act4Pulse": [prop("channel", "perm_beat"), prop("score", "call")],
        "AeroBubble": [prop("respawn_seconds", 2.2), prop("bounce_boost", 1.22)],
        "ToggleSwitch": [prop("shot_only", False)],
        "ShrimpDropPlatform": [prop("channel", "shrimp_drop_1"), prop("drop_px", 64.0)],
    }
    for idx,e in enumerate(definitions,1):
        kind = e["identifier"]
        label = NAMES[kind]
        members = []
        for f in e["fieldDefs"]:
            if f["__type"]=="EntityRef":
                members.append(prop("linked_gate_id",0,"object"))
            else:
                value = f["defaultOverride"]["params"][0]
                members.append(prop(f["identifier"], float(value) if f["__type"]=="Float" else value))
        if kind == "PurpleCandle":
            members.extend([prop("indicator_only", False), prop("sync_key", "")])
        if kind == "Gate":
            members += [dict(prop("gate_mode", GATE_MODES[0]), propertyType=GATE_ENUM["name"]), prop("gate_seconds", 2.0)]
        members_by_kind[kind] = members
        classes.append(object_class(idx,label,kind,members))
        w,h = (16,48) if kind=="ExitDoor" else (14,4) if kind=="Plate" else (e["width"],e["height"])
        # 项目类成员使用 propertyType，JSON 模板使用 propertytype。
        template_fields = [dict(prop(m["name"], m["value"], m["type"]), propertytype=m["propertyType"])
                           if "propertyType" in m else m for m in members]
        obj = dict(name=label,type=label,width=w,height=h,properties=template_fields)
        template = dict(type="template",object=obj)
        gid = object_gid(kind,{p["name"]:p["value"] for p in members})
        if gid:
            ref = next(ref for ref in reversed(REFS) if gid>=ref["firstgid"])
            template["tileset"] = dict(firstgid=1,source=f"../tilesets/{Path(ref['source']).name}")
            obj["gid"] = gid-ref["firstgid"]+1
        filename = "房间出口" if kind=="ExitDoor" else label
        write(out/"templates"/(filename+".tj"),template)
    labels = OBJECT_LABELS | ACT4_INSTRUMENT_LABELS if act4_instruments else OBJECT_LABELS
    aliases = {kind:kind for kind in labels}
    aliases.update({label:kind for kind,label in labels.items() if label not in NAMES.values()})
    aliases.update(OBJECT_NAME_ALIASES)
    for name,kind in aliases.items():
        classes.append(object_class(len(classes)+1,name,kind,members_by_kind.get(kind,[])))
    classes.append(dict(id=len(classes)+1, **GATE_ENUM))
    write(out/PROJECT,dict(folders=PROJECT_FOLDERS,extensionsPath=EXTENSIONS,automappingRulesFile="",propertyTypes=classes))


def object_class(catalog_id, name, kind, members):
    return dict(id=catalog_id,name=name,type="class",color=OBJECT_COLORS.get(kind,"#94cfc4"),
                drawFill=kind not in ("Spawn","ExitDoor","DarkPocket","Sunbeam","DesignNote"),
                useAs=["object"],members=members)


def generate(out):
    from doorways import carve, autotile
    from layout import solve
    from overview import render
    project, levels, blueprint = source()
    for name in ("assets","tilesets","示例/01_30房大世界参考","templates"):
        (out/name).mkdir(parents=True, exist_ok=True)
    for path in ATLAS:
        shutil.copyfile(ART/path, out/"assets"/Path(path).name)
    if out.resolve() != HERE:
        for name in PREVIEW_ATLAS:
            shutil.copyfile(HERE/"assets"/name, out/"assets"/name)
        shutil.copytree(HERE/"assets/常用机关", out/"assets/常用机关", dirs_exist_ok=True)
        shutil.copyfile(HERE/"tilesets/常用机关.tsj", out/"tilesets/常用机关.tsj")
    for _,path,_ in (*HEROES,*CREATURES,*EFFECTS):
        shutil.copyfile(ROOT/path,out/"assets"/path.name)
    # 导出时保留手写模板和项目扩展的相对路径。
    if out.resolve() != HERE:
        for folder in AUTHORED_DIRS:
            shutil.copytree(HERE / folder, out / folder, dirs_exist_ok=True,
                            ignore=shutil.ignore_patterns(".DS_Store"))
    editor_files(out,project["defs"]["entities"])
    terrain = next(l for l in project["defs"]["layers"] if l["identifier"] == "Terrain")
    walls, wt = wall_set(terrain["autoRuleGroups"], levels)
    fluids, ft = fluid_set()
    sets = [walls, fluids, props_set()]
    sets.extend(sprite_sets(out/"assets",SETS[3:],VERSION,read(ART/"props/props_sheet.json")["sprites"]))
    for name, sheet in zip(SETS, sets):
        write(out/"tilesets"/(name+".tsj"),sheet)
    maps = {}
    for number, rid in enumerate(IDS, 1):
        level = levels[rid]
        entities = next(l["entityInstances"] for l in level["layerInstances"] if l["__identifier"]=="Entities")
        ids = {e["iid"]:number*1000+i for i,e in enumerate(entities, 1)}
        maps[rid] = make_map(level, (wt, ft), ids)
    boxes = solve(maps, blueprint)
    grids = {rid:next(l["intGridCsv"][:] for l in level["layerInstances"] if l["__identifier"]=="Terrain")
             for rid,level in levels.items()}
    carve(maps,boxes,grids, FIRST[1]+ft[3,1])
    for rid,m in maps.items():
        m["layers"][0]["data"] = autotile(grids[rid],m["width"],m["height"],terrain["autoRuleGroups"],wt)
        target = out / room_rel(rid)
        target.parent.mkdir(parents=True, exist_ok=True)
        write(target, m)
    world = dict(type="world", onlyShowAdjacentMaps=False, maps=[
        dict(fileName=world_room_rel(rid), x=x, y=y, width=w, height=h) for rid,(x,y,w,h) in boxes.items()])
    write(out / WORLD_REL, world)
    render(out, maps, blueprint, boxes, sets)


def restore_firstgids(m):
    # Tiled 重新保存时会按图集大小紧排全局编号。按原图集和局部编号重定位。
    if m["tilesets"] == REFS:
        return False
    expected = {ref["source"]:ref["firstgid"] for ref in REFS}
    refs = m["tilesets"]
    if len(refs)!=len(REFS) or {r.get("source") for r in refs}!=set(expected):
        raise ValueError("地图的外部瓦片集已改变，请核对工程约定的图集")
    previous = sorted(((r["firstgid"],expected[r["source"]]) for r in refs),reverse=True)
    counts = {first:read(HERE/"tilesets"/(name+".tsj"))["tilecount"] for first,name in zip(FIRST,SETS)}

    def remap(raw):
        if raw == 0:
            return 0
        gid = raw & 0x0fffffff
        for old,new in previous:
            if gid>=old and gid-old<counts[new]:
                return (raw & 0xf0000000) | (new+gid-old)
        raise ValueError(f"找不到全局瓦片编号 {gid} 对应的图集")

    for layer in m["layers"]:
        if layer["type"]=="tilelayer":
            if not isinstance(layer["data"],list):
                raise ValueError("请在地图属性中选择 CSV 瓦片层格式后保存")
            layer["data"] = [remap(gid) for gid in layer["data"]]
        for obj in layer.get("objects",[]):
            if "gid" in obj:
                obj["gid"] = remap(obj["gid"])
    m["tilesets"] = REFS
    return True


def restore_types():
    # Tiled 原生保存只保留一个类名。恢复游戏所需的英文标识，保留编辑者的其他改动。
    reverse = {v:k for k,v in NAMES.items()}
    edits = {}
    for rid in IDS:
        path = HERE / room_rel(rid)
        m = read(path)
        dirty = restore_firstgids(m)
        for layer in m["layers"]:
            for obj in layer.get("objects", []):
                label = obj.get("class") or obj.get("type")
                if label in NAMES:
                    label = NAMES[label]
                if label not in reverse:
                    raise ValueError(f"{rid} 对象 {obj['id']} 类别无法识别：{label}")
                if obj.get("type") != reverse[label] or obj.get("class") != label:
                    obj.update(type=reverse[label])
                    obj["class"] = label
                    dirty = True
        if dirty:
            edits[path] = m
    with tempfile.TemporaryDirectory(dir=HERE) as tmp:
        for path, m in edits.items():
            stage = Path(tmp)/path.name
            write(stage, m)
            stage.replace(path)
    print(f"已同步 {len(edits)} 个房间的对象类型与瓦片编号。")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--同步编辑类型", action="store_true", dest="sync", help="仅恢复编辑后房间的中英文对象类型")
    if parser.parse_args().sync:
        restore_types()
    else:
        with tempfile.TemporaryDirectory(prefix=".生成-", dir=HERE) as tmp:
            stage = Path(tmp)
            generate(stage)
            for src in sorted(stage.rglob("*"), key=lambda p:(p.suffix==".world",p)):
                if src.is_file() and src.relative_to(stage).parts[0] not in AUTHORED_DIRS:
                    dest = HERE/src.relative_to(stage)
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    if not dest.exists() or src.read_bytes()!=dest.read_bytes():
                        src.replace(dest)
        print("已生成 Tiled 项目、31 个房间、8 套瓦片、17 个模板和世界总览图。")
