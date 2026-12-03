#!/usr/bin/env python3
"""生成《鲸魂曲》33 间独立「基础机制 / 能力锁 / K01-K17 知识锁 / 特色谜题」全图鉴展厅。"""
import shutil
import sys
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import build_tiled_world as build
from doorways import autotile
from sprite_tiles import object_gid

OUT = HERE / "示例/02_机制与知识锁展厅"
REFS_3 = [dict(firstgid=n, source=f"../../../tilesets/{s}.tsj") for n, s in zip(build.FIRST, build.SETS)]
REFS_2 = [dict(firstgid=n, source=f"../../tilesets/{s}.tsj") for n, s in zip(build.FIRST, build.SETS)]
FLUID_TILES = {1: (0, 4), 2: (5, 9), 3: (1, 1), 4: (2, 2), 5: (3, 3), 6: (8, 8)}


class Room:
    def __init__(self, cat, rid, filename, title, summary, act=1, shader_id=1, bgm="act1_mouth", mirror_y=-1, w=32, h=18):
        self.cat, self.rid, self.filename, self.title, self.summary = cat, rid, filename, title, summary
        self.act, self.shader_id, self.bgm, self.mirror_y = act, shader_id, bgm, mirror_y
        self.w, self.h = w, h
        self.wall = [0] * (w * h)
        self.fluid = [0] * (w * h)
        self.fake = [0] * (w * h)
        self.objs = []
        self._oid = 1
        self.rect(0, 0, w, 1, 1); self.rect(0, h - 1, w, 1, 1)
        self.rect(0, 0, 1, h, 1); self.rect(w - 1, 0, 1, h, 1)

    def rect(self, x, y, rw, rh, val):
        for j in range(max(0, y), min(self.h, y + rh)):
            for i in range(max(0, x), min(self.w, x + rw)):
                self.wall[j * self.w + i] = val

    def frect(self, x, y, rw, rh, val):
        for j in range(max(0, y), min(self.h, y + rh)):
            for i in range(max(0, x), min(self.w, x + rw)):
                self.fluid[j * self.w + i] = val

    def fakerect(self, x, y, rw, rh, val=1):
        for j in range(max(0, y), min(self.h, y + rh)):
            for i in range(max(0, x), min(self.w, x + rw)):
                self.fake[j * self.w + i] = val

    def ent(self, kind, tx, ty, name="", w=16, h=16, **kwargs):
        oid = self._oid; self._oid += 1
        label = build.NAMES[kind]
        props = [build.prop(k, v, "object" if k == "linked_gate_id" else None) for k, v in kwargs.items()]
        gid = object_gid(kind, kwargs)
        obj = dict(id=oid, name=name or label, type=kind, **{"class": label},
                   x=tx * 16, y=(ty + 1) * 16 if gid else ty * 16, width=w, height=h,
                   rotation=0, visible=True, properties=props)
        if gid:
            obj["gid"] = gid
        self.objs.append(obj)
        return oid

    def export(self, groups, wt, refs=REFS_3):
        class SafeSlots(dict):
            def __missing__(self, key):
                kind, _ = key
                return next(v for (k, _), v in self.items() if k == kind)
        terrain_data = autotile(self.wall, self.w, self.h, groups, SafeSlots(wt))
        fluid_data = [
            0 if not self.fluid[y * self.w + x]
            else build.FIRST[1] + FLUID_TILES[self.fluid[y * self.w + x]][1 if (y > 0 and self.fluid[(y - 1) * self.w + x] == self.fluid[y * self.w + x]) else 0]
            for y in range(self.h) for x in range(self.w)
        ]
        layers = [
            dict(id=1, name="地形墙体", type="tilelayer", visible=True, opacity=1, x=0, y=0, width=self.w, height=self.h, data=terrain_data),
            dict(id=2, name="流体与风道", type="tilelayer", visible=True, opacity=0.78, x=0, y=0, width=self.w, height=self.h, data=fluid_data),
            dict(id=3, name="机关与实体", type="objectgroup", visible=True, opacity=1, x=0, y=0, draworder="topdown", objects=self.objs),
        ]
        next_lid = 4
        if any(self.fake):
            fake_data = autotile(self.fake, self.w, self.h, groups, SafeSlots(wt))
            layers.append(dict(id=4, name="伪装假墙", type="tilelayer", visible=True, opacity=1, x=0, y=0, width=self.w, height=self.h, data=fake_data))
            next_lid = 5
        props = [
            build.prop("id", self.rid), build.prop("act", self.act), build.prop("bgm_track", self.bgm),
            build.prop("mirror_y", self.mirror_y), build.prop("shader_id", self.shader_id),
            build.prop("showcase_title", self.title), build.prop("showcase_goal", self.summary),
        ]
        return dict(compressionlevel=-1, height=self.h, width=self.w, infinite=False,
                    nextlayerid=next_lid, nextobjectid=self._oid, orientation="orthogonal", renderorder="right-down",
                    tileheight=16, tilewidth=16, type="map", **build.VERSION, properties=props, tilesets=refs, layers=layers)


