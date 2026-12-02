"""按四层鲸体剖面排列六幕，房框尺寸始终来自源关卡。"""
from itertools import combinations, pairwise


def properties(obj):
    return {v["name"]:v["value"] for v in obj["properties"]}


def overlap(a,b):
    x,y,w,h = a
    u,v,s,t = b
    return min(x+w,u+s)-max(x,u), min(y+h,v+t)-max(y,v)


def contact(a,b):
    dx,dy = overlap(a,b)
    return (dx==0 and dy>0) or (dy==0 and dx>0)


# 每组为一幕，坐标单位是 16 像素格。负高度标出肺穹顶，导出时整体平移。
ACT_ORIGINS = (
    ((-8,31), (24,25), (60,33), (90,29)),
    ((75,49), (111,49), (149,45), (144,69), (184,71), (185,43)),
    ((179,19), (217,19), (261,19), (238,-7), (280,-4), (297,19)),
    ((282,45), (320,45), (360,47), (361,27), (397,21)),
    ((381,3), (415,-1), (453,-3), (451,25), (423,47)),
    ((392,73), (342,71), (286,71), (240,73), (220,92)),
)


def solve(maps, blueprint):
    from build_tiled_world import IDS

    coords = [xy for act in ACT_ORIGINS for xy in act]
    top = min(y for x,y in coords)
    left = min(x for x,y in coords)
    boxes = {rid:((x-left)*16,(y-top)*16,maps[rid]["width"]*16,maps[rid]["height"]*16)
             for rid,(x,y) in zip(IDS, coords, strict=True)}
    for a,b in combinations(IDS,2):
        dx,dy = overlap(boxes[a],boxes[b])
        if min(dx,dy)>0:
            raise ValueError(f"{a} 和 {b} 房框重叠")
        if min(dx,dy)==0 and 0<max(dx,dy)<80:
            raise ValueError(f"{a} 和 {b} 的共边不足五格")
    for a,b in pairwise(IDS):
        if b not in [e["to"] for e in blueprint[a]["exits"]]:
            raise ValueError(f"蓝图主路缺少 {a} → {b}")
        if not contact(boxes[a], boxes[b]) or max(overlap(boxes[a], boxes[b])) < 80:
            raise ValueError(f"{a} → {b} 没有足够的共边")
    return boxes
