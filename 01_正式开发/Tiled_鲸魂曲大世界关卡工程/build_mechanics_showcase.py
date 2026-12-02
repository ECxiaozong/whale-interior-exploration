#!/usr/bin/env python3
"""生成《鲸魂曲》14 间独立「机制、能力锁与知识锁」展示关与展厅世界索引。"""
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import build_tiled_world as build
from doorways import autotile
from sprite_tiles import object_gid

OUT = HERE / "示例/02_机制与知识锁展厅"
REFS_2 = [dict(firstgid=n, source=f"../../tilesets/{s}.tsj") for n, s in zip(build.FIRST, build.SETS)]


class Room:
    def __init__(self, rid, filename, title, summary, act=1, shader_id=1, bgm="act1_mouth", mirror_y=-1, w=32, h=18):
        self.rid, self.filename, self.title, self.summary = rid, filename, title, summary
        self.act, self.shader_id, self.bgm, self.mirror_y = act, shader_id, bgm, mirror_y
        self.w, self.h = w, h
        self.wall = [0] * (w * h)
        self.fluid = [0] * (w * h)
        self.objs = []
        self._oid = 1
        # 四面 1 格硬骨外框
        self.rect(0, 0, w, 1, 1)
        self.rect(0, h - 1, w, 1, 1)
        self.rect(0, 0, 1, h, 1)
        self.rect(w - 1, 0, 1, h, 1)

    def rect(self, x, y, rw, rh, val):
        for j in range(max(0, y), min(self.h, y + rh)):
            for i in range(max(0, x), min(self.w, x + rw)):
                self.wall[j * self.w + i] = val

    def frect(self, x, y, rw, rh, val):
        for j in range(max(0, y), min(self.h, y + rh)):
            for i in range(max(0, x), min(self.w, x + rw)):
                self.fluid[j * self.w + i] = val

    def ent(self, kind, tx, ty, name="", w=16, h=16, **kwargs):
        oid = self._oid
        self._oid += 1
        label = build.NAMES[kind]
        props = []
        for k, v in kwargs.items():
            t = "object" if k == "linked_gate_id" else None
            props.append(build.prop(k, v, t))
        gid = object_gid(kind, kwargs)
        obj = dict(id=oid, name=name or label, type=kind, **{"class": label},
                   x=tx * 16, y=(ty + 1) * 16 if gid else ty * 16, width=w, height=h,
                   rotation=0, visible=True, properties=props)
        if gid:
            obj["gid"] = gid
        self.objs.append(obj)
        return oid

    def export(self, groups, wt, ft):
        terrain_data = autotile(self.wall, self.w, self.h, groups, wt)
        fluid_tiles = {1: (0, 4), 2: (5, 9), 3: (1, 1), 4: (2, 2), 5: (3, 3), 6: (8, 8)}
        fluid_data = []
        for y in range(self.h):
            for x in range(self.w):
                f = self.fluid[y * self.w + x]
                if not f:
                    fluid_data.append(0)
                else:
                    is_body = 1 if (y > 0 and self.fluid[(y - 1) * self.w + x] == f) else 0
                    fluid_data.append(build.FIRST[1] + fluid_tiles[f][is_body])
        layers = [
            dict(id=1, name="地形墙体", type="tilelayer", visible=True, opacity=1, x=0, y=0,
                 width=self.w, height=self.h, data=terrain_data),
            dict(id=2, name="流体与风道", type="tilelayer", visible=True, opacity=0.78, x=0, y=0,
                 width=self.w, height=self.h, data=fluid_data),
            dict(id=3, name="机关与实体", type="objectgroup", visible=True, opacity=1, x=0, y=0,
                 draworder="topdown", objects=self.objs),
        ]
        props = [
            build.prop("id", self.rid), build.prop("act", self.act), build.prop("bgm_track", self.bgm),
            build.prop("mirror_y", self.mirror_y), build.prop("shader_id", self.shader_id),
            build.prop("showcase_title", self.title), build.prop("showcase_goal", self.summary),
        ]
        return dict(compressionlevel=-1, height=self.h, width=self.w, infinite=False,
                    nextlayerid=4, nextobjectid=self._oid, orientation="orthogonal", renderorder="right-down",
                    tileheight=16, tilewidth=16, type="map", **build.VERSION,
                    properties=props, tilesets=REFS_2, layers=layers)