def group_basic_and_skills():
    out = []
    c1 = "01_基础机制与环境墙面"

    # B01 基础跳跃、1格窄道与单向骨台
    r = Room(c1, "B01", "B01_基础移动跳跃与单向骨台.tmj", "L0 基础跳跃 · 1 格窄口 · 单向骨台",
             "演示本体 1×1 钻过 1 格高矮道、2~3 格基准跳，以及可从下往上穿透站立的单向骨台。")
    r.rect(6, 1, 3, 15, 1); r.rect(12, 15, 4, 2, 1); r.rect(18, 13, 5, 1, 5); r.rect(25, 11, 5, 1, 5)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start"); r.ent("Orange", 27, 10, "终点橘子", orange_id="b01_o")
    out.append(r)

    # B02 推骨箱垫脚与障碍阻挡
    r = Room(c1, "B02", "B02_推骨箱垫脚与卡墙边界.tmj", "基础推箱垫脚 & 靠墙阻挡边界",
             "推动硬骨箱贴墙停住当作台阶翻上高台（箱子贴墙不可再推，用来校验物理推动与卡位）。")
    r.rect(16, 13, 15, 4, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start"); r.ent("Crate", 8, 16, "可推硬骨箱", channel="b02")
    r.ent("Orange", 24, 12, "高台奖励", orange_id="b02_o")
    out.append(r)

    # B03 祭坛存档与橘子回血
    r = Room(c1, "B03", "B03_祭坛存档与橘子回血.tmj", "三心血量 · 祭坛存档 · 橘子回血",
             "演示祭坛满血存档复活、踩尖刺扣 1 心返回安全落脚点、吃橘子回 1 心（复活后刷新）。")
    r.rect(10, 14, 4, 3, 1); r.rect(19, 14, 4, 3, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start"); r.ent("Altar", 5, 16, "白骨存档祭坛", ability="", act=1)
    r.ent("Spike", 15, 16, "测试刺1", direction="up"); r.ent("Spike", 17, 16, "测试刺2", direction="up")
    r.ent("Orange", 21, 13, "补血橘子1", orange_id="b03_1"); r.ent("Orange", 27, 16, "补血橘子2", orange_id="b03_2")
    out.append(r)

    # B04 2x2 四象限墙面总览对比
    r = Room(c1, "B04", "B04_2x2四种墙面材质总览对比.tmj", "2×2 四种墙面并排对比",
             "从左到右：①硬骨(弹+吸) ②软肉(不弹+吸) ③脆岩/硬壁(虾碎/弹) ④黏液软肉(不弹+不吸)。", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(7, 6, 2, 9, 1); r.rect(13, 6, 2, 9, 3); r.rect(19, 6, 2, 9, 2); r.rect(25, 6, 2, 9, 4)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 16, "虾灵", animal="shrimp", is_mirror_reveal=False); r.ent("Spirit", 5, 16, "章鱼灵", animal="octopus", is_mirror_reveal=False)
    out.append(r)

    # B05 危险鱼骨刺三向布局
    r = Room(c1, "B05", "B05_危险鱼骨刺_地刺侧刺顶刺.tmj", "危险鱼骨刺：地刺 / 侧刺 / 顶刺",
             "演示不同朝向的尖锐鱼骨刺布局与安全落脚点留白，区分「必伤鱼骨刺」与「可互动骨栓」。", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(10, 12, 3, 5, 1); r.rect(18, 9, 5, 2, 1); r.rect(25, 13, 6, 4, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    r.ent("Spike", 7, 16, "地刺", direction="up"); r.ent("Spike", 13, 14, "侧刺", direction="right")
    r.ent("Spike", 20, 11, "顶刺", direction="down"); r.ent("Orange", 28, 12, "避险终点", orange_id="b05_o")
    out.append(r)

    c2 = "02_三大能力锁与组合用法"

    # S01 手枪虾能力锁
    r = Room(c2, "S01", "S01_手枪虾能力锁_8向后坐力与破脆岩.tmj", "能力锁 ①：手枪虾（破脆岩 + 8 向反冲）",
             "获得手枪虾后轰碎面前脆岩封墙，并在空中开一枪借后坐力跳过 5 格深坑。", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(1, 13, 9, 4, 1); r.rect(9, 8, 1, 5, 2); r.rect(16, 12, 15, 5, 1)
    r.ent("Spawn", 2, 12, "出生点", spawn_id="start"); r.ent("Spirit", 5, 12, "解锁手枪虾", animal="shrimp", is_mirror_reveal=False)
    r.ent("Spike", 11, 16, "沟底刺1", direction="up"); r.ent("Spike", 13, 16, "沟底刺2", direction="up")
    r.ent("Orange", 25, 11, "终点橘子", orange_id="s01_o")
    out.append(r)

    # S02 河豚能力锁
    r = Room(c2, "S02", "S02_河豚能力锁_膨胀变大与慢落浮力.tmj", "能力锁 ②：河豚（1.5×1.5 膨胀 + 浮力 + 慢落）",
             "先钻过左侧 1 格窄道（膨胀后过不去），再跳入清水池变河豚自动上浮，顺风慢落到达对岸。", act=3, shader_id=4, bgm="act3_lung")
    r.rect(6, 1, 2, 15, 1); r.rect(1, 14, 10, 3, 1); r.frect(11, 11, 9, 6, 1); r.rect(20, 10, 11, 7, 1)
    r.ent("Spawn", 2, 13, "出生点", spawn_id="start"); r.ent("Spirit", 9, 13, "解锁河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Orange", 26, 9, "终点橘子", orange_id="s02_o")
    out.append(r)

    # S03 章鱼能力锁
    r = Room(c2, "S03", "S03_章鱼能力锁_竖直扒墙与180度倒吊.tmj", "能力锁 ③：章鱼（竖直扒墙 + 180° 倒吊天花板）",
             "获得章鱼吸附后沿软肉竖墙爬升，翻上天花板倒吊跨越尖刺海。", act=4, shader_id=5, bgm="act4_heart")
    r.rect(7, 5, 2, 12, 3); r.rect(9, 5, 13, 2, 1); r.rect(23, 11, 8, 6, 1)
    for sx in range(10, 22, 2):
        r.ent("Spike", sx, 16, f"倒吊区刺{sx}", direction="up")
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start"); r.ent("Spirit", 5, 16, "解锁章鱼灵", animal="octopus", is_mirror_reveal=False)
    r.ent("Orange", 27, 10, "终点橘子", orange_id="s03_o")
    out.append(r)

    # S04 组合：河豚 + 虾
    r = Room(c2, "S04", "S04_双能力组合_河豚加虾空中校正.tmj", "组合技 ①：河豚慢落 + 手枪虾横飘校正",
             "在上升气流中膨胀飘起，靠手枪虾（0.75 倍反冲）在空中横移精准落上侧边悬空台。", act=3, shader_id=4, bgm="act3_lung")
    r.frect(6, 3, 5, 14, 3); r.rect(17, 7, 5, 1, 5); r.rect(25, 9, 6, 8, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 16, "河豚灵", animal="puffer", is_mirror_reveal=False); r.ent("Spirit", 5, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Orange", 19, 6, "中转台", orange_id="s04_1"); r.ent("Orange", 28, 8, "终点", orange_id="s04_2")
    out.append(r)

    # S05 组合：章鱼 + 虾弹射
    r = Room(c2, "S05", "S05_双能力组合_章鱼扒墙蓄势虾弹射.tmj", "组合技 ②：章鱼贴墙定身 + 手枪虾定向弹射",
             "章鱼稳稳扒住软肉高柱定住位置，瞄准斜下方开虾枪爆发脱吸，直飞对岸高位台！", act=4, shader_id=5, bgm="act4_heart")
    r.rect(8, 4, 2, 13, 3); r.rect(21, 6, 10, 11, 1)
    for sx in range(11, 20, 2):
        r.ent("Spike", sx, 16, f"深渊刺{sx}", direction="up")
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 16, "章鱼灵", animal="octopus", is_mirror_reveal=False); r.ent("Spirit", 6, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Orange", 26, 5, "高台终点", orange_id="s05_o")
    out.append(r)

    return out


def group_knowledge_1_to_11():
    out = []
    c3 = "03_十七大知识锁_K01至K17"

    # K01 断崖留空中一枪
    r = Room(c3, "K01", "K01_断崖留空中一枪.tmj", "知识锁 K01：断崖留空中一枪",
             "出口比入口低：一离地就开枪会差半步！先自然走下断崖，降到与对岸齐平时再补唯一的空中一枪横穿。", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(1, 7, 8, 10, 1); r.rect(20, 12, 11, 5, 1)
    for sx in range(10, 19, 2): r.ent("Spike", sx, 16, f"崖底刺{sx}", direction="up")
    r.ent("Spawn", 3, 6, "高位出生点", spawn_id="start"); r.ent("Spirit", 6, 6, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Orange", 25, 11, "低位对岸终点", orange_id="k01_o")
    out.append(r)

    # K02 硬骨强反冲 vs 软肉吸能
    r = Room(c3, "K02", "K02_硬骨强反冲对比软肉吸能.tmj", "知识锁 K02：硬骨强反冲 vs 软肉吸能",
             "左井软肉壁打上去像打棉花弹不起来；右井硬骨壁震出强反冲一枪上台！直观建立材质记忆。", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(7, 8, 2, 9, 3); r.rect(13, 10, 3, 7, 3)   # 左软肉对照
    r.rect(20, 8, 2, 9, 1); r.rect(26, 9, 5, 8, 1)   # 右硬骨借力
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start"); r.ent("Spirit", 4, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Orange", 28, 8, "硬骨借力高台", orange_id="k02_o")
    out.append(r)

    # K03 打硬地 + 打空气 = 8 格大跳
    r = Room(c3, "K03", "K03_打硬地加打空气八格大跳.tmj", "知识锁 K03：打硬地(5格) + 打空气(3格) = 8 格大跳",
             "左侧 6 格高台普通跳+空气即可上；右侧 8 格孤台必须先原地向下打硬地起跳，再到最高点补空中一枪！", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(8, 11, 5, 1, 5); r.rect(20, 8, 8, 1, 5)
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start"); r.ent("Spirit", 5, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Orange", 10, 10, "6格常规台", orange_id="k03_6"); r.ent("Orange", 24, 7, "8格知识锁孤台", orange_id="k03_8")
    out.append(r)

    # K04 硬骨双墙 Z 字连续蹬墙
    r = Room(c3, "K04", "K04_硬骨双墙Z字连续蹬墙.tmj", "知识锁 K04：硬骨双墙 Z 字连续蹬墙",
             "两面惨白硬骨构成 4 格宽竖井且无任何落脚点：左右交替斜射硬骨墙连续反冲直上井顶！", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(12, 3, 2, 12, 1); r.rect(18, 3, 2, 14, 1); r.rect(20, 4, 11, 13, 1)
    r.ent("Spawn", 4, 16, "出生点", spawn_id="start"); r.ent("Spirit", 7, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Orange", 25, 3, "井顶捷径", orange_id="k04_o")
    out.append(r)

    # K05 一枪双响限时双压板
    r = Room(c3, "K05", "K05_一枪双响限时双压板.tmj", "知识锁 K05：一枪双响（无延时双压板）",
             "站在骨箱旁朝右压板 B 开枪：骨箱滑 3 格压 B，同时后坐力将你反向弹上左压板 A，瞬间同亮开门！", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(24, 1, 2, 11, 1); r.rect(24, 16, 2, 1, 1)
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start"); r.ent("Spirit", 5, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    gid = r.ent("Gate", 24, 12, "一枪双响闸门", w=16, h=64, channel="k05", requires_plates=2)
    r.ent("Plate", 9, 16, "左压板A(人反冲落点)", w=14, h=4, channel="k05", linked_gate_id=gid)
    r.ent("Crate", 14, 16, "硬骨箱", channel="k05")
    r.ent("Plate", 18, 16, "右压板B(箱滑落点)", w=14, h=4, channel="k05", linked_gate_id=gid)
    r.ent("Orange", 28, 16, "门后奖励", orange_id="k05_o")
    out.append(r)

    # K06 河豚慢落降落伞叠虾跨深渊
    r = Room(c3, "K06", "K06_河豚慢落降落伞叠虾跨深渊.tmj", "知识锁 K06：河豚慢落降落伞 + 叠虾横滑翔",
             "16 格超宽无风深渊，普通跳+虾远不够对岸！滞空膨胀进入低重力慢落，同时反向开虾炮横漂过渊。", act=3, shader_id=4, bgm="act3_lung")
    r.rect(1, 8, 6, 9, 1); r.rect(24, 11, 7, 6, 1)
    for sx in range(8, 23, 2): r.ent("Spike", sx, 16, f"渊底刺{sx}", direction="up")
    r.ent("Spawn", 2, 7, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 7, "河豚灵", animal="puffer", is_mirror_reveal=False); r.ent("Spirit", 5, 7, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Orange", 27, 10, "滑翔彼岸", orange_id="k06_o")
    out.append(r)

    # K07 河豚 1.5x1.5 卡窄口与三通堵风
    r = Room(c3, "K07", "K07_河豚1点5倍卡窄口与三通堵风.tmj", "知识锁 K07：河豚 1.5×1.5 卡窄口 / 三通堵风口",
             "利用膨胀 1.5×1.5 体型卡在 2 格窄缝中无伤悬停避开底部毒刺，并借侧向三通气流冲上高台。", act=3, shader_id=4, bgm="act3_lung")
    r.rect(1, 11, 7, 6, 1); r.rect(10, 11, 5, 6, 1); r.rect(19, 11, 4, 6, 1); r.rect(25, 6, 6, 11, 1)
    r.frect(15, 3, 4, 14, 3); r.frect(19, 4, 6, 3, 5)
    r.ent("Spawn", 2, 10, "出生点", spawn_id="start"); r.ent("Spirit", 5, 10, "河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Spike", 8, 16, "窄口底刺1", direction="up"); r.ent("Spike", 9, 16, "窄口底刺2", direction="up")
    r.ent("Orange", 28, 5, "气流高台", orange_id="k07_o")
    out.append(r)

    # K08 深浅清水槽起浮高跃对比
    r = Room(c3, "K08", "K08_深浅清水槽起浮高跃对比.tmj", "知识锁 K08：深浅水起浮（深潜高跃）",
             "左槽浅清水(3 格深)只能跃上低台；右槽深清水(9 格深)沉到底再变河豚起浮，像水下气球冲上高悬台！", act=3, shader_id=4, bgm="act3_lung")
    r.rect(1, 10, 5, 7, 1); r.rect(11, 10, 5, 7, 1); r.rect(24, 5, 7, 12, 1); r.rect(6, 14, 5, 3, 1); r.rect(11, 8, 4, 1, 5)
    r.frect(6, 11, 5, 3, 1); r.frect(16, 8, 8, 9, 1)
    r.ent("Spawn", 2, 9, "出生点", spawn_id="start"); r.ent("Spirit", 4, 9, "河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Orange", 12, 7, "浅水低台", orange_id="k08_low"); r.ent("Orange", 27, 4, "深水高跃台", orange_id="k08_high")
    out.append(r)

    # K09 盐块溶胃酸抬升浮台
    r = Room(c3, "K09", "K09_盐块溶胃酸抬升浮台.tmj", "知识锁 K09：可溶盐块抬升胃酸浮板",
             "胃酸浮台卡在低位够不到右上高台：把左侧多孔淡白盐块推/打进胃酸溶解，浮台自动上升！", act=2, shader_id=3, bgm="act2_stomach")
    r.rect(1, 12, 8, 5, 1); r.rect(23, 8, 8, 9, 1); r.frect(9, 14, 14, 3, 2)
    r.ent("Spawn", 2, 11, "出生点", spawn_id="start"); r.ent("Spirit", 4, 11, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Salt", 7, 11, "可溶盐块", channel="k09"); r.ent("AcidRaft", 15, 13, "胃酸浮台", w=48, h=16, channel="k09", range_px=64)
    r.ent("Orange", 27, 7, "高台终点", orange_id="k09_o")
    out.append(r)

    # K10 章鱼拉凹槽箱与拔弹性骨栓
    r = Room(c3, "K10", "K10_章鱼拉凹槽箱与拔弹性骨栓.tmj", "知识锁 K10：章鱼倒退拉凹槽箱 & 拔弹性骨栓",
             "墙角凹槽里的硬骨箱推不动，必须用章鱼吸住倒退拉出来压住压板，打开气道或闸门！", act=4, shader_id=5, bgm="act4_heart")
    r.rect(1, 11, 22, 6, 1); r.rect(26, 7, 5, 4, 1); r.rect(23, 11, 8, 6, 1)
    r.ent("Spawn", 3, 10, "出生点", spawn_id="start"); r.ent("Spirit", 6, 10, "章鱼灵", animal="octopus", is_mirror_reveal=False)
    gid = r.ent("Gate", 12, 7, "凹槽拉箱闸门", w=16, h=48, channel="k10", requires_plates=1)
    r.ent("Plate", 18, 10, "拉箱目标压板", w=14, h=4, channel="k10", linked_gate_id=gid)
    r.ent("Crate", 28, 10, "凹槽骨箱(只能拉)", channel="k10")
    out.append(r)

    # K11 黏液软肉双禁壁破局
    r = Room(c3, "K11", "K11_黏液软肉双禁壁立体破局.tmj", "知识锁 K11：黏液软肉双禁壁（虾不弹 + 章鱼不吸）",
             "中央高墙覆满黏液软肉：虾打不动、章鱼吸不住！观察左侧上升气流，切河豚乘风越顶破局。", act=4, shader_id=5, bgm="act4_heart")
    r.rect(14, 6, 3, 11, 4); r.frect(8, 3, 4, 14, 3); r.rect(23, 11, 8, 6, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("Spirit", 5, 16, "章鱼灵", animal="octopus", is_mirror_reveal=False)
    r.ent("Spirit", 6, 16, "河豚灵(正解)", animal="puffer", is_mirror_reveal=False)
    r.ent("Orange", 27, 10, "越顶终点", orange_id="k11_o")
    out.append(r)

    return out


def group_knowledge_12_to_17_and_specials():
    out = []
    c3 = "03_十七大知识锁_K01至K17"

    # K12 贴近虾光点亮三盏紫烛开暗室
    r = Room(c3, "K12", "K12_贴近虾光点亮三盏紫烛开暗室.tmj", "知识锁 K12：贴近紫烛借 5400°C 枪口闪光点燃",
             "非远程弹丸点烛！必须靠近每盏熄灭紫烛，用枪口瞬间高温闪光逐一点亮照亮暗室并开门。", act=5, shader_id=6, bgm="act5_brain")
    r.rect(9, 13, 4, 1, 5); r.rect(15, 9, 4, 1, 5); r.rect(23, 1, 2, 11, 1); r.rect(23, 16, 2, 1, 1)
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start"); r.ent("Spirit", 5, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("PurpleCandle", 10, 12, "紫烛1", channel="k12"); r.ent("PurpleCandle", 16, 8, "紫烛2", channel="k12"); r.ent("PurpleCandle", 20, 16, "紫烛3", channel="k12")
    r.ent("Gate", 23, 12, "三烛暗室门", w=16, h=64, channel="k12", requires_plates=0)
    r.ent("Orange", 28, 16, "暗室奖励", orange_id="k12_o")
    out.append(r)

    # K13 大脑镜像：镜中多出即现实隐形支点
    r = Room(c3, "K13", "K13_大脑镜像_镜中多出即现实隐形支点.tmj", "知识锁 K13：同屏上下镜像（镜中多出即现实真支点）",
             "设置房间属性 mirror_y=12 + 下方铺镜面水：现实看是断崖，镜中有发光石桥，壮胆迈步即可踩实！", act=5, shader_id=7, bgm="act5_brain", mirror_y=12)
    r.rect(1, 11, 7, 6, 1); r.rect(24, 11, 7, 6, 1); r.frect(8, 12, 16, 5, 6)
    r.ent("Spawn", 3, 10, "出生点", spawn_id="start")
    r.ent("MirrorBridge", 10, 11, "镜中隐形桥1", w=96, h=16, width_tiles=6); r.ent("MirrorBridge", 17, 10, "镜中隐形桥2", w=96, h=16, width_tiles=6)
    r.ent("Spirit", 13, 10, "镜中骷髅伏笔灵", animal="shrimp", is_mirror_reveal=True)
    r.ent("Orange", 27, 10, "镜像彼岸", orange_id="k13_o")
    out.append(r)

    # K14 隐藏无碰撞假墙与橘子微光线索
    r = Room(c3, "K14", "K14_隐藏无碰撞假墙与橘子微光线索.tmj", "知识锁 K14：隐藏无碰撞假墙（伪装假墙层自动半透明！）",
             "右侧墙口铺有「伪装假墙」图层：看起来像实墙但完全无碰撞，走过去自动半透明显露里面的隐藏橘子！", act=1, shader_id=1)
    r.rect(1, 14, 18, 3, 1); r.rect(19, 1, 2, 10, 1); r.rect(19, 14, 12, 3, 1); r.rect(21, 9, 10, 1, 1)
    r.fakerect(19, 10, 12, 4, 1)  # 无碰撞伪装假墙盖住右侧密室！
    r.ent("Spawn", 3, 13, "出生点", spawn_id="start")
    r.ent("Orange", 25, 13, "假墙内隐藏橘子1", orange_id="k14_1"); r.ent("Orange", 28, 13, "假墙内隐藏橘子2", orange_id="k14_2")
    out.append(r)

    # K15 河豚撑开柔性肉瓣狭口（留存创意示范）
    r = Room(c3, "K15", "K15_河豚撑开柔性肉瓣狭口.tmj", "知识锁 K15（备选创意）：河豚膨胀撑开柔性狭口",
             "12/2 会议暂存点子示范：小河马钻入两块柔软肉瓣夹缝中，变河豚 1.5×1.5 撑开肉壁或顶起上方物件。", act=3, shader_id=4, bgm="act3_lung")
    r.rect(11, 1, 3, 11, 3); r.rect(16, 1, 3, 11, 3); r.rect(11, 14, 8, 3, 3); r.rect(23, 10, 8, 7, 1)
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start"); r.ent("Spirit", 6, 16, "河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Crate", 14, 13, "可被托举物件", channel="k15"); r.ent("Orange", 27, 9, "撑开后通路", orange_id="k15_o")
    out.append(r)

    # K16 章鱼抓箱 + 虾横弹运箱过沟
    r = Room(c3, "K16", "K16_章鱼抓箱加虾横弹运箱过沟.tmj", "知识锁 K16：章鱼吸箱 + 手枪虾反冲带箱飞过沟",
             "单推箱会掉进刺坑！用章鱼吸牢骨箱不松手，反手开虾枪把人带箱子一起横弹过坑压住对岸压板开门！", act=4, shader_id=5, bgm="act4_heart")
    r.rect(1, 12, 10, 5, 1); r.rect(17, 12, 14, 5, 1); r.rect(26, 1, 2, 7, 1)
    for sx in range(12, 16): r.ent("Spike", sx, 16, f"运箱沟刺{sx}", direction="up")
    r.ent("Spawn", 2, 11, "出生点", spawn_id="start")
    r.ent("Spirit", 4, 11, "章鱼灵", animal="octopus", is_mirror_reveal=False); r.ent("Spirit", 6, 11, "虾灵", animal="shrimp", is_mirror_reveal=False)
    gid = r.ent("Gate", 26, 8, "运箱压板闸门", w=16, h=64, channel="k16", requires_plates=1)
    r.ent("Crate", 9, 11, "带飞骨箱", channel="k16"); r.ent("Plate", 21, 11, "对岸压板", w=14, h=4, channel="k16", linked_gate_id=gid)
    r.ent("Orange", 29, 11, "运箱奖励", orange_id="k16_o")
    out.append(r)

    # K17 章鱼吸牢 + 虾炮爆发拔重锚（王牌高光！）
    r = Room(c3, "K17", "K17_章鱼吸牢配虾炮爆发拔重锚.tmj", "王牌高光 K17：章鱼吸牢 + 虾炮爆发拔重锚",
             "生锈巨锚单用章鱼拽只晃不动！保持章鱼吸牢不松手，反手开一发手枪虾借后坐力轰然拔起，打开主闸门！", act=4, shader_id=5, bgm="act4_heart")
    r.rect(22, 1, 2, 11, 1); r.rect(22, 16, 2, 1, 1)
    r.ent("Spawn", 3, 16, "出生点", spawn_id="start")
    r.ent("Spirit", 5, 16, "章鱼灵", animal="octopus", is_mirror_reveal=False); r.ent("Spirit", 7, 16, "虾灵", animal="shrimp", is_mirror_reveal=False)
    r.ent("HeavyAnchor", 15, 16, "巨型生锈重锚", channel="k17", is_final=False)
    r.ent("Gate", 22, 12, "重锚联动闸门", w=16, h=64, channel="k17", requires_plates=0)
    r.ent("Orange", 27, 16, "K17 奖励", orange_id="k17_o")
    out.append(r)

    c4 = "04_特殊机关与会议新创意"

    # P01 延时双压板推箱跑酷
    r = Room(c4, "P01", "P01_延时双压板推箱跑酷.tmj", "特色机关 ①：1.5 秒延时双压板（离板保持余量）",
             "区别于 K5 一枪双响：踩下近压板 A 后有 1.5 秒保持余量，趁倒计时未灭冲去压下远处 B 开闸门。", act=2, shader_id=2, bgm="act2_stomach")
    r.rect(24, 1, 2, 11, 1); r.rect(24, 16, 2, 1, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start")
    gid = r.ent("Gate", 24, 12, "延时双板闸门", w=16, h=64, channel="p01", requires_plates=2)
    r.ent("Plate", 8, 16, "延时压板A", w=14, h=4, channel="p01", linked_gate_id=gid)
    r.ent("Plate", 18, 16, "延时压板B", w=14, h=4, channel="p01", linked_gate_id=gid)
    r.ent("Orange", 28, 16, "跑酷终点", orange_id="p01_o")
    out.append(r)

    # P02 逆向呼吸风房（12/2 会议新点子）
    r = Room(c4, "P02", "P02_逆向呼吸风房_限制河豚常驻.tmj", "12/2 会议创意：逆风走廊（限制河豚一直膨胀）",
             "向左强逆风区：只要变河豚膨胀就会被立刻吹回起点！逼玩家收起膨胀贴地疾走，到末端上升风再切回河豚。", act=3, shader_id=4, bgm="act3_lung")
    r.frect(7, 11, 14, 6, 4); r.frect(22, 4, 4, 13, 3); r.rect(26, 6, 5, 11, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start"); r.ent("Spirit", 4, 16, "河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Orange", 28, 5, "逆风终点", orange_id="p02_o")
    out.append(r)

    # P03 推箱入水抬高水位（12/2 会议新点子）
    r = Room(c4, "P03", "P03_推箱入水抬高水位.tmj", "12/2 会议创意：推重箱入清水槽抬升水位 / 垫底",
             "把高台上的两个骨箱推入水潭抬高水位（或垫高落脚点），再切河豚借水位跃上右侧高悬出口。", act=3, shader_id=4, bgm="act3_lung")
    r.rect(1, 11, 9, 6, 1); r.frect(10, 12, 11, 5, 1); r.rect(21, 7, 10, 10, 1)
    r.ent("Spawn", 2, 10, "出生点", spawn_id="start"); r.ent("Spirit", 4, 10, "河豚灵", animal="puffer", is_mirror_reveal=False)
    r.ent("Crate", 7, 10, "入水骨箱1", channel="p03"); r.ent("Crate", 9, 10, "入水骨箱2", channel="p03")
    r.ent("Orange", 26, 6, "高悬出口", orange_id="p03_o")
    out.append(r)

    # P04 口腔封口门牙与胃酸滴落险区
    r = Room(c4, "P04", "P04_口腔上下牙闸与酸雨险情.tmj", "特色险情：封口门牙时间窗 & 胃酸险区",
             "展示第 1 幕口腔「封口门牙」瓦片造型与第 2 幕胃酸池/高空落酸通道，方便美术与策划对齐危险可读性。", act=1, shader_id=3)
    r.rect(8, 1, 5, 1, 6); r.rect(15, 1, 5, 1, 6); r.rect(10, 11, 4, 1, 5); r.frect(10, 15, 11, 2, 2); r.rect(23, 12, 8, 5, 1)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start"); r.ent("Altar", 5, 16, "安全祭坛", ability="", act=1)
    r.ent("Orange", 27, 11, "通过牙闸", orange_id="p04_o")
    out.append(r)

    # P05 深渊巨眼 + 鲸魂追逐 + 三灵断后门
    r = Room(c4, "P05", "P05_深渊巨眼_鲸魂追逐与三灵断后门.tmj", "终局演出：暗处巨眼凝视 + 鲸魂追逐 + 三灵断后",
             "展示暗处视线追踪的深渊巨眼、触碰即唤出鲸鱼鬼魂追逐的触发器，以及三灵体断后门（保留玩家三能力）。", act=6, shader_id=8, bgm="act6_escape")
    r.rect(12, 13, 4, 1, 5); r.rect(19, 11, 5, 1, 5)
    r.ent("Spawn", 2, 16, "出生点", spawn_id="start"); r.ent("AbyssalEye", 10, 6, "暗处凝视巨眼", radius_px=96)
    r.ent("WhaleGhostTrigger", 6, 16, "鲸魂追逐触发器", speed=44.0)
    r.ent("Spirit", 24, 16, "断后章鱼灵", animal="octopus", is_mirror_reveal=False)
    r.ent("HoldoutGate", 26, 16, "三灵断后门", animal="octopus"); r.ent("Orange", 29, 16, "逃生终点", orange_id="p05_o")
    out.append(r)

    return out


def main():
    import sys
    protected = [OUT / "04_特殊机关与会议新创意" / name for name in (
        "M10_枪口闪光探暗刺短廊.tmj",
        "M11_轰飞压板骨箱关门挡鲸魂.tmj",
        "M12_不碎光滑硬壁正交矩阵对比关.tmj",
        "M13_蓝眼泪与电水母深海生态展厅.tmj",
        "M14_移镜窥隙与镜像替身展厅.tmj",
    )]
    if any(p.exists() for p in protected) and "--force-overwrite-custom" not in sys.argv:
        raise SystemExit(
            "安全中止：检测到手工新增/精修的展厅关卡（M10/M11/M12 等）。"
            "直接重建会清空该目录！如确需强制覆盖，请显式传入 --force-overwrite-custom。"
        )
    project, levels, _ = build.source()
    terrain = next(l for l in project["defs"]["layers"] if l["identifier"] == "Terrain")
    _, wt = build.wall_set(terrain["autoRuleGroups"], levels)
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True, exist_ok=True)

    all_rooms = group_basic_and_skills() + group_knowledge_1_to_11() + group_knowledge_12_to_17_and_specials()
    cats = ["01_基础机制与环境墙面", "02_三大能力锁与组合用法", "03_十七大知识锁_K01至K17", "04_特殊机关与会议新创意"]
    row_offsets = {cats[0]: 0, cats[1]: 1, cats[2]: 2, cats[3]: 4}  # K01-K17 占第 2、3 两行（每行最多 9 间）
    cat_counts = {c: 0 for c in cats}

    maps_index = []
    gap_x, gap_y = 64, 96
    doc_lines = [
        "# 《鲸魂曲》全机制 · 能力锁 · K01–K17 知识锁独立展厅（共 32 间 + 1 空白模板）",
        "",
        "> **一题一关、绝不混塞！** 每一间都是独立可看、可直接进 Godot 验证的 `32×18` 单屏展厅。",
        "> **一键打开**：双击根目录 **`双击用Tiled打开机制展厅.command`**，缩小视角就能看到 4 大排整整齐齐的全机制画廊墙！",
        "",
    ]
    current_cat = None
    for r in all_rooms:
        rel = f"{r.cat}/{r.filename}"
        dest = OUT / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        build.write(dest, r.export(terrain["autoRuleGroups"], wt, refs=REFS_3))

        idx_in_cat = cat_counts[r.cat]
        cat_counts[r.cat] += 1
        row = row_offsets[r.cat] + (idx_in_cat // 9)
        col = idx_in_cat % 9
        maps_index.append(dict(fileName=rel, x=col * (r.w * 16 + gap_x), y=row * (r.h * 16 + gap_y),
                               width=r.w * 16, height=r.h * 16))
        if r.cat != current_cat:
            current_cat = r.cat
            doc_lines += ["", f"## 📁 `{r.cat}/`", "", "| 编号 | 文件名 | 展示主题 | 进房看什么（摆设与玩法要点） |", "| :---: | :--- | :--- | :--- |"]
        doc_lines.append(f"| **{r.rid}** | `{r.filename}` | **{r.title}** | {r.summary} |")

    build.write(OUT / "机制与知识锁展厅.world", dict(type="world", onlyShowAdjacentMaps=False, maps=maps_index))
    (OUT / "00_机制与知识锁展厅说明.md").write_text("\n".join(doc_lines) + "\n", encoding="utf-8")
    print(f"SHOWCASE_FULL_OK: {len(all_rooms)} showcase rooms + 1 formal blank template generated!")


if __name__ == "__main__":
    main()
