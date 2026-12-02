#!/usr/bin/env python3
"""python3 本脚本：只读验收。--render：从同目录 JSON 重建两份关卡 Markdown。"""
import argparse
from collections import Counter, defaultdict, deque
import json
import math
from pathlib import Path
import runpy
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
TECH = ROOT / "99_历史归档与废弃原型/技术验证_Godot与数值标定"
AUDIO = ROOT / "02_权威美术与音频资产/音频与原声带包"
BOOK = HERE / "01_30房完整策划蓝图_飞书直贴版.md"
ATLAS = HERE / "00_全图宏观拓扑与六幕节奏总表.md"
FIELDS = ("purpose", "knowledge", "view", "safety", "mechanics", "reward", "connections")
TITLES = ("房间目的", "核心知识点", "第一眼视野", "安全区与复位", "机关与格距", "奖励与环境叙事", "出入口与倒放")
STAGES = ("空手", "虾", "河豚", "章鱼", "K17")
MATS = {"#": "硬糙·钙化骨", ":": "软糙·肉褶", "=": "硬滑·釉骨", "%": "软滑·黏液"}
LEGEND = "ASCII 侧剖，横向按行进顺序压缩，回程图可向左读。I 入口，E 出口，s 可登记落脚，# 硬糙，: 软糙，= 硬滑，% 软滑，^ 鱼骨，~ 胃酸，w 清水，> / u 气流，o 橘子，A 祭坛，* 机关，b 箱/盐，p 压板，c 烛，? 可穿前景，m 镜线，+ 镜中支点，H 鲸魂头，/ 支路。每幅均为拓扑草图，施工长度以第 5 问为准。"
RULES = "A/D 移动、Space 跳，鼠标八向虾枪，E 切河豚，Shift 长按章鱼。鼓起只叠虾；先收身再吸附。满血 3 心，按半心结算。刺坑/酸伤回本人已踩稳的上一安全面，侧刺只向来路轻弹；0.8 秒无敌期不登记新锚点、不跨机关碰撞。落空或吹落无伤。R 保持当前血量，复原未解箱、计时与临时机关，保留能力、打通的捷径、重栓、已吃橘子及剧情。归零/致命挤压回最近激活的祭坛满血，首次激活前用本房出生点。"
SCALE = "单位为格（16 px），物理步长 1/60 秒。净沟从内缘量，台高从脚底量。跳沟按落台标高重算交点 X，扣两岸各 0.5 与输入 0.5；高台另留 ≥0.5 竖向余量。优先用宽单向台承接高跃，头顶留足对应峰高加身高。图上未列动作的连接均铺连续地面，沟宽/必攀高度/水深/风柱默认 0。房间外框为给定尺寸的封闭边界，墙高指可交互段。"
def read(path):
    return json.loads(path.read_text(encoding="utf-8"))

def check(ok, message):
    if not ok:
        raise ValueError(message)

def rid(n):
    return f"R{n:02d}"

def stage(n):
    return sum(n >= x for x in (5, 11, 17, 20))

def act(n):
    return 1 + sum(n >= x for x in (5, 11, 17, 22, 27))

def load_sources():
    p = read(TECH / "physics_calibrated.json")
    sim = runpy.run_path(str(TECH / "simulate_physics.py"))
    check(p == sim["CFG"] and (p["simulation_hz"], p["tile_px"]) == (60, 16), "标定版本或单位不符")
    return p, sim

P, SIM = load_sources()
H = P["simulation_hz"]
C = P["calibration"]
PAD = 2*C["ledge_inset_tiles"] + C["timing_margin_tiles"]
V = C["timing_margin_tiles"]

def require_cap(value, cap, reserve, label):
    check(value + reserve <= cap + 1e-8, f"{label} 需求 {value:g} + 余量 {reserve:g} > {cap:.4f}")

def drop_run(drop, tick):
    """自然走落；脚中心走出近岸半格后开始下坠，斜后下空枪。保守地不计这半格路程。"""
    x = y = vy = pulse = 0.
    for t in range(300):
        if t == tick:
            pulse, vy = SIM["shot"]("↙", False, False, False, vy)
            # 极近近岸可能把空枪打成实体。脚底 y>0 时射线向下，另测离岸横距。
            check(x > P["movement"]["size_tiles"]/2, "离岸不足")
        vy = SIM["vy_next"](vy)
        dx = P["movement"]["walk_speed"]/H
        if tick <= t < tick + P["shrimp"]["pulse_frames"]:
            dx += pulse/P["shrimp"]["pulse_frames"]
        dy = vy/H
        if dy > 0 and y + dy >= drop:
            check(t > tick, "落台前未补枪")
            return x + dx*(drop-y)/dy
        x += dx
        y += dy
    raise ValueError("断崖轨迹未落地")

