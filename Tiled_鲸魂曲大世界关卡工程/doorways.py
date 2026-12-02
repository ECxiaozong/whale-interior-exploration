"""以世界格坐标规划共边门，再在房间的材质网格上开洞和接边。"""
from math import ceil, floor

from layout import contact, overlap, properties


def cut_mouth(room, grid, box, side, start):
    x,y,w,h = (v//16 for v in box)
    horizontal = side in ("left","right")
    along = start - (y if horizontal else x)
    limit = w if horizontal else h
    for depth in range(limit):
        if horizontal:
            col = w-1-depth if side=="right" else depth
            # 两边共用一段水平门槛。房内若有高差，每两格下降一级接回原地坪。
            floor = min(h-1, along+3+max(0,(depth-1)//2))
            passage = [(floor-i)*w+col for i in (3,2,1)]
            if depth>=3 and h-1-floor<=2 and not any(grid[i] for i in passage):
                break
            if grid[floor*w+col] not in (1,3):
                grid[floor*w+col] = 1
        else:
            row = h-1-depth
            passage = [row*w+along+i for i in range(3)]
            if depth>=3 and not any(grid[i] for i in passage):
                break
        for i in passage:
            grid[i] = 0
    else:
        raise ValueError(f"{room} 的 {side} 门未接入房内净空")
    if horizontal:
        return ((w-1)*16 if side=="right" else 0, along*16,16,48)
    return (along*16,(h-1)*16,48,16)


def place_exit(door, spawn, side, mouth, destination, objects):
    door["x"],door["y"],door["width"],door["height"] = mouth
    next(p for p in door["properties"] if p["name"]=="direction")["value"] = side
    x,y,w,h = destination
    if side in ("left","right"):
        spawn["y"] = y+h
        inside = x+w if side=="right" else x-spawn["width"]
        blockers = [(o["x"],o["y"]-o["height"],o["width"],o["height"]) for o in objects
                    if o["type"] in ("Gate","Crate","HeavyAnchor","MirrorBridge","PurpleCandle","Salt","AcidRaft")]
        # R08 的压力闸贴着门内侧，在闸外的门槛落脚即可保留机关。
        for candidate in (inside,x):
            body = (candidate,spawn["y"]-spawn["height"],spawn["width"],spawn["height"])
            if all(min(overlap(body,obstacle))<=0 for obstacle in blockers):
                spawn["x"] = candidate
                break
        else:
            raise ValueError(f"{spawn['name']} 的门槛被机关占用")
    else:
        spawn["x"] = x+(w-spawn["width"])/2
        spawn["y"] = spawn["height"]+2 if side=="down" else y


def shaft_plan(upper, lower, maps, boxes, grids, reserved):
    # 按世界列同时选址；把两侧平台、站立空间和实体锚点一起计入。
    ux,uy,uw,uh = (v//16 for v in boxes[upper])
    lx,ly,lw,lh = (v//16 for v in boxes[lower])

    def objects_in(rid):
        taken = set()
        for o in maps[rid]["layers"][2]["objects"]:
            if o["type"] == "ExitDoor":
                continue
            # 图块对象的 y 在脚底。需要保留骨箱、祭坛等完整的占地。
            x, y = o["x"], o["y"]-o["height"]
            taken.update((i,j) for i in range(floor(x/16),ceil((x+o["width"])/16))
                         for j in range(floor(y/16),ceil(o["y"]/16)))
        return taken

    upper_objects = objects_in(upper)
    lower_objects = objects_in(lower)
    best = None
    lo, hi = max(ux,lx)+1, min(ux+uw,lx+lw)-4
    for start in range(lo,hi+1):
        a, b = start-ux, start-lx
        if not (1 <= a <= uw-4 and 3 <= b <= lw-6):
            continue
        top = {(i,j) for i in range(a-1,a+4) for j in range(uh-4,uh)}
        column = {(i,j) for i in range(b,b+3) for j in range(lh)}
        if top & (upper_objects | reserved[upper]) or column & (lower_objects | reserved[lower]):
            continue
        # 从脑区落到归途的右端，让玩家向左穿过断后机关。
        if lower == "R27" and b+1 < lw-8:
            continue
        base = lh-1
        if any(grids[lower][base*lw+i] not in (1,2,3,4) for i in range(b,b+3)):
            continue
        for phase in (0,1):
            steps = []
            excavation = 0
            for n,row in enumerate(range(3,base,3)):
                left = b-2 if (n+phase)%2==0 else b+3
                ledge = [(left,row),(left+1,row)]
                standing = {(i,j) for i,_ in ledge for j in range(row-2,row+1)}
                if standing & (lower_objects | reserved[lower]):
                    break
                if any(grids[lower][j*lw+i] > 4 for i,j in standing):
                    break
                excavation += sum(bool(grids[lower][j*lw+i]) for i,j in standing if j<row)
                steps.extend(ledge)
            if len(steps) != 2*len(range(3,base,3)):
                continue
            cost = sum(bool(grids[lower][j*lw+i]) for i,j in column if j<base)
            center = (lo+hi)/2
            score = (-cost-excavation, -abs(start-center))
            if best is None or score > best[0]:
                best = score,start,top,column,steps
    if best is None:
        raise ValueError(f"{upper} / {lower} 没有避开实体的竖井位置")
    _,start,top,column,steps = best
    reserved[upper].update(top)
    reserved[lower].update(column)
    reserved[lower].update((i,row) for i,j in steps for row in range(j-2,j+1))
    return start, steps


def carve(maps, boxes, grids, wind_gid):
    opposite = dict(left="right", right="left", up="down", down="up")
    spawns, seams = {}, {}
    reserved = {rid:set() for rid in maps}
    for rid,m in maps.items():
        for obj in m["layers"][2]["objects"]:
            p = properties(obj)
            if obj["type"]=="Spawn":
                spawns[rid,p["spawn_id"]] = obj
            elif obj["type"]=="ExitDoor":
                dst = p["target_room"]
                if contact(boxes[rid],boxes[dst]):
                    key = tuple(sorted((rid,dst)))
                    seams.setdefault(key,[]).append((rid,dst,p["target_spawn"],obj))

    # 先定侧门，防止竖井或骨台占用它们的地坪、净空及出生点。
    def horizontal(pair):
        x,y,w,h = boxes[pair[0]]
        u,v,s,t = boxes[pair[1]]
        return x+w==u or u+s==x

    for pair in sorted(seams, key=lambda pair:not horizontal(pair)):
        a,b,target,door = seams[pair][0]
        x,y,w,h = boxes[a]
        u,v,s,t = boxes[b]
        if horizontal(pair):
            side = "right" if x+w==u else "left"
            start = min(y+h,v+t)//16-4
            mouths = {}
            for rid,face in ((a,side),(b,opposite[side])):
                mouth = cut_mouth(rid,grids[rid],boxes[rid],face,start)
                mouths[rid] = mouth
                col,row = mouth[0]//16,mouth[1]//16
                for depth in range(3):
                    cx = col-depth if face=="right" else col+depth
                    reserved[rid].update((cx,j) for j in range(row-1,row+4))
                grids[rid][(row-1)*maps[rid]["width"]+col] = 1
        else:
            side = "down" if y+h==v else "up"
            upper,lower = (a,b) if side=="down" else (b,a)
            start,steps = shaft_plan(upper,lower,maps,boxes,grids,reserved)
            mouths = {}
            for rid,face in ((upper,"down"),(lower,"up")):
                cols,rows = maps[rid]["width"],maps[rid]["height"]
                col = start-boxes[rid][0]//16
                row = rows-1 if face=="down" else 0
                grid = grids[rid]
                for i in (col-1,col+3):
                    if grid[row*cols+i] not in (1,3):
                        grid[row*cols+i] = 1
                mouths[rid] = (col*16,row*16,48,16)
                if face=="down":
                    cut_mouth(rid,grid,boxes[rid],face,start)
                    for j in range(row-2,row):
                        for i in (col-1,col+3):
                            grid[j*cols+i] = 0
                else:
                    wind = maps[rid]["layers"][1]["data"]
                    for j in range(rows-1):
                        for i in range(col,col+3):
                            grid[j*cols+i] = 0
                            wind[j*cols+i] = wind_gid
                    for i,j in steps:
                        for head in (j-2,j-1):
                            grid[head*cols+i] = 0
                        if not grid[j*cols+i]:
                            grid[j*cols+i] = 1
        for src,dst,target,door in seams[pair]:
            place_exit(door,spawns[dst,target],side if src==a else opposite[side],mouths[src],mouths[dst],
                       maps[dst]["layers"][2]["objects"])


def autotile(grid, w, h, groups, slots):
    # LDtk 的 47 个形状只在相邻两条边都相连时才区分其夹角。
    by_mask = {}
    for kind,group in enumerate(groups,1):
        for rule in group["rules"]:
            mask = tuple(n==kind for n in rule["pattern"])
            by_mask[kind,mask] = rule["tileRectsIds"][0][0]
    data = []
    for i,kind in enumerate(grid):
        if not kind:
            data.append(0)
            continue
        x,y = i%w,i//w
        neighbors = [0<=x+dx<w and 0<=y+dy<h and grid[(y+dy)*w+x+dx]==kind
                     for dy in (-1,0,1) for dx in (-1,0,1)]
        for corner,a,b in ((0,1,3),(2,1,5),(6,3,7),(8,5,7)):
            neighbors[corner] = neighbors[corner] and neighbors[a] and neighbors[b]
        art = by_mask[kind,tuple(neighbors)]
        data.append(1+slots[kind,art])
    return data
