"""按真实门与目标出生点配准去程、归途；所有坐标均为整格。"""
from itertools import pairwise


def properties(obj):
    return {v["name"]:v["value"] for v in obj["properties"]}


def overlap(a,b):
    x,y,w,h = a
    u,v,s,t = b
    return min(x+w,u+s)-max(x,u), min(y+h,v+t)-max(y,v)


def contact(a,b):
    dx,dy = overlap(a,b)
    return (dx==0 and dy>0) or (dy==0 and dx>0)


def center(obj):
    middle = obj["height"]/2
    return obj["x"]+obj["width"]/2, obj["y"]+(-middle if "gid" in obj else middle)


def ports(maps):
    spawns, exits = {}, []
    for rid, room in maps.items():
        for obj in room["layers"][2]["objects"]:
            p = properties(obj)
            xy = center(obj)
            if obj["type"] == "Spawn":
                spawns[rid,p["spawn_id"]] = xy
            elif obj["type"] == "ExitDoor":
                exits.append((rid,p["target_room"],p["direction"],xy,p["target_spawn"]))
    return {(a,b):(direction,src,spawns[b,spawn]) for a,b,direction,src,spawn in exits}


def aligned(a,b,port):
    side,src,dst = port
    dx,dy = overlap(a,b)
    if dx != 0 or dy <= 0 or (side=="right") != (a[0]<b[0]):
        return False
    if (dst[0] < b[2]/2) != (side=="right"):
        return False
    return a[1]+src[1] == b[1]+dst[1]


def solve(maps, blueprint):
    path = list(maps)
    links = ports(maps)
    for a,b in pairwise(path):
        if b not in [e["to"] for e in blueprint[a]["exits"]]:
            raise ValueError(f"蓝图主路缺少 {a} → {b}")
    turn = next(i for i,(a,b) in enumerate(pairwise(path)) if
                links[a,b][0]=="right" and links[b,path[i+2]][0]=="left")
    out_ids, back_ids = path[:turn+1], path[turn+1:]
    sizes = {k:(v["width"],v["height"]) for k,v in maps.items()}

    def strip(ids):
        x=y=0
        result = {}
        for i,k in enumerate(ids):
            if i:
                prev = ids[i-1]
                side,src,dst = links[prev,k]
                x += sizes[prev][0] if side=="right" else -sizes[k][0]
                y += round((src[1]-dst[1])/16)
            result[k] = (x,y,*sizes[k])
        return result

    outward = strip(out_ids)
    returning = strip(back_ids)
    # 枚举两条动线的接缝注册位置。归途可以在一个接缝改变地坪高度，
    # 让较高的房间越过脑区外墙。每个候选的位置均由接边条件直接给出。
    last = outward[out_ids[-1]]
    x0,y0,w0,h0 = last
    _,_,w1,h1 = returning[back_ids[0]]
    shifts = {(x,y) for x in range(x0-w1+1,x0+w0) for y in (y0-h1,y0+h0)}
    shifts.update((x,y) for x in (x0-w1,x0+w0) for y in range(y0-h1+1,y0+h0))
    best = None
    best_boxes = None
    # 在第一块归途房与脑区相接的范围内，最大有意义的高度调整受共享侧边长度限定。
    variants = [(0,0)]
    for i in range(1,len(back_ids)):
        left,right = (returning[k] for k in back_ids[i-1:i+1])
        for dy in range(left[1]-right[1]-right[3]+1,left[1]+left[3]-right[1]):
            if dy:
                variants.append((i,dy))
    inside = [(k,v) for k,v in outward.items() if v[0]+v[2]>=x0-sum(sizes[k][0] for k in back_ids)]
    fixed_score = sum(aligned(tuple(n*16 for n in outward[a]),tuple(n*16 for n in outward[b]),p)
                      for (a,b),p in links.items() if a in outward and b in outward)
    variable = [(a,b,p) for (a,b),p in links.items() if a not in outward or b not in outward]
    primary = set(pairwise(path))
    for ox,oy in sorted(shifts):
        # 横向范围与高度调整无关，只检查可能相交的去程房。
        nearby = {k:[v for _,v in inside if min(v[0]+v[2],x+ox+w)>max(v[0],x+ox)]
                  for k,(x,y,w,h) in returning.items()}
        for cut,dy in variants:
            back = {}
            for i,k in enumerate(back_ids):
                x,y,w,h = returning[k]
                y += oy + (dy if i>=cut else 0)
                if any(v[1]<y+h and y<v[1]+v[3] for v in nearby[k]):
                    break
                back[k] = (x+ox,y,w,h)
            else:
                grid = {**outward, **back}
                boxes = {k:tuple(n*16 for n in v) for k,v in grid.items()}
                aligned_count = fixed_score+sum(aligned(boxes[a],boxes[b],p) for a,b,p in variable)
                contacts = sum(contact(grid[a],grid[b]) for a,b,_ in variable)
                # 物理邻接和门向优先；平局选择门到落点总距离最短的接法。
                distances = {(a,b):abs(boxes[a][0]+p[1][0]-boxes[b][0]-p[2][0])+
                                   abs(boxes[a][1]+p[1][1]-boxes[b][1]-p[2][1]) for a,b,p in variable}
                main_distance = sum(d for edge,d in distances.items() if edge in primary)
                score = (aligned_count, contacts, -main_distance, -sum(distances.values()), -abs(dy), -abs(ox-x0))
                if best is None or score>best:
                    best,best_boxes = score,boxes
    if best_boxes is None:
        raise ValueError("找不到零重叠布局")
    min_y = min(v[1] for v in best_boxes.values())
    return {k:(x,y-min_y,w,h) for k,(x,y,w,h) in best_boxes.items()}