def measure(m):
    """校验每一段，返回设计师可读的复算依据。上升量与水平净宽同时测。"""
    k, gap, rise = m["kind"], m["gap"], m["rise"]
    depth, wall, column = (m[x] for x in ("depth", "wall", "column"))
    for x in (gap, depth, wall, column):
        check(isinstance(x, (float,int)) and math.isfinite(x) and x >= 0, "非法几何量")
    check(math.isfinite(rise), "非法落差")
    check(not column or k == "wind", "风区未绑定风标尺")
    check(not depth or k in ("pool","wet","wet_shot","breach","acid"), "液体未绑定介质")
    check(not gap or k in ("jump","wet","l1","l2","hard","glide","drop","carry"), "净沟缺少弹道")
    if k in ("jump","wet","l1","l2","hard","glide"):
        start = "hard" if k in ("l2","hard") else "jump"
        args = dict(form="apex" if k == "glide" else "body", wet=k=="wet")
        aim = "←" if k == "glide" else "↓" if k in ("l1","l2") else None
        center = SIM["flight"](start, **args).first_apex
        times = range(center-5, center+6) if k in ("l1","l2") else [center]
        if k in ("l1","l2") and rise > 0:
            # 高处用单向接台。第一次顶点仍在台下，只有补枪后再次下降才求交。
            xs, peaks = [], []
            for t in times:
                base = SIM["flight"](start, aim=aim, when=t)
                check(base is not None, "补枪被近岸遮挡")
                y = x = 0.
                vy = -P["movement"]["jump_speed"] if start == "jump" else -SIM["launch_speed"](P["shrimp"]["hard_tiles"])
                for f in range(300):
                    if f == t:
                        _, vy = SIM["shot"]("↓",False,False,False,vy)
                    vy = SIM["vy_next"](vy)
                    dy = vy/H
                    dx = P["movement"]["walk_speed"]/H
                    if f > t and dy > 0 and y <= -rise <= y+dy:
                        xs.append(x+dx*(-rise-y)/dy)
                        break
                    x, y = x+dx, y+dy
                peaks.append(base.peak)
            check(len(xs) == len(times), "高台未接住下降段")
            require_cap(gap,min(xs),PAD,"高台净沟")
            require_cap(rise,min(peaks),V,"高台顶点")
            check(max(xs) <= gap + 0.5 + m["deck"] - 0.5, "承接台太短")
            return f"单向承接台宽 {m['deck']}，补枪顶点±5帧，落台 X={min(xs):.2f}–{max(xs):.2f}，最低峰高 {min(peaks):.2f}"
        runs = [SIM["flight"](start, aim=aim, when=t, drop=-rise, **args) for t in times]
        check(all(runs), "枪线受挡或抵达不了指定台面")
        peak = min(SIM["flight"](start, aim=aim, when=t, **args).peak for t in times)
        if rise > 0:
            require_cap(rise,peak,V,"台高")
        if k == "wet":
            check(depth >= peak+P["movement"]["size_tiles"]+V, "水下轨迹穿出水面")
        x = min(run.x for run in runs)
        require_cap(gap,x,PAD,"净沟")
        check(max(run.x for run in runs)<=gap+5, "五格承接面不足")
        return f"落台 X≥{x:.2f}，净宽≤{math.floor(x-PAD)}；峰高≥{peak:.2f}" + ("（顶点±5帧）" if k in ("l1","l2") else "")
    if k == "wet_shot":
        cap=P["shrimp"]["air_tiles"]*P["water"]["recoil_scale"]
        require_cap(m["target"],cap,V,"水中空枪横移")
        return f"本体无横移输入，横向空枪标记距 {m['target']}，单枪 {cap:.2f}；水线下整条枪线留空"
    if k == "crosswind":
        check(gap==rise==0 and 0<m["side_speed"]<P["puffer"]["walk_speed"], "横风超出玩家可纠偏速度")
        return f"横风区宽 {m['length']}，水平风速 {m['side_speed']} 格/秒，鼓起逆向仍余 {P['puffer']['walk_speed']-m['side_speed']:.1f} 格/秒；收身后恢复本体步速"
    if k == "drop":
        check(rise == -4, "断崖落差应为4")
        # 向后下斜射：枪线必须在射程内越不过近岸侧壁。
        times = range(16,25)
        reach_x = P["shrimp"]["reach_tiles"]/math.sqrt(2)+P["movement"]["size_tiles"]/2
        fall_y = P["movement"]["gravity"]*min(times)*(min(times)+1)/(2*H**2)
        check(fall_y > m["lip"]+V or min(times)*P["movement"]["walk_speed"]/H > reach_x, "空枪可能撞近岸")
        x = min(drop_run(-rise,t) for t in times)
        require_cap(gap,x,PAD,"留枪断崖")
        check(max(drop_run(-rise,t) for t in times)<=gap+5,"断崖接台过短")
        return f"自然下落第16–24运动帧（近岸悬唇厚1格）斜后下空枪，最短 X={x:.2f}，净宽≤{math.floor(x-PAD)}"
    if k == "breach":
        check(depth > 0 and gap == 0, "破水须对准竖井")
        peak = SIM["surface"](depth)[1]
        require_cap(rise,peak,V,"水面台高")
        return f"从静止槽底鼓起，水面以上峰高 {peak:.2f}；单向台边缘切入竖井"
    if k == "wind":
        check(m["speed"] > 0 and m["frames"] > 0 and column > 0, "缺风区规格")
        cap = min(column,m["speed"]*m["frames"]/H)
        require_cap(rise,cap,V,"风口侧台")
        return f"样房恒定上风 {m['speed']} 格/秒 × {m['frames']} 帧，柱内输送≤{cap:g}；侧台低于有效柱顶 {cap-rise:g}（房间参数）"
    if k == "z":
        # 壁面间净宽，贴一壁向下斜打该壁。保守按只用脉冲，无自主横移。
        delta, vy = SIM["shot"]("↙",True,False,False,0)
        span = m["shaft"] - P["movement"]["size_tiles"]
        require_cap(span,delta,V,"Z井单次横移")
        t = max(P["shrimp"]["cooldown_frames"],math.ceil(span/delta*P["shrimp"]["pulse_frames"]))
        lifts = []
        for n in range(t,t+7):
            v, y = vy, 0.
            for _ in range(n):
                v = SIM["vy_next"](v)
                y -= v/H
            lifts.append(y)
        require_cap(wall,min(lifts)*m["shots"],V,"换墙净升")
        return f"双硬壁净宽 {m['shaft']}，交替斜下硬击 {m['shots']} 次，每 {t}–{t+6} 运动帧换边；累计净升≥{min(lifts)*m['shots']:.2f}"
    if k == "carry":
        cap = P["shrimp"]["hard_tiles"]
        require_cap(gap,cap,PAD+P["movement"]["size_tiles"],"运箱沟")
        fall = P["movement"]["gravity"]*P["shrimp"]["pulse_frames"]*(P["shrimp"]["pulse_frames"]+1)/(2*H**2)
        check(-rise >= fall, "箱体会撞对岸")
        return f"贴箱射身后硬挡，脉冲 {cap:g}；扣箱宽1及两岸/输入{PAD:g}，接箱托盘低 {-rise:g}，脉冲内下落≤{fall:.2f}"
    if k == "cling":
        check(m["surface"] in ("#",":"), "滑面不能攀附")
        require_cap(wall,P["octopus"]["cling_speed"]*m["seconds"],V,"爬墙")
        return f"连续粗面贴身起攀，{P['octopus']['cling_speed']} 格/秒 × {m['seconds']} 秒；顶肩保留1格净空"
    if k == "ray":
        require_cap(m["range"],P["shrimp"]["reach_tiles"],V,"射程")
        return f"枪口到第一命中面 {m['range']:g} / 射程 {P['shrimp']['reach_tiles']:g}"
    if k == "plates":
        check(m["slide"] == P["shrimp"]["box_slide_tiles"], "骨箱行程与B板不符")
        require_cap(m["near"],P["shrimp"]["hard_tiles"],V,"近板")
        return f"箱心至B板心 {m['slide']}，A板前沿距人 {m['near']}，承接区宽3；双板上升沿≤90帧且同亮锁门开"
    if k in ("flat","pool","acid","valve"):
        check(rise == 0 and gap == 0, "连续地形应无跳跃要求")
        return {"flat":"连续地面；机关开启后步行","pool":"本体沿池底阶梯进出，无需破水","acid":"量槽底至液面；浮板或干岸连续衔接","valve":"体型1进入，1.5鼓起；柔瓣膨胀区净空2×2，刚性窄口净宽1"}[k]
    raise ValueError(f"未知标尺 {k}")