def build_rooms():
    rooms = []

    # 01 基础移动、跳跃、单向台、推骨箱、吃橘子、鱼骨尖刺、祭坛
    r = Room("G01", "01_基础_移动跳跃与推骨箱吃橘子.tmj", "基础手感与回复",
             "演示 L0 本体 2 格跳、单向骨台、推硬骨箱垫脚、避鱼骨尖刺、吃橘子回血与白骨祭坛存档。", act=1, shader_id=1)
    r.rect(7, 15, 4, 2, 1); r.rect(13, 13, 4, 1, 5); r.rect(19, 11, 5, 1, 5); r.rect(25, 13, 6, 4, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    r.ent("Altar", 4, 16, "存档祭坛", ability="", act=1)
    r.ent("Crate", 6, 16, "可推硬骨箱", channel="demo")
    r.ent("Spike", 12, 16, "危险鱼骨刺1", direction="up"); r.ent("Spike", 13, 16, "危险鱼骨刺2", direction="up")
    r.ent("Orange", 15, 12, "回血红橘子", orange_id="g01_orange_1")
    r.ent("Orange", 27, 12, "终点橘子", orange_id="g01_orange_2")
    rooms.append(r)

    # 02 2x2 四种材质反差实验场 (K2 / K11)
    r = Room("G02", "02_墙面_2x2四种材质反差实验场.tmj", "2×2 四象限墙面材质 (K2/K11)",
             "从左到右并排展示：①硬骨(弹反+可吸) ②软肉(吸震+可吸) ③脆岩/硬壁(虾可碎/弹反) ④黏液软肉(双禁壁)。", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(7, 6, 2, 9, 1)   # ① 硬骨柱
    r.rect(13, 6, 2, 9, 3)  # ② 软肉柱
    r.rect(19, 6, 2, 9, 2)  # ③ 脆岩柱
    r.rect(25, 6, 2, 9, 4)  # ④ 黏液双禁柱
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 16, "手枪虾灵(试射击)", animal="shrimp", is_mirror_reveal=False)
    r.ent("Spirit", 5, 16, "章鱼灵(试扒墙)", animal="octopus", is_mirror_reveal=False)
    r.ent("Orange", 8, 5, "硬骨顶橘子", orange_id="g02_o1"); r.ent("Orange", 14, 5, "软肉顶橘子", orange_id="g02_o2")
    rooms.append(r)

    # 03 手枪虾能力锁 + K1/K3/K4
    r = Room("G03", "03_技能锁_手枪虾破脆岩与8向后坐力.tmj", "手枪虾能力锁 + K1断崖/K3八格跳/K4双墙Z字蹬",
             "先碰虾灵解锁 8 向虾炮：轰碎左侧脆岩门 → 留空中一枪跨 K1 宽断崖 → 右侧硬骨窄井体验 K4 Z 字蹬墙。", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(1, 13, 7, 4, 1); r.rect(7, 8, 1, 5, 2)  # 脆岩封门
    r.rect(15, 13, 5, 4, 1)  # K1 断崖对岸（7 格宽）
    r.rect(23, 4, 1, 11, 1); r.rect(28, 4, 1, 13, 1); r.rect(24, 5, 4, 1, 5)  # K4 硬骨双墙窄井
    r.ent("Spawn", 2, 12, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 12, "解锁手枪虾", animal="shrimp", is_mirror_reveal=False)
    r.ent("Spike", 9, 16, "崖底刺1", direction="up"); r.ent("Spike", 11, 16, "崖底刺2", direction="up"); r.ent("Spike", 13, 16, "崖底刺3", direction="up")
    r.ent("Orange", 25, 4, "Z字井顶橘子", orange_id="g03_top")
    rooms.append(r)

    # 04 K5 一枪双响限时双压板
    r = Room("G04", "04_知识锁K5_一枪双响限时双压板.tmj", "知识锁 K5：一枪双响限时双压板",
             "站在骨箱旁朝右侧压板 B 开枪：骨箱滑 3 格压住 B，同时反冲将自己弹到左侧压板 A，1.5 秒同亮开闸门！", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(24, 1, 2, 11, 1); r.rect(24, 16, 2, 1, 1)  # 门框留 4 格高
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 5, 16, "手枪虾灵", animal="shrimp", is_mirror_reveal=False)
    gid = r.ent("Gate", 24, 12, "双压板联动闸门", w=16, h=64, channel="k5_plates", requires_plates=2)
    r.ent("Plate", 9, 16, "左压板A(人踩)", w=14, h=4, channel="k5_plates", linked_gate_id=gid)
    r.ent("Crate", 14, 16, "硬骨箱(虾打滑3格)", channel="k5_plates")
    r.ent("Plate", 18, 16, "右压板B(箱压)", w=14, h=4, channel="k5_plates", linked_gate_id=gid)
    r.ent("Orange", 28, 16, "门后奖励", orange_id="g04_goal")
    rooms.append(r)

    # 05 K9 盐块溶胃酸抬升浮台
    r = Room("G05", "05_知识锁K9_盐块溶胃酸抬升浮台.tmj", "知识锁 K9：盐块溶胃酸抬升浮台",
             "把高台上的淡白盐块推/打进胃酸槽溶解，联动同 channel 酸液浮台自动上升，护送小河马到达右上高台！", act=2, shader_id=3, bgm="act2_stomach")
    r.rect(1, 12, 8, 5, 1); r.rect(23, 8, 8, 9, 1)
    r.frect(9, 14, 14, 3, 2)  # 胃酸池
    r.ent("Spawn", 2, 11, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 11, "手枪虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Salt", 7, 11, "可溶盐块(推入酸池)", channel="k9_acid")
    r.ent("AcidRaft", 15, 13, "酸液浮台(联动抬升)", w=48, h=16, channel="k9_acid", range_px=64)
    r.ent("Orange", 27, 7, "对岸高台奖励", orange_id="g05_goal")
    rooms.append(r)

    # 06 河豚能力锁 + K6 慢落降落伞叠虾滑翔
    r = Room("G06", "06_技能锁_河豚膨胀与K6慢落滑翔.tmj", "河豚能力锁 + K6 慢落降落伞叠虾滑翔",
             "解锁河豚后按住膨胀变圆进入低重力慢落，并在空中叠加手枪虾横射，滑翔越过 16 格超宽尖刺深渊！", act=3, shader_id=4, bgm="act3_lung")
    r.rect(1, 9, 6, 8, 1); r.rect(24, 11, 7, 6, 1)
    for sx in range(8, 23, 2):
        r.ent("Spike", sx, 16, f"渊底鱼骨刺{sx}", direction="up")
    r.ent("Spawn", 2, 8, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 8, "解锁河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Spirit", 5, 8, "手枪虾灵(叠滑翔)", animal="shrimp", is_mirror_reveal=False)
    r.ent("Orange", 27, 10, "滑翔终点", orange_id="g06_goal")
    rooms.append(r)

    # 07 K7 河豚乘风道与卡窄口
    r = Room("G07", "07_知识锁K7_河豚乘风道与卡窄口.tmj", "知识锁 K7：河豚乘风升空与 1.5×1.5 卡窄口",
             "左侧体验上升风道乘风直冲；右侧体验横向风道与 2 格窄缝中鼓气卡位悬停、无伤避开底部尖刺！", act=3, shader_id=4, bgm="act3_lung")
    r.rect(1, 13, 6, 4, 1); r.rect(11, 7, 6, 1, 5); r.rect(19, 10, 3, 7, 1); r.rect(24, 10, 7, 7, 1)
    r.frect(7, 3, 4, 14, 3)   # 上升风道
    r.frect(11, 4, 12, 3, 5)  # 向右顺风
    r.ent("Spawn", 2, 12, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 12, "河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Spike", 22, 16, "窄缝底刺1", direction="up"); r.ent("Spike", 23, 16, "窄缝底刺2", direction="up")
    r.ent("Orange", 27, 9, "顺风终点", orange_id="g07_goal")
    rooms.append(r)

    return rooms


def build_more_rooms():
    rooms = []

    # 08 K8 深浅清水槽起浮高跃
    r = Room("G08", "08_知识锁K8_深浅清水槽起浮高跃.tmj", "知识锁 K8：深浅水起浮对比（深潜高跃）",
             "左槽浅清水(3 格深)只能跃上低台；右槽深清水(8 格深)沉底后再按河豚膨胀起浮，可直冲上高悬终点台！", act=3, shader_id=4, bgm="act3_lung")
    r.rect(1, 10, 5, 7, 1); r.rect(11, 10, 5, 7, 1); r.rect(24, 5, 7, 12, 1)
    r.rect(6, 14, 5, 3, 1)    # 左槽底垫高（浅水槽 3 格深）
    r.frect(6, 11, 5, 3, 1)   # 浅清水
    r.frect(16, 9, 8, 8, 1)   # 深清水（8 格深）
    r.rect(11, 8, 4, 1, 5)    # 浅水对照低台
    r.ent("Spawn", 2, 9, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 9, "河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Orange", 12, 7, "浅水低台参考", orange_id="g08_low")
    r.ent("Orange", 27, 4, "深水高跃终点", orange_id="g08_high")
    rooms.append(r)

    # 09 章鱼能力锁 + 倒吊天花板 + K10 拉凹槽箱
    r = Room("G09", "09_技能锁_章鱼扒墙倒吊与K10拉凹槽箱.tmj", "章鱼能力锁：扒墙 / 倒吊天花板 / K10 拉凹槽箱",
             "长按章鱼吸附：①贴软肉壁攀爬 → ②翻转 180° 倒吊天花板躲开尖刺坑 → ③把卡在墙角凹槽里的骨箱倒退拉出压板开门！", act=4, shader_id=5, bgm="act4_heart")
    r.rect(1, 12, 5, 5, 1)
    r.rect(8, 5, 2, 12, 3)    # 软肉立柱（虾打吸震，章鱼可扒）
    r.rect(10, 5, 10, 2, 1)   # 可倒吊天花板桥
    r.rect(20, 11, 11, 6, 1)  # 右侧高台 + 贴墙凹槽
    r.rect(28, 7, 3, 4, 1)    # 凹槽顶檐（只能拉不能推）
    for sx in range(11, 19, 2):
        r.ent("Spike", sx, 16, f"天花板下刺{sx}", direction="up")
    r.ent("Spawn", 2, 11, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 11, "解锁章鱼灵", animal="octopus", is_mirror_reveal=False)
    r.ent("Crate", 29, 10, "凹槽骨箱(倒退拉出)", channel="k10_pull")
    gid = r.ent("Gate", 21, 7, "拉箱开门", w=16, h=48, channel="k10_pull", requires_plates=1)
    r.ent("Plate", 24, 10, "单压板", w=14, h=4, channel="k10_pull", linked_gate_id=gid)
    rooms.append(r)

    # 10 K17 章鱼吸牢 + 虾炮后坐力拔重锚
    r = Room("G10", "10_知识锁K17_章鱼吸牢配虾炮拔重锚.tmj", "高光知识锁 K17：章鱼吸牢 + 虾炮爆发拔重锚",
             "巨型生锈重锚卡死气道：单独章鱼拽只晃不动！保持章鱼吸牢重锚不松手，反手开一发手枪虾借后坐力轰然拔出，开门通关！", act=4, shader_id=5, bgm="act4_heart")
    r.rect(22, 1, 2, 11, 1); r.rect(22, 16, 2, 1, 1)
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 5, 16, "章鱼灵", animal="octopus", is_mirror_reveal=False)
    r.ent("Spirit", 7, 16, "手枪虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("HeavyAnchor", 15, 16, "巨型生锈重锚(吸+开枪拔)", channel="k17_anchor", is_final=False)
    r.ent("Gate", 22, 12, "重锚联动主闸门", w=16, h=64, channel="k17_anchor", requires_plates=0)
    r.ent("Orange", 27, 16, "K17 通关奖励", orange_id="g10_goal")
    rooms.append(r)

    # 11 K12 虾光点紫烛开暗室门
    r = Room("G11", "11_知识锁K12_虾光点紫烛开暗室门.tmj", "知识锁 K12：5400°C 虾光点亮 3 盏紫烛开门",
             "进入低能见度暗室：用手枪虾高温闪光依次擦亮高/中/低 3 盏熄灭紫烛，全亮后自动开启右侧通道！", act=5, shader_id=6, bgm="act5_brain")
    r.rect(9, 13, 4, 1, 5); r.rect(15, 9, 4, 1, 5); r.rect(23, 1, 2, 11, 1); r.rect(23, 16, 2, 1, 1)
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 5, 16, "手枪虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("PurpleCandle", 10, 12, "紫烛1", channel="k12_candles")
    r.ent("PurpleCandle", 16, 8, "紫烛2", channel="k12_candles")
    r.ent("PurpleCandle", 20, 16, "紫烛3", channel="k12_candles")
    r.ent("Gate", 23, 12, "三烛联动暗室门", w=16, h=64, channel="k12_candles", requires_plates=0)
    r.ent("Orange", 28, 16, "暗室奖励", orange_id="g11_goal")
    rooms.append(r)

    # 12 K13 大脑镜像隐形真支点
    r = Room("G12", "12_知识锁K13_大脑镜像隐形真支点.tmj", "知识锁 K13：大脑镜像（镜中多出即现实隐形真支点）",
             "设置房间属性 mirror_y=12 + 下方铺镜面水：现实看是断崖，镜中却映出一座发光石桥，壮胆踩上去稳稳过崖！", act=5, shader_id=7, bgm="act5_brain", mirror_y=12)
    r.rect(1, 11, 7, 6, 1); r.rect(24, 11, 7, 6, 1)
    r.frect(8, 12, 16, 5, 6)  # 镜面水
    r.ent("Spawn", 3, 10, "出生点", spawn_id="start")
    r.ent("MirrorBridge", 10, 11, "镜中隐形桥1", w=96, h=16, width_tiles=6)
    r.ent("MirrorBridge", 17, 10, "镜中隐形桥2", w=96, h=16, width_tiles=6)
    r.ent("Spirit", 13, 10, "镜中骷髅伏笔灵", animal="shrimp", is_mirror_reveal=True)
    r.ent("Orange", 27, 10, "彼岸终点", orange_id="g12_goal")
    rooms.append(r)

    # 13 终局氛围与机制：深渊巨眼 + 鲸魂追逐触发 + 断后门
    r = Room("G13", "13_终局机制_深渊巨眼与鲸魂追逐断后门.tmj", "终局演出：深渊巨眼凝视 + 鲸魂追逐 + 三灵断后门",
             "展示背景视线追踪的深渊巨眼、触发大鲸鱼鬼魂追逐的触发器，以及终段三灵体断后门（不收走玩家能力）。", act=6, shader_id=8, bgm="act6_escape")
    r.rect(12, 13, 4, 1, 5); r.rect(19, 11, 5, 1, 5)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    r.ent("AbyssalEye", 10, 6, "暗处凝视巨眼", radius_px=96)
    r.ent("WhaleGhostTrigger", 6, 16, "鲸魂追逐触发器", speed=44.0)
    r.ent("Spirit", 24, 16, "断后章鱼灵", animal="octopus", is_mirror_reveal=False)
    r.ent("HoldoutGate", 26, 16, "三灵断后门", animal="octopus")
    r.ent("Orange", 29, 16, "逃生终点", orange_id="g13_goal")
    rooms.append(r)

    # 14 空白标准房模板（复制到 正式关卡/0x_第x幕/ 立刻开画！）
    r = Room("TEMPLATE", "14_空白标准房模板_复制即画.tmj", "空白标准房模板（32×18）",
             "已配齐 8 套中文瓦片集、3 个标准图层、四面硬骨外框和 1 个出生点。复制到「正式关卡/对应幕/」改名即可直接开画！", act=1, shader_id=1)
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start")
    rooms.append(r)

    return rooms


def main():
    project, levels, _ = build.source()
    terrain = next(l for l in project["defs"]["layers"] if l["identifier"] == "Terrain")
    _, wt = build.wall_set(terrain["autoRuleGroups"], levels)
    _, ft = build.fluid_set()
    OUT.mkdir(parents=True, exist_ok=True)

    all_rooms = build_rooms() + build_more_rooms()
    maps_index = []
    cols = 7
    gap_x, gap_y = 64, 96
    doc_lines = [
        "# 《鲸魂曲》机制、能力锁与知识锁独立展厅（14 间）",
        "",
        "> **用途**：每一间都是独立可看的单屏标准房（`32×18` 格 = `512×288 px`），专门用来展示游戏里的核心机制、墙面反差、三灵能力锁和知识锁怎么在 Tiled 里摆设与连线。",
        "> **怎么看**：双击工程根目录的 **`双击用Tiled打开机制展厅.command`**，或直接在左侧展开 `示例/02_机制与知识锁展厅/` 随便双击任何一间 `.tmj`！",
        "",
        "| 序号 | 文件名 | 展示机制 / 知识锁 | 进房看什么（摆设要点） |",
        "| :---: | :--- | :--- | :--- |",
    ]
    for idx, r in enumerate(all_rooms):
        data = r.export(terrain["autoRuleGroups"], wt, ft)
        build.write(OUT / r.filename, data)
        col, row = idx % cols, idx // cols
        maps_index.append(dict(fileName=r.filename, x=col * (r.w * 16 + gap_x), y=row * (r.h * 16 + gap_y),
                               width=r.w * 16, height=r.h * 16))
        doc_lines.append(f"| **{idx+1:02d}** | `{r.filename}` | **{r.title}** | {r.summary} |")

    build.write(OUT / "机制与知识锁展厅.world", dict(type="world", onlyShowAdjacentMaps=False, maps=maps_index))
    (OUT / "00_机制与知识锁展厅说明.md").write_text("\n".join(doc_lines) + "\n", encoding="utf-8")
    print(f"SHOWCASE_OK: {len(all_rooms)} rooms generated in {OUT}")


if __name__ == "__main__":
    main()