def certify_optimum(maps, boxes, executable):
    """用整数差分约束排除所有更优摆法，不固定两排、房号次序或去程方向。"""
    import subprocess
    from itertools import combinations

    primary = list(pairwise(maps))
    links = ports(maps)
    program = ["(set-logic QF_LIA)", "(set-option :timeout 60000)"]
    sizes = {rid:(m["width"],m["height"]) for rid,m in maps.items()}
    for rid in maps:
        program.extend(f"(declare-const {axis}{rid} Int)" for axis in ("x","y"))
    # 平移不改变任何接缝，故可任选一个原点。
    program.extend(["(assert (= xR01 0))","(assert (= yR01 0))"])

    def contact_symbol(a,b):
        return "c"+"".join(sorted((a,b)))

    for a,b in combinations(maps,2):
        w,h = sizes[a]
        u,v = sizes[b]
        dx,dy = f"(- x{b} x{a})",f"(- y{b} y{a})"
        program.append(f"(assert (or (>= {dx} {w}) (<= {dx} {-u}) (>= {dy} {h}) (<= {dy} {-v})))")
        if (a,b) in links or (b,a) in links:
            vertical = f"(and (or (= {dx} {w}) (= {dx} {-u})) (> {dy} {-v}) (< {dy} {h}))"
            horizontal = f"(and (or (= {dy} {h}) (= {dy} {-v})) (> {dx} {-u}) (< {dx} {w}))"
            program.append(f"(define-fun {contact_symbol(a,b)} () Bool (or {vertical} {horizontal}))")
    program.extend(f"(assert {contact_symbol(a,b)})" for a,b in primary)
    for (a,b),(side,src,dst) in links.items():
        right = side=="right"
        dy = src[1]-dst[1]
        constraint = "false"
        if (dst[0]<sizes[b][0]*8)==right and dy%16==0:
            dx = sizes[a][0] if right else -sizes[b][0]
            constraint = f"(and (= (- x{b} x{a}) {dx}) (= (- y{b} y{a}) {int(dy//16)}))"
        program.append(f"(define-fun a{a}{b} () Bool {constraint})")

    def total(terms):
        return "(+ "+" ".join(f"(ite {t} 1 0)" for t in terms)+")"

    main_sum = total(f"a{a}{b}" for a,b in primary)
    all_sum = total(f"a{a}{b}" for a,b in links)
    edge_sum = total(contact_symbol(a,b) for a,b in links)
    main_count = sum(aligned(boxes[a],boxes[b],links[a,b]) for a,b in primary)
    all_count = sum(aligned(boxes[a],boxes[b],p) for (a,b),p in links.items())
    edge_count = sum(contact(boxes[a],boxes[b]) for a,b in links)
    questions = (f"(> {main_sum} {main_count})",f"(> {all_sum} {all_count})",
                 f"(and (= {main_sum} {main_count}) (= {all_sum} {all_count}) (> {edge_sum} {edge_count}))")
    for expr in questions:
        program.extend(["(push)",f"(assert {expr})","(check-sat)","(pop)"])
    result = subprocess.run([executable,"-in"],input="\n".join(program),text=True,capture_output=True,check=True)
    if result.stdout.split()!=["unsat"]*3:
        raise ValueError("尚未证明布局最优，整数求解结果："+result.stdout.strip())
    return f"整数求解已证明：主路对向同高上限 {main_count}，全部有向出口上限 {all_count}；在此条件下最多 {edge_count} 个出口共边。"