def geometry(m):
    return (f"{m['label']}〔{m['route']}〕 净沟 {m['gap']:g}，台差 {m['rise']:+g}，壁高 {m['wall']:g}，"
            f"液深 {m['depth']:g}，风柱 {m['column']:g} 格。{measure(m)}。")

def q5(r):
    return r["puzzle"] + " " + " ".join(geometry(m) for m in r["segments"])

def q2(r, db):
    labels = {"teach":"无字首教","combine":"进阶组合","exam":"高潮考察","hint":"伏笔/练习"}
    return "；".join(f"{labels[role]} " + "、".join(k+" "+db["knowledge"][k] for k in keys)
                    for role,keys in r["knowledge"].items() if keys) + "。" + r["lesson"]

def entrances(r, rooms):
    return [{"from":s["id"], "phase":e["phase"], "route":e["route"]} for s in rooms
            for e in s["exits"] if e["to"]==r["id"]]

def q7(r, rooms):
    def desc(e):
        head = f"{e['phase']}·{e['route']}"
        gate = "、".join([STAGES[e["stage"]]] + e["requires"])
        return f"{head}→{e['to']}〔{gate}〕"
    ins = [e["from"]+"("+e["phase"]+")" for e in entrances(r,rooms)]
    return "入 " + "、".join((["START"] if r["id"]=="R01" else [])+ins) + "。出 " + "，".join(map(desc,r["exits"])) + "。" + r["reverse"]

