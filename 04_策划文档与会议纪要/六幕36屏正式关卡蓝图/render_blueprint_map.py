"""在本文件所在目录审计蓝图并绘制两张 1800 × 1080 施工图。依赖 Pillow。"""
from collections import Counter, defaultdict, deque
from functools import lru_cache
from math import hypot
from pathlib import Path
import json
import re
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
FONT = "/System/Library/Fonts/STHeiti Medium.ttc"
MAP = "图1_六幕36屏环状拓扑总图.png"
MATRIX = "图2_K01至K17知识锁三段教学节奏矩阵.png"
FORMS = {"32x18": "单屏", "64x18": "长廊", "96x18": "长廊", "32x36": "竖井大厅", "64x36": "竖井大厅"}
OPPOSITE = {"left": "right", "right": "left", "up": "down", "down": "up"}
STAGES = ("teach", "variant", "exam")
KSET = {f"K{i:02}" for i in range(1, 18)}


def tiles(room):
    return tuple(map(int, room["size"].split("x")))


def screen_cell(room, entry):
    return tuple(a + b for a, b in zip(room["grid_origin"], entry["cell"]))


def door_line(room, door):
    """世界格坐标中的洞口线段，终点为半开区间右端。"""
    gx, gy = room["grid_origin"]
    x, y = gx * 32, gy * 18
    w, h = tiles(room)
    side, start, span = door["side"], door["slot"], door["span"]
    if side in ("left", "right"):
        x += w if side == "right" else 0
        return (x, y + start, x, y + start + span)
    y += h if side == "down" else 0
    return (x + start, y, x + start + span, y)


def edge_index(rooms):
    edges = defaultdict(list)
    for room in rooms:
        for door in room["connections"]:
            edges[door["edge"]].append((room, door))
    return edges


def lessons(rooms):
    result = defaultdict(lambda: defaultdict(list))
    for room in rooms:
        for event in room["locks_taught"] + room["locks_tested"]:
            result[event["lock"]][event["stage"]].append((room, event))
    return result


def reachable(graph, start):
    seen, queue = {start}, deque([start])
    while queue:
        for node in graph[queue.popleft()]:
            if node not in seen:
                seen.add(node)
                queue.append(node)
    return seen


