"""以世界格坐标规划共边门，再在房间的材质网格上开洞和接边。"""
from layout import contact, properties


def cut_mouth(room, grid, box, side, start):
    x,y,w,h = (v//16 for v in box)
    horizontal = side in ("left","right")
    along = start - (y if horizontal else x)

    def cell(depth, offset):
        if side == "left":
            return (along+offset)*w + depth
        if side == "right":
            return (along+offset)*w + w-1-depth
        if side == "up":
            return depth*w + along+offset
        return (h-1-depth)*w + along+offset

    # 门内保留一整格落点，并穿过较厚的边墙，直到与房内净空连通。
    limit = w if horizontal else h
    for depth in range(limit):
        passage = [cell(depth,i) for i in range(3)]
        if depth >= 3 and not any(grid[i] for i in passage):
            break
        for i in passage:
            grid[i] = 0
        if horizontal:
            floor = cell(depth,3)
            if grid[floor] not in (1,3):
                grid[floor] = 1
    else:
        raise ValueError(f"{room} 的 {side} 门未接入房内净空")
    if horizontal:
        return ((w-1)*16 if side=="right" else 0, along*16,16,48)
    return (along*16,(h-1)*16 if side=="down" else 0,48,16)


def carve(maps, boxes, grids):
    opposite = dict(left="right", right="left", up="down", down="up")
    spawns, doors = {}, []
    for rid,m in maps.items():
        for obj in m["layers"][2]["objects"]:
            p = properties(obj)
            if obj["type"]=="Spawn":
                spawns[rid,p["spawn_id"]] = obj
            elif obj["type"]=="ExitDoor" and contact(boxes[rid],boxes[p["target_room"]]):
                doors.append((rid,p["target_room"],p["target_spawn"],obj))

    mouths = {}
    for a,b,target,door in doors:
        x,y,w,h = boxes[a]
        u,v,s,t = boxes[b]
        if x+w==u or u+s==x:
            side = "right" if x+w==u else "left"
            # 让门槛贴合原来脚下的地坪，在共边范围内保留一格承重地板。
            floor = round((y+door["y"]+door["height"])/16)
            start = min(max(floor-3,max(y,v)//16),(min(y+h,v+t)//16)-4)
            if start < max(y,v)//16:
                raise ValueError(f"{a} → {b} 共边过短")
        else:
            side = "down" if y+h==v else "up"
            center = int((x+door["x"]+door["width"]/2)//16)
            start = min(max(center-1,max(x,u)//16+1),min(x+w,u+s)//16-4)
            if start < max(x,u)//16:
                raise ValueError(f"{a} → {b} 共边过窄")
        if (a,b) not in mouths:
            for rid,other,face in ((a,b,side),(b,a,opposite[side])):
                mouths[rid,other] = cut_mouth(rid,grids[rid],boxes[rid],face,start)
        door["x"],door["y"],door["width"],door["height"] = mouths[a,b]
        next(p for p in door["properties"] if p["name"]=="direction")["value"] = side
        sx,sy,sw,sh = mouths[b,a]
        spawn = spawns[b,target]
        if side in ("left","right"):
            spawn["x"] = sx+sw if side=="right" else sx-spawn["width"]
            spawn["y"] = sy+sh
        else:
            spawn["x"] = sx+(sw-spawn["width"])/2
            spawn["y"] = sy+sh+spawn["height"] if side=="down" else sy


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