def q6(r):
    e = r["economy"]
    supply = f"🍊 ×{e['oranges']}" if e["oranges"] else "本房无橘子"
    altar = e["altar"] or "无"
    return f"{supply}；祭坛 {altar}。{r['scene']}"

def table(headers, rows):
    def row(cells):
        return "| " + " | ".join(str(c).replace("|","／").replace("\n"," ") for c in cells) + " |"
    return "\n".join([row(headers),row(["---"]*len(headers)),*(row(r) for r in rows)])

def cards(db):
    lines = ["# 《鲸魂曲》30 房施工卡", RULES, SCALE, LEGEND,
             "第 5 问逐段引用 `技术验证_Godot与数值标定/physics_calibrated.json`，上升风速与开启时间为本房参数；X 指脚底中心横距。每个 s 为至少 5 格宽的静止安全面。音频 ID 均直接使用 manifest 的 path。"]
    for r in db["rooms"]:
        lines += [f"## {r['id']}　{r['name']} / {r['en']}",
                  f"Act {r['act']} · {r['size'][0]} × {r['size'][1]} 格 · 16 px/格 · 主墙 {MATS[r['material']]}。最大净沟 {r['max_gap']} 格，最大沿壁攀升 {r['max_climb']} 格。",
                  f"BGM `{r['bgm']}`。" + (" 追逐复用时切至 `"+db["chase_bgm"]+"`。" if any(e["phase"]=="归途" for e in r["exits"]) and r["act"]!=6 else ""),
                  "关键音效　" + " ｜ ".join(f"{a['trigger']} → `{a['id']}`" for a in r["sfx"])]
        for i,(k,title) in enumerate(zip(FIELDS,TITLES),1):
            if k == "mechanics":
                lines.append(f"**{i}. {title}**　{r['puzzle']}")
                lines.append("\n".join("- "+geometry(m) for m in r["segments"]))
            else:
                lines.append(f"**{i}. {title}**　{r['questions'][k]}")
        lines.append("```text\n"+"\n".join(r["ascii"])+"\n```")
    return "\n\n".join(lines)+"\n"