def audit(data):
    rooms = data["rooms"]
    checks = []
    def check(label, ok, detail):
        checks.append((label, bool(ok), detail))

    ids = {r["id"] for r in rooms}
    act_counts = Counter()
    forms = Counter(FORMS[r["size"]] for r in rooms)
    occupied, by_screen = {}, {}
    room_errors, anchor_errors, spec_errors = [], [], []
    screen_order = []
    for r in rooms:
        rid, n = r["id"], r["screens"]
        w, h = tiles(r)
        decisions = r["core_decision"]
        act_counts[r["act"]] += n
        expected = {(i, j) for i in range(w // 32) for j in range(h // 18)}
        local = {tuple(s["cell"]) for s in decisions}
        if (n != w * h // 576 or len(decisions) != n or local != expected
                or not all(s["decision"].strip() and s["construction"].strip() for s in decisions)):
            room_errors.append(rid)
        screens = {s["screen"]: s for s in decisions}
        for s in decisions:
            cell = screen_cell(r, s)
            if cell in occupied or s["screen"] in by_screen:
                room_errors.append(rid)
            occupied[cell] = rid
            by_screen[s["screen"]] = (rid, cell)
            screen_order.append(s["screen"])
        anchors = r["safe_anchor"]
        if len(anchors) != n or {a["screen"] for a in anchors} != set(screens):
            anchor_errors.append(rid)
        for a in anchors:
            x, y = a["feet_tile"]
            if not a["site"] or (x // 32, y // 18) != tuple(screens[a["screen"]]["cell"]):
                anchor_errors.append(rid)
        ok_camera = (r["camera_mode"] == "lock" if n == 1 else r["camera_mode"] in ("snap", "follow"))
        limits = re.fullmatch(r'(\d+)%-(\d+)%', r["open_ratio_target"])
        low, high = map(int, limits.groups()) if limits else (-1, -1)
        area_ok = 25 <= low <= high <= 40 or (h == 36 and 50 <= low <= high <= 60)
        if not (area_ok and ok_camera and 1 <= r["shader_id"] <= 8
                and r["height_tier"]["tier"] in ("L0","L1","L2","L3")
                and r["height_tier"]["construction"] and re.fullmatch(fr'A{r["act"]}_\d{{2}}',rid)):
            spec_errors.append(rid)
    total, count = sum(act_counts.values()), len(rooms)
    check("冲刺与交付体量", 30 <= total <= 48 and 36 <= total <= 42, f"{count} 房 / {total} 屏")
    check("六幕预算及既有房", set(act_counts) == set(range(1,7))
          and all(5 <= x <= 8 for x in act_counts.values())
          and len(ids) == count and all(f"A{i}_01" in ids for i in range(1,7)),
          "各幕 " + " / ".join(str(act_counts[i]) for i in range(1,7)) + " 屏")
    ratios = [100 * forms[k] / count for k in ("单屏","长廊","竖井大厅")]
    check("房型占比（按房；竖井大厅容差 8% 至 12%）",
          75 <= ratios[0] <= 80 and 10 <= ratios[1] <= 15 and 8 <= ratios[2] <= 12,
          "，".join(f"{k} {forms[k]} 间 {v:.1f}%" for k,v in zip(("单屏","长廊","竖井大厅"),ratios)))
    check("逐屏决策、尺寸与世界零重叠", not room_errors and screen_order == list(range(1,total+1)),
          str(room_errors) if room_errors else f"{len(occupied)} 个独立屏格")
    check("镜头、着色器、开放率与高度档", not spec_errors, str(spec_errors) if spec_errors else f"{count} 房")
    check("安全落脚点", not anchor_errors, str(anchor_errors) if anchor_errors else f"{total} 屏各有本屏格内定位")

    curriculum = lessons(rooms)
    bad = []
    for k in sorted(KSET):
        points = curriculum[k]
        if set(points) != set(STAGES) or any(len(points[t]) != 1 for t in STAGES):
            bad.append(k)
            continue
        entries = [points[t][0] for t in STAGES]
        order = [e["screen"] for _,e in entries]
        if (not order[0] < order[1] < order[2] or len({r["id"] for r,_ in entries}) != 3
                or any(by_screen[e["screen"]][0] != r["id"] or not e["action"] for r,e in entries)):
            bad.append(k)
    correct_lists = all(e["stage"] == "teach" for r in rooms for e in r["locks_taught"]) and all(
        e["stage"] in ("variant","exam") for r in rooms for e in r["locks_tested"])
    grants = {k: next(r["core_decision"][0]["screen"] for r in rooms if r["id"] == rid)
              for k, rid in data["abilities"].items()}
    prereqs = {"shrimp": (1,2,3,4,5,6,11,12,16,17), "puffer": (6,7,8,11,15), "octopus": (10,11,16,17)}
    ready = all(curriculum[f"K{i:02}"]["teach"] and curriculum[f"K{i:02}"]["teach"][0][1]["screen"] >= grants[spirit]
                for spirit, numbers in prereqs.items() for i in numbers)
    check("知识锁三段及能力前置", set(curriculum) == set(data["lock_names"]) == KSET
          and not bad and correct_lists and ready, "异常 " + str(bad) if bad or not ready else "17/17 锁，51 个有序落点")

    distances, invalid = [], []
    for r in rooms:
        for pair in r["key_lock_distance"]:
            a, xy = by_screen[pair["key_screen"]]
            b, uv = by_screen[pair["lock_screen"]]
            dist = sum(abs(x-y) for x,y in zip(xy,uv))
            if a != r["id"] or b != a or pair["distance"] != dist or not all(pair[k] for k in ("key","lock","channel")):
                invalid.append(r["id"])
            distances.append(dist)
    near = sum(d <= 1 for d in distances)
    check("钥匙与锁的同屏或邻屏率", not invalid and distances and near / len(distances) >= .75,
          f"{near}/{len(distances)} 组，同屏 {distances.count(0)}，邻屏 {distances.count(1)}")

    edges = edge_index(rooms)
    secrets = sorted((r["fake_wall_secret"]["screen"],r) for r in rooms if r["fake_wall_secret"])
    positions = [s for s,_ in secrets]
    gaps = [b-a for a,b in zip(positions,positions[1:])]
    if positions:
        gaps.append(total - positions[-1] + positions[0])
    rewards, valid_secrets = set(), True
    for s,r in secrets:
        z = r["fake_wall_secret"]
        unique = z["reward"] not in rewards
        rewards.add(z["reward"])
        reward_ok = (z["reward_type"] == "orange" and z["reward"]
                     or z["reward_type"] == "shortcut" and any(c["edge"] == z["reward"] and c["kind"] == "return"
                                                                and c["exit"] for c in r["connections"]))
        valid_secrets &= bool(by_screen[s][0] == r["id"] and z["placement"] and reward_ok and unique)
    check("假墙节距及真实回报", gaps and max(gaps) <= 7 and min(gaps) >= 5 and valid_secrets,
          f"屏位 {positions}，含首尾节距 {gaps}")

    graph, main, errors, shortcuts, directed = defaultdict(set), defaultdict(set), [], [], {}
    doorways = defaultdict(set)
    for tag, ends in edges.items():
        if len(ends) != 2:
            errors.append(tag)
            continue
        (ra,a),(rb,b) = ends
        if (a["room"] != rb["id"] or b["room"] != ra["id"] or a["side"] != OPPOSITE[b["side"]]
                or a["kind"] != b["kind"] or a["span"] != b["span"] or a["span"] < 3
                or door_line(ra,a) != door_line(rb,b) or a["peer_slot"] != b["slot"] or b["peer_slot"] != a["slot"]):
            errors.append(tag)
        for src,c,dst,other in [(ra,a,rb,b),(rb,b,ra,a)]:
            w,h = tiles(src)
            fx,fy = c["spawn_feet_tile"]
            axis = fy if c["side"] in ("left","right") else fx
            if not (0 < fx < w and 0 < fy < h and c["slot"] <= axis < c["slot"] + c["span"]):
                errors.append(tag)
            length = h if c["side"] in ("left","right") else w
            slots = set(range(c["slot"],c["slot"] + c["span"]))
            used = doorways[(src["id"],c["side"])]
            if min(slots) < 0 or max(slots) >= length or slots & used:
                errors.append(tag)
            used.update(slots)
            if c["exit"]:
                if not c["target_spawn"] or c["target_spawn"] != other["spawn_id"]:
                    errors.append(tag)
                u,v = (src["id"],c["lane"]),(dst["id"],other["lane"])
                graph[u].add(v)
                if c["kind"] in ("main","escape"):
                    main[u].add(v)
                if c["kind"] == "return" and src["act"] > dst["act"]:
                    shortcuts.append((tag,u,v))
                directed[tag] = (u,v)
        required_exits = 2 if a["kind"] == "main" else 1
        if int(a["exit"]) + int(b["exit"]) != required_exits:
            errors.append(tag)
    normal = reachable(main,("A1_01","main"))
    check("共墙、成对落点与主线可达", not errors and all((r["id"],"main") in normal for r in rooms),
          f"{len(edges)} 组接缝" if not errors else str(errors))
    cycles = sorted(tag for tag,u,v in shortcuts if u in reachable(main,v))
    check("跨幕回程独立环", len(cycles) >= 3, f"{len(cycles)} 条有向回路 " + "、".join(cycles))
    escape = data["escape"]
    def walks(tags, start, finish):
        here = start
        for tag in tags:
            if tag not in directed or directed[tag][0] != here:
                return False
            here = directed[tag][1]
        return here == finish
    origin = (escape["start"],"main")
    end = (escape["finish"],"main")
    route = escape["direct"]
    detour = route[:-1] + escape["old_gallery"]
    # 去程旧房上下廊分别建图；去掉入追逐的门后，早期角色不可窜入归途。
    early = {u: {v for v in vs if v != origin} for u,vs in graph.items()}
    check("追逐两路合流及防早入", walks(route,origin,end) and walks(detour,origin,end)
          and end not in reachable(defaultdict(set,early),("A1_01","main")), "直行、旧齿上廊均回终锚")
    return checks


PAPER, WHITE, INK, MUTED, RULE = "#F7F7F4","#FFFFFF","#202B33","#53636C","#D8DFDE"
DARK, RETURN, ESCAPE = "#465964","#087364","#B34632"
PALETTE = ["#F0D4C5","#E9D9AE","#CDE3DA","#ECCFCE","#DCD6EE","#D5E2EF"]
ACT_INK = ["#82472F","#725413","#236353","#863B40","#59467D","#355C7D"]


@lru_cache(maxsize=40)
def font(size):
    return ImageFont.truetype(FONT,size)


def label(d,xy,value,size=20,color=INK,anchor="lm"):
    d.text(xy,value,font=font(size),fill=color,anchor=anchor)


def panel(d,box,fill=WHITE,outline=RULE,radius=16):
    d.rounded_rectangle(box,radius,fill,outline,width=1)


def arrow(d,p,q,color,width=4,dashed=False):
    dx,dy=q[0]-p[0],q[1]-p[1]
    length=hypot(dx,dy)
    if length < 1:
        return
    ux,uy=dx/length,dy/length
    if dashed:
        for i in range(0,int(length),11):
            j=min(i+6,length)
            d.line((p[0]+i*ux,p[1]+i*uy,p[0]+j*ux,p[1]+j*uy),fill=color,width=width)
    else:
        d.line((p,q),fill=color,width=width)
    x,y=q
    d.polygon([(x,y),(x-10*ux-5*uy,y-10*uy+5*ux),(x-10*ux+5*uy,y-10*uy-5*ux)],fill=color)


def secret_mark(d,x,y):
    d.polygon([(x,y-8),(x+8,y),(x,y+8),(x-8,y)],fill="#A55A0C")
    d.ellipse((x-2,y-2,x+2,y+2),fill=WHITE)


def canvas(title,subtitle,number):
    im=Image.new("RGB",(1800,1080),PAPER)
    d=ImageDraw.Draw(im)
    label(d,(57,43),"鲸魂曲   /   正式关卡施工蓝图",19,MUTED)
    label(d,(57,100),title,46)
    label(d,(59,151),subtitle,22,MUTED)
    label(d,(1742,55),number,20,MUTED,"rm")
    return im,d


def render_map(data):
    rooms=data["rooms"]
    im,d=canvas("六幕环状拓扑","沿实线读去程，沿朱红箭头读逃亡。每个屏格对应 32 x 18 格地形。","图 01 / 02")
    panel(d,(49,192,1314,980))
    panel(d,(1332,192,1750,980))
    coords=[screen_cell(r,s) for r in rooms for s in r["core_decision"]]
    minx,miny=map(min,zip(*coords))
    maxx,maxy=map(max,zip(*coords))
    cw,ch=1200/(maxx-minx+1),738/(maxy-miny+1)
    def xy(x,y):
        return (79+(x-minx)*cw,216+(y-miny)*ch)
    for r in rooms:
        gx,gy=r["grid_origin"]
        w,h=tiles(r)
        x,y=xy(gx,gy)
        x2,y2=xy(gx+w/32,gy+h/18)
        box=(x+15,y+13,x2-15,y2-13)
        col=PALETTE[r["act"]-1]
        panel(d,box,col,col,12)
        cx,cy=(x+x2)/2,(y+y2)/2
        label(d,(cx,cy-14),r["id"],18,ACT_INK[r["act"]-1],"mm")
        label(d,(cx,cy+16),r["name"],24,INK,"mm")
        if r["screens"]>1:
            for s in r["core_decision"]:
                sx,sy=xy(*screen_cell(r,s))
                is_right = w > 32 and s["cell"][0] > 0
                number_x = sx + cw - 38 if is_right else sx + 23
                number_y = sy + ch - 23 if (h > 18 and s["cell"][1]) or is_right else sy + 24
                label(d,(number_x,number_y),f'{s["screen"]:02}',14,ACT_INK[r["act"]-1])
        z=r["fake_wall_secret"]
        if z:
            s=next(s for s in r["core_decision"] if s["screen"]==z["screen"])
            sx,sy=xy(*screen_cell(r,s))
            secret_mark(d,sx+cw-30,sy+27)
    for ends in edge_index(rooms).values():
        # 双向主线以无箭头实线绘制；其他边精确指向目标端。
        r,c=next((r,c) for r,c in ends if c["exit"])
        x1,y1,x2,y2=door_line(r,c)
        cx,cy=xy((x1+x2)/64,(y1+y2)/36)
        ux,uy={"left":(-1,0),"right":(1,0),"up":(0,-1),"down":(0,1)}[c["side"]]
        margin=15 if ux else 13
        p,q=(cx-ux*margin,cy-uy*margin),(cx+ux*margin,cy+uy*margin)
        if c["kind"]=="main":
            d.line((p,q),DARK,width=4)
        else:
            col=RETURN if c["kind"]=="return" else ESCAPE
            arrow(d,p,q,col,dashed=c["kind"] in ("return","escape_high"))
    lx=1360
    label(d,(lx,228),"读图",25)
    for i,(color,desc,dash) in enumerate([(DARK,"去程主路，可折返",False),(RETURN,"跨幕回流，只从后幕进入",True),
                                              (ESCAPE,"逃亡主路，向海面推进",False),(ESCAPE,"逃亡支路，重走旧齿上廊",True)]):
        y=278+i*43
        if i: arrow(d,(lx,y),(lx+48,y),color,dashed=dash)
        else: d.line((lx,y,lx+48,y),color,width=4)
        label(d,(lx+68,y),desc,19)
    secret_mark(d,lx+21,450)
    label(d,(lx+68,450),"K14 假墙，内有果实或回路",19)
    d.line((lx,485,1722,485),RULE,width=2)
    label(d,(lx,527),"三条跨幕回流",24)
    returns = sorted((ends for ends in edge_index(rooms).values() if ends[0][1]["kind"]=="return"),
                     key=lambda ends: ends[0][1]["edge"])
    for i,ends in enumerate(returns):
        r,c=next((r,c) for r,c in ends if c["exit"])
        y=572+i*40
        label(d,(lx,y),c["edge"],18,RETURN)
        label(d,(lx+46,y),r["id"],20)
        arrow(d,(lx+134,y),(lx+167,y),RETURN,3,True)
        label(d,(lx+184,y),c["room"],20)
    d.line((lx,681,1722,681),RULE,width=2)
    label(d,(lx,721),"器官与房型",24)
    for i,name in enumerate(data["act_names"]):
        x=lx+(i%2)*183
        y=770+(i//2)*40
        d.ellipse((x,y-8,x+16,y+8),fill=PALETTE[i],outline=ACT_INK[i])
        label(d,(x+25,y),f"{i+1}  {name}",18)
    label(d,(lx,910),"横宽为长廊，纵长为竖井。",19,MUTED)
    label(d,(lx,943),"角标数字为多屏房的游玩屏序。",18,MUTED)
    label(d,(58,1024),"归途在旧胃分流。直穿齿门可抵达海面，也可下落重访水囊与船骨，沿白布回到同一终锚。",21)
    im.save(ROOT/MAP)


def render_matrix(data):
    im,d=canvas("知识锁的三次相遇","从左向右读同一条规则。房号定位施工卡，末列动作是玩家独立完成的验收点。","图 02 / 02")
    curriculum=lessons(data["rooms"])
    lefts=(439,874,1309)
    for x,title,caption in zip(lefts,("无字初见","进阶变体","综合考"),("看见因果","改变条件","自行判断")):
        label(d,(x,209),title,27)
        label(d,(x+139,209),caption,18,MUTED)
    label(d,(65,209),"知识锁",26)
    for i,(k,name) in enumerate(sorted(data["lock_names"].items())):
        y=244+i*44
        if i%2==0:
            panel(d,(50,y,1750,y+43),WHITE,WHITE,7)
        label(d,(67,y+22),k,20,MUTED)
        label(d,(137,y+22),name,22)
        for x,stage in zip(lefts,STAGES):
            r,e=curriculum[k][stage][0]
            a=r["act"]-1
            panel(d,(x,y+6,x+95,y+37),PALETTE[a],PALETTE[a],7)
            label(d,(x+48,y+22),r["id"],19,ACT_INK[a],"mm")
            label(d,(x+109,y+22),f'{e["screen"]:02} 屏',17,MUTED)
            label(d,(x+179,y+22),e["action"],21)
    d.line((58,1008,1745,1008),RULE,width=2)
    label(d,(60,1040),"房号首位为幕次。同屏的两项考点共用一次选择或同一段连续动作。",19,MUTED)
    im.save(ROOT/MATRIX)


def main():
    try:
        data=json.loads((ROOT/"blueprint_data.json").read_text(encoding="utf-8"))
        checks=audit(data)
    except (KeyError,ValueError,IndexError,TypeError,StopIteration,ZeroDivisionError) as exc:
        print(f"FAIL  蓝图结构或引用无效  {exc}",file=sys.stderr)
        return 1
    for name,ok,detail in checks:
        print(f"{'PASS' if ok else 'FAIL'}  {name}  {detail}")
    passed=sum(ok for _,ok,_ in checks)
    print(f"合规审计  {passed}/{len(checks)}  {passed/len(checks):.0%}")
    if passed != len(checks):
        return 1
    render_map(data)
    render_matrix(data)
    print(f"已绘制  {MAP}\n已绘制  {MATRIX}")
    return 0


if __name__=="__main__":
    raise SystemExit(main())