def atlas(db):
    rooms = db["rooms"]
    lines = ["# 《鲸魂曲》全图宏观拓扑与六幕节奏", "施工版本 D · 30 个房间 ID。R01–R26 为去程，R27–R30 为复用旧场景的追逐配置。编号指游玩节点；同一座祭坛和同一具骸骨在去、回程共用持久 ID。",
             "## 连通与门控","实线沿主线推进，双向实线可原路回访；虚线为归途专用边。归途只启用当前相位出口。房内暗龛接回本房，不增加房数。"]
    graph=["flowchart TD"]
    for a in range(1,7):
        selected=[r for r in rooms if r["act"]==a]
        graph += [f'  subgraph A{a}["Act {a} · {db["acts"][a-1][0]}"]']
        graph += [f'    {r["id"]}["{r["id"]} {r["name"]}"]' for r in selected]
        graph.append("  end")
    graph.append('  SEA(["破牙入海"])')
    normal={(r["id"],e["to"]) for r in rooms for e in r["exits"] if e["phase"]=="去程"}
    for r in rooms:
        for e in r["exits"]:
            a,b=r["id"],e["to"]
            if e["phase"]=="去程":
                if (b,a) in normal and a>b:
                    continue
                arrow="<-->" if (b,a) in normal else "-->"
                graph.append(f"  {a} {arrow} {b}")
            else:
                graph.append(f'  {a} -. "{e["route"]}" .-> {b}')
    lines += ["```mermaid\n"+"\n".join(graph)+"\n```",
              "R05 虾 → R11 河豚 → R17 章鱼 → R20 首次吸牢并有效反冲掀门，记 K17。知识记录用于进度核查；操作本身始终由两项已有能力组合。R26 破脑才切追逐，R30 仍须实际重拔终锚、击破裂齿。",
              "## 六幕情绪与演出",table(["幕 / 房间","起落（压迫 1–5）","可见的变化","节奏与验收镜头"],db["acts"]),
              "## 墙面材质与判读",
              table(["硬度 / 表面","粗糙 · Shift 可贴","光滑 · Shift 滑脱"],[["硬 · 虾强反冲","硬糙骨 #，R08 双壁","光滑硬壁 =，R07 釉骨"],["软 · 虾光被吸收","软糙肉 :，R17 倒吊","黏液软壁 %，R18 双禁井"]]),
              "硬面 5 格、落空 3 格，鼓起乘 0.75，水中再乘 0.60；硬命中停顿两帧。硬度决定枪，粗糙度决定吸盘。R03/R07/R29 的可穿薄皮是前景装饰；镜脑房全部可见承重物都保有碰撞。",
              "## 知识点覆盖矩阵","同一行三列对应三个不同房间。K3、K4、K14 的高潮考察均为可选探索，无需完成即可抵达海面。"]
    krows=[]
    for k,name in db["knowledge"].items():
        krows.append([k+" "+name]+["、".join(r["id"] for r in rooms if k in r["knowledge"][role]) for role in ("teach","combine","exam")])
    lines += [table(["规则","无字首教房","进阶组合房","高潮考察房"],krows),"## 生命与补给",RULES,
              "单颗橘子实际回复 min(1, 3−当前心数)，满血保留。每处果枝全程一次，R 与死亡不会刷新。侧刺普通 −1 / 鼓起 −0.5；掉刺坑同值强制退回。胃酸本体 −1 并回锚，鼓起免酸；夹伤 −1 / −0.5，致命挤压直接复活。仅鲸头接触 −1，躯干穿过为 0。"]
    erows=[]
    for a in range(1,7):
        rr=[r for r in rooms if r["act"]==a]
        erows.append([a,sum(r["economy"]["oranges"] for r in rr),"、".join(r["id"] for r in rr if r["economy"]["oranges"]) or "—",
                     "、".join(r["id"]+" "+r["economy"]["altar"] for r in rr if r["economy"]["altar"]) or "沿用上一锚",db["pressure"][a-1]])
    lines += [table(["幕","可选果数","投放房","存档 / 回满节点","消耗预算与重试"],erows),
              f"共 {sum(r['economy']['oranges'] for r in rooms)} 颗，三座双态祭坛。靠近激活并回满；白光 → R24 揭幕后血红，功能与存档身份保持。紫烛只管照明或开闸。首龛前沿用出生安全点。","## 倒放归途的两条路",
              table(["段","复用主场景","高路 · 主线捷径","低路 · 坍塌后常开","共同提交"],db["return_plan"]),
              "高路入口由玩家解本段机关打开。低路在选择前由落石铺成，通向同一出口；高路途中落下有兜底、可回岔口。试走高路的箱、盐、计时器都可 R 重置。低路不读取去程箱位、果数、蜡烛或临时板态。若某一支因布景封闭，另一支必须先可达；每段允许只开高、只开低或双开，禁止同时封两路。",
              "分身镜头在分流前依次提交章鱼、河豚、虾的断后事件。鲸体每次脱落一段，三项能力常驻；重播机关不重播牺牲。红龛在合流来路内侧、头部巡线之外。受伤时仅向已踩侧复位，头退回上一追近线；R 重建本段并重置头部起跑线，死亡回本相位最近同一座祭坛。R30 重锚横贯两条路的合流截面；头退远后有无限重试时间，出海触发器在完整齿面之外。",
              "## 标尺和验收界线",SCALE,
              "普通跳、虾枪、无风滑翔及清水跃出调用同仓 60Hz 标定模型。断唇、双壁、运箱按同一参数加房间几何复算；上升风由控制器的 wind_velocity 决定，蓝图给出可重放的风区高度、速度和帧数。图论验收覆盖能力顺序、转相、双路与复活；实际碰撞、转角、带箱和追兵节拍在排期里的走房门槛验收。",
              "维护时编辑 rooms_blueprint.json 的动作段、事件、有向边或房间文案。运行本目录 03 脚本并加 `--render` 会重算入口索引、房间上限及派生问答，同步 00 和 01；不加参数运行即执行只读验收。",
              "依据：[最新画板](../画板导出/鲸魂曲_最新画板全案上下文.md) · [前置五表](../鲸鱼体内探索·前置策划五表.md) · [标定报告](../技术验证_Godot与数值标定/01_水上水下运动与抛物线数值标定报告.md) · [物理参数](../技术验证_Godot与数值标定/physics_calibrated.json) · [音频清单](../音频与原声带包/audio_manifest.json)"]
    return "\n\n".join(lines)+"\n"

def verify_records(db):
    rooms=db["rooms"]
    check([r["id"] for r in rooms]==[rid(n) for n in range(1,31)],"房号重复、缺失或次序不符")
    manifest=read(AUDIO/"audio_manifest.json")["assets"]
    assets={a["path"]:a for a in manifest}
    check(len(assets)==len(manifest)==38,"音频清单不符")
    all_ids={r["id"] for r in rooms}
    keys={f"K{i}" for i in range(1,18)}
    check(set(db["knowledge"])==keys,"K 字典不全")
    roles=defaultdict(lambda:defaultdict(list))
    counts=Counter()
    used=set()
    milestones={5:"虾",11:"河豚",17:"章鱼",20:"K17"}
    expected_altars={5:"STOMACH",11:"LUNG",17:"HEART",27:"HEART",28:"LUNG",29:"STOMACH"}
    for n,r in enumerate(rooms,1):
        try:
            w,h=r["size"]
            check(r["act"]==act(n) and all(isinstance(v,int) and v>0 for v in (w,h)),"幕次或尺寸")
            check(r["material"] in MATS and r["grant"]==milestones.get(n),"材质或授能点")
            check(r["economy"]["altar_id"]==expected_altars.get(n),"祭坛身份")
            q=r["questions"]
            check(set(q)==set(FIELDS) and all(isinstance(v,str) and v.strip() for v in q.values()),"七问不全")
            check(len(r["ascii"])>=2 and all(s in "".join(r["ascii"]) for s in ("I","E")),"ASCII 出入口")
            for key,symbol in (("oranges","o"),("altar","A")):
                check(bool(r["economy"][key])==(symbol in "".join(r["ascii"])),"示意图补给不符")
            check(r["segments"] and r["exits"],"缺少动作段或出口")
            check(r["entrances"]==entrances(r,rooms),"入口索引与有向边不符")
            for m in r["segments"]:
                check(max(m["gap"],m.get("deck",0))<w and max(abs(m["rise"]),m["wall"],m["depth"],m["column"])<h,"几何超出画布")
                skill={"l1":1,"l2":1,"hard":1,"ray":1,"drop":1,"wet_shot":1,"plates":1,"z":1,"glide":2,"breach":2,"wind":2,"valve":2,"crosswind":2,"cling":3,"carry":3}.get(m["kind"],0)
                check(stage(n)>=skill,"标尺使用尚未获取的能力")
                if m["kind"] in ("jump","l1","l2","hard","breach"):
                    check(m["wall"]==max(0,m["rise"]),"承接壁高度与台差不符")
                if m["kind"]=="wind":
                    check(m["wall"]==m["column"] and m["column"]+P["puffer"]["size_tiles"]<=h,"风柱净空不足")
                counts[m["kind"]]+=1
            check(r["max_gap"]==max(m["gap"] for m in r["segments"]) and r["max_climb"]==max([0]+[m["wall"] for m in r["segments"] if m["kind"] in ("cling","z")]),"最大标尺不同源")
            check(q["mechanics"]==q5(r) and q["knowledge"]==q2(r,db) and q["reward"]==q6(r) and q["connections"]==q7(r,rooms),"派生问题与数据不一致")
            for role,ks in r["knowledge"].items():
                check(role in ("teach","combine","exam","hint") and set(ks)<=keys,"知识标签")
                for k in ks:
                    roles[k][role].append(n)
            check(r["bgm"] in assets and r["bgm"].startswith(f"bgm/0{r['act']}_"),"幕次 BGM 错")
            used.add(r["bgm"])
            check(r["sfx"] and len({a["id"] for a in r["sfx"]})==len(r["sfx"]),"音效重复或空")
            for a in r["sfx"]:
                check(a["id"].startswith("sfx/") and a["id"] in assets and a["trigger"].strip(),"SFX 缺失或触发点空")
                used.add(a["id"])
            for e in r["exits"]:
                check(e["to"] in all_ids|{"SEA"} and e["stage"] in range(5) and e["phase"] in ("去程","归途"),"边目标、能力或相位无效")
                check(set(e["requires"])<={v["flag"] for v in r["events"]},"边条件无生产者")
                if e["lane"]:
                    check(e["leg"] in (27,28,29) and e["lane"] in ("高","低") and e["phase"]=="归途","分流条件错误")
            for ev in r["events"]:
                check(ev["action"].strip() and ev["stage"] in range(5),"事件无执行条件")
        except (KeyError,ValueError,TypeError) as exc:
            raise ValueError(f"{r['id']}：{exc}") from exc
    check(db["chase_bgm"]==rooms[-1]["bgm"],"归途音乐覆盖错误")
    check(all((AUDIO/i).is_file() for i in used),"音频素材缺文件")
    for k in keys:
        ts,cs,es=(roles[k][role] for role in ("teach","combine","exam"))
        check(ts and cs and es and min(ts)<min(cs)<min(es),f"{k} 无有序教学/组合/考察")
    return sum(counts.values()),len(used)

# 状态为 (房号, 持久能力进度, 世界相位, 最近祭坛, 本房事件)。
# 过场收据在进房时落盘；R30 两个持久收据单列，死亡/R/退出均保留。
def explore(index, lanes, *, denied=None, ban_flags=(), verify_live=True, start=None):
    entry = start or ("R01",0,"去程",None,frozenset(),frozenset())
    queue=deque([entry])
    seen={entry}
    parents=defaultdict(set)
    arrivals=defaultdict(set)
    goals=set()
    def arrive(room,level,phase,save,permanent):
        if room=="SEA":
            return (room,level,phase,save,frozenset(),permanent)
        altar=index[room]["economy"]["altar_id"]
        return (room,level,phase,altar or save,frozenset(),permanent)
    while queue:
        s=queue.popleft()
        room,level,phase,save,local,permanent=s
        arrivals[room].add(level)
        if room=="SEA":
            goals.add(s)
            continue
        r=index[room]
        hold = room+"·断后"
        available=local|permanent|({"断后"} if hold in permanent else set())
        nxt=[]
        if r["grant"] and r["grant"]!=denied and level+1<len(STAGES) and r["grant"]==STAGES[level+1]:
            nxt.append((room,level+1,phase,save,local,permanent))
        for ev in r["events"]:
            flag=ev["flag"]
            if flag in available or flag in ban_flags or level<ev["stage"] or not set(ev["requires"])<=available:
                continue
            if room=="R30":
                nxt.append((room,level,phase,save,local,permanent|{flag}))
            elif flag=="断后":
                nxt.append((room,level,phase,save,local,permanent|{hold}))
            elif phase=="去程" or r["act"]==6:
                nxt.append((room,level,phase,save,local|{flag},permanent))
        for e in r["exits"]:
            if e["phase"]!=phase or level<e["stage"] or not set(e["requires"])<=available:
                continue
            if e["lane"] and e["lane"] not in lanes[e["leg"]]:
                continue
            target=e["to"]
            new_phase="归途" if target=="R27" else phase
            nxt.append(arrive(target,level,new_phase,save,permanent))
        # 仅将正常操作计为逃生路径；把 R 与死亡的目标也纳入可达状态。
        for t in nxt:
            parents[t].add(s)
        # R：本房回起点。死亡：同一祭坛在当前世界相位的场景实例。
        nxt.append(arrive(room,level,phase,save,permanent))
        if save:
            lives={"去程":{"STOMACH":"R05","LUNG":"R11","HEART":"R17"},
                   "归途":{"STOMACH":"R29","LUNG":"R28","HEART":"R27"}}
            nxt.append(arrive(lives[phase][save],level,phase,save,permanent))
        for t in nxt:
            if t not in seen:
                seen.add(t)
                queue.append(t)
    if verify_live:
        check(goals,"出海不可达")
        # 对每个可达状态反向求能完成集合；不能用故意死亡/R 才能脱困。
        live=set(goals)
        queue=deque(goals)
        while queue:
            dest=queue.popleft()
            for src in parents[dest]:
                if src not in live:
                    live.add(src)
                    queue.append(src)
        check(live==seen, f"死状态 {next(iter(seen-live),None)}")
    return arrivals,len(seen)

def verify_graph(db):
    from itertools import product
    idx={r["id"]:r for r in db["rooms"]}
    lanes={n:"高低" for n in (27,28,29)}
    incoming,count=explore(idx,lanes)
    check(set(incoming)==set(idx)|{"SEA"},"30房或结局缺失")
    expected={("R26","R27","去程"),("R27","R20","归途"),("R27","R28","归途"),
              ("R20","R28","归途"),("R28","R15","归途"),("R28","R29","归途"),("R15","R29","归途"),
              ("R29","R09","归途"),("R29","R30","归途"),("R09","R30","归途"),("R30","SEA","归途")}
    actual={(r["id"],e["to"],e["phase"]) for r in idx.values() for e in r["exits"]
            if e["phase"]=="归途" or e["to"] in ("R27","R28","R29","R30","SEA")}
    check(actual==expected,"归途边与分身顺序不符")
    for n in range(1,31):
        check(min(incoming[rid(n)])==stage(n-1),f"{rid(n)} 最早到达进度不符")
    for denied,first in zip(STAGES[1:],(6,12,18,21)):
        reach,_=explore(idx,lanes,denied=denied,verify_live=False)
        check(rid(first) not in reach and "SEA" not in reach,f"绕过 {denied}")
    for flag in ("破脑","断后","终锚脱槽","裂齿已破"):
        reach,_=explore(idx,lanes,ban_flags=[flag],verify_live=False)
        check("SEA" not in reach,f"绕过 {flag}")
    for modes in product(("高","低","高低"), repeat=3):
        choice=dict(zip((27,28,29),modes))
        reach,_=explore(idx,choice)
        check(all(rid(n) in reach for n in (27,28,29,30)),f"跳过追逐幕 {modes}")
        # 独立从各分流口出发，仅许前进。禁止靠上一座坛/重置跳过封路。
        for leg,via in ((27,20),(28,15),(29,9)):
            wanted=set()
            if "高" in choice[leg]: wanted.add(rid(via))
            if "低" in choice[leg]: wanted.add(rid(leg+1))
            edge_set={e["to"] for e in idx[rid(leg)]["exits"] if e["phase"]=="归途" and e["lane"] in ("高","低") and e["lane"] in choice[leg]}
            check(wanted==edge_set,f"缺回程分支 R{leg} {modes}")
            check(any(e["phase"]=="归途" and e["to"]==rid(leg+1) and e["lane"]=="高" for e in idx[rid(via)]["exits"]),"高路不能合流")
    return count

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--render",action="store_true",help="同步 00/01，再执行一致性校验")
    args=parser.parse_args()
    db=read(HERE/"rooms_blueprint.json")
    if args.render:
        for r in db["rooms"]:
            r["entrances"]=entrances(r,db["rooms"])
            r["max_gap"]=max(m["gap"] for m in r["segments"])
            r["max_climb"]=max([0]+[m["wall"] for m in r["segments"] if m["kind"] in ("cling","z")])
            r["questions"].update(knowledge=q2(r,db),mechanics=q5(r),reward=q6(r),connections=q7(r,db["rooms"]))
    segments,assets=verify_records(db)
    states=verify_graph(db)
    if args.render:
        (HERE/"rooms_blueprint.json").write_text(json.dumps(db,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    for p,txt in ((BOOK,cards(db)),(ATLAS,atlas(db))):
        if args.render:
            p.write_text(txt,encoding="utf-8")
        check(p.read_text(encoding="utf-8")==txt,f"{p.name} 与 JSON 不一致")
    print("PASS 七问 30/30（210/210），00、01 与 JSON 逐字一致")
    print(f"PASS BFS 30/30 + SEA，{states} 个可达状态；四级能力与破脑/断后/终锚/破齿阻断测试通过")
    print("PASS 归途 27/27 种分流配置与复活路径，所有可达状态均有通往结局的路径")
    print("PASS K1–K17 首教、进阶、高潮各 17/17")
    print(f"PASS 60Hz {segments} 段逐项几何/动作检查，含风区独立验算")
    print(f"PASS {assets}/38 个不同音频 ID 实际绑定，类型、路径与触发点齐全")

if __name__=="__main__":
    try:
        main()
    except (ValueError,KeyError,TypeError,OSError) as exc:
        sys.exit(f"FAIL {exc}")
