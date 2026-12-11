#!/usr/bin/env python3
"""空间洪泛可达性、房间职能原型推断与有向图强连通（Tarjan SCC / 环路）分析模块。"""
from collections import deque


def analyze_space(w: int, h: int, solid: set, fluids: dict, seeds: list) -> dict:
    total = max(1, w * h)
    geom_open = total - len(solid)
    q = deque()
    visited = set()
    for sx, sy in seeds:
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = sx + dx, sy + dy
            if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in solid and (nx, ny) not in visited:
                visited.add((nx, ny))
                q.append((nx, ny))
    if not visited:
        for y in range(h):
            for x in range(w):
                if (x, y) not in solid:
                    visited.add((x, y))
                    q.append((x, y))
                    break
            if visited:
                break
    while q:
        cx, cy = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in solid and (nx, ny) not in visited:
                visited.add((nx, ny))
                q.append((nx, ny))

    reach = len(visited)
    sealed_void = max(0, geom_open - reach)
    water = sum(1 for c in visited if fluids.get(c) in (1, 6))
    acid = sum(1 for c in visited if fluids.get(c) == 2)
    wind = sum(1 for c in visited if fluids.get(c) in (3, 4, 5))

    # 统计单屏独立腔室数(>=6格)与横向分栏节律(对标 Animal Well 均值3.72腔/屏、行均6.60次交替)
    c_vis, chambers = set(), 0
    for y in range(h):
        for x in range(w):
            if (x, y) not in solid and (x, y) not in c_vis:
                sz, dq = 0, deque([(x, y)])
                c_vis.add((x, y))
                while dq:
                    cx, cy = dq.popleft()
                    sz += 1
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in solid and (nx, ny) not in c_vis:
                            c_vis.add((nx, ny))
                            dq.append((nx, ny))
                if sz >= 6:
                    chambers += 1
    row_rhythm = sum(sum(1 for x in range(1, w) if ((x, y) in solid) != ((x - 1, y) in solid)) for y in range(h)) / max(1, h)
    return {
        "geom_open_pct": round(100.0 * geom_open / total, 1),
        "free_conn_pct": round(100.0 * reach / total, 1),
        "sealed_void_pct": round(100.0 * sealed_void / total, 1),
        "water_pct": round(100.0 * water / total, 1),
        "acid_pct": round(100.0 * acid / total, 1),
        "wind_pct": round(100.0 * wind / total, 1),
        "chambers": chambers,
        "row_rhythm": round(row_rhythm, 2),
    }


def analyze_platform_jumps(w: int, h: int, solid: set, oneway: set, fluids: dict, seeds: list) -> dict:
    """静态平台跳跃图预检：提取具有2格站立净空的台面段，分别估算空手(L0)与虾炮/流体(L2)可达台面占比。"""
    support = solid | oneway
    segs = []
    for y in range(2, h):
        x = 1
        while x < w - 1:
            if (x, y) in support and (x, y - 1) not in solid and (x, y - 2) not in solid:
                x0 = x
                while x + 1 < w - 1 and (x + 1, y) in support and (x + 1, y - 1) not in solid and (x + 1, y - 2) not in solid:
                    x += 1
                segs.append((y, x0, x))
            x += 1
    if not segs:
        return {"l0_pct": 100.0, "l2_pct": 100.0, "high_ledges": []}

    starts = set()
    for sx, sy in seeds:
        for idx, (py, x0, x1) in enumerate(segs):
            if py >= sy and x0 - 2 <= sx <= x1 + 2:
                if not any(( min( max(sx, x0), x1 ), ry) in solid for ry in range(sy, py)):
                    starts.add(idx)
                    break
    if not starts:
        starts.add(0)

    def hgap(a, b):
        return max(0, max(a[1], b[1]) - min(a[2], b[2]) - 1)

    def has_lift(a, b):
        lo, hi = min(a[1], b[1]) - 1, max(a[2], b[2]) + 1
        y_top, y_bot = min(a[0], b[0]) - 1, max(a[0], b[0])
        return any(fluids.get((cx, cy)) in (1, 3, 6) for cx in range(lo, hi + 1) for cy in range(y_top, y_bot + 1))

    def bfs_jump(mode_l2: bool) -> set:
        vis = set(starts)
        dq = deque(starts)
        while dq:
            u = dq.popleft()
            ay, ax0, ax1 = segs[u]
            for v, (by, bx0, bx1) in enumerate(segs):
                if v in vis:
                    continue
                gap = hgap(segs[u], segs[v])
                rise = ay - by  # >0 表示向上跳
                ok = False
                if rise > 0:
                    ok = (rise <= 3 and gap <= 4) if not mode_l2 else ((rise <= 8 and gap <= 8) or (gap <= 6 and has_lift(segs[u], segs[v])))
                elif rise == 0:
                    ok = gap <= (5 if not mode_l2 else 9)
                else:
                    drop = -rise
                    ok = gap <= (4 + drop // 2 if not mode_l2 else 8 + drop // 2)
                if ok:
                    vis.add(v)
                    dq.append(v)
        return vis

    l0_vis = bfs_jump(False)
    l2_vis = bfs_jump(True)
    high_ledges = [f"y={segs[i][0]},x={segs[i][1]}..{segs[i][2]}" for i in range(len(segs)) if i not in l2_vis]
    return {
        "l0_pct": round(100.0 * len(l0_vis) / len(segs), 0),
        "l2_pct": round(100.0 * len(l2_vis) / len(segs), 0),
        "high_ledges": high_ledges[:4],
    }


def infer_archetype(rid: str, w: int, h: int, neighbors: set, space: dict, flags: dict) -> str:
    if "_S" in rid.upper() or (len(neighbors) == 1 and flags.get("has_collectible") and not flags.get("has_altar")):
        return "Secret"
    if len(neighbors) >= 3:
        return "Hub"
    if space["water_pct"] >= 6.0 or (flags.get("has_altar") and space["free_conn_pct"] >= 42.0 and not flags.get("has_puzzle")):
        return "Sanctuary"
    if flags.get("has_puzzle") or flags.get("has_brittle"):
        return "Lab"
    if w > 32 or h > 18 or space["wind_pct"] >= 3.0 or len(neighbors) == 2:
        return "Corridor"
    return "Lab"


def analyze_topology(records: dict) -> dict:
    """对 records[rid] 构建有向图，检测断链错门、独立环路数、良性单向回环与死胡同陷阱分量（Sink SCC）。"""
    nodes = sorted(records.keys())
    node_set = set(nodes)
    adj = {u: set() for u in nodes}
    undir = {u: set() for u in nodes}
    broken_links = []
    deferred = set()
    external_Neighbors = set()

    for u, rec in records.items():
        for d in rec["door_structs"]:
            v = d["target_room"]
            t_spawn = d["target_spawn"]
            if not v or v == "?":
                broken_links.append(f"{u} 存在未填 target_room 的出口@({d['x']},{d['y']})")
                continue
            if v not in node_set:
                external_Neighbors.add(f"{u}->{v}")
                continue
            if t_spawn and records[v]["spawns"] and t_spawn not in records[v]["spawns"]:
                broken_links.append(f"{u}->{v} 指向不存在的出生点 '{t_spawn}' (可用: {sorted(records[v]['spawns'])})")
            if rec.get("act") != records[v].get("act") and (
                    rec.get("defer_cross_act") or records[v].get("defer_cross_act")):
                deferred.add(f"{u}->{v}")
                continue
            if v != u:
                adj[u].add(v)
                undir[u].add(v)
                undir[v].add(u)

    # 无向连通分量与独立环路数 β1 = |E_undir| - |V| + C
    seen = set()
    comp_count = 0
    for u in nodes:
        if u not in seen:
            comp_count += 1
            dq = deque([u])
            seen.add(u)
            while dq:
                cur = dq.popleft()
                for nxt in undir[cur]:
                    if nxt not in seen:
                        seen.add(nxt)
                        dq.append(nxt)
    undir_edges = sum(len(v) for v in undir.values()) // 2
    cycle_rank = max(0, undir_edges - len(nodes) + comp_count)

    # Tarjan 强连通分量（区分「良性单向回环」与「有去无回死锁陷阱」）
    index, lowlink, stack, on_stack, sccs = {}, {}, [], set(), []
    timer = [0]

    def strongconnect(v):
        index[v] = lowlink[v] = timer[0]
        timer[0] += 1
        stack.append(v)
        on_stack.add(v)
        for w in adj[v]:
            if w not in index:
                strongconnect(w)
                lowlink[v] = min(lowlink[v], lowlink[w])
            elif w in on_stack:
                lowlink[v] = min(lowlink[v], index[w])
        if lowlink[v] == index[v]:
            comp = []
            while True:
                w = stack.pop()
                on_stack.remove(w)
                comp.append(w)
                if w == v:
                    break
            sccs.append(sorted(comp))

    for u in nodes:
        if u not in index:
            strongconnect(u)
    scc_id = {u: idx for idx, comp in enumerate(sccs) for u in comp}

    oneway_loops, oneway_progression, oneway_traps = [], [], []
    ext_sources = {e.split("->")[0] for e in external_Neighbors}
    scc_has_out = {idx: False for idx in range(len(sccs))}
    for u in nodes:
        if u in ext_sources:
            scc_has_out[scc_id[u]] = True
        for v in adj[u]:
            if scc_id[u] != scc_id[v]:
                scc_has_out[scc_id[u]] = True

    for u in nodes:
        for v in adj[u]:
            if u not in adj[v]:
                if scc_id[u] == scc_id[v]:
                    oneway_loops.append(f"{u}->{v} (良性单向回环：可通过片区内其他房间绕回)")
                elif scc_has_out[scc_id[v]]:
                    oneway_progression.append(f"{u}->{v} (章节单向推进边：下游通往后续片区/外幕)")
                else:
                    oneway_traps.append(f"{u}->{v} (潜在单向死胡同：下游分量无任何返回或外幕出口！)")

    dead_ends = [u for u in nodes if len(undir[u]) <= 1]
    return {
        "room_count": len(nodes),
        "components": comp_count,
        "undir_edges": undir_edges,
        "cycle_rank": cycle_rank,
        "sccs": sccs,
        "oneway_loops": oneway_loops,
        "oneway_progression": oneway_progression,
        "oneway_traps": oneway_traps,
        "dead_ends": dead_ends,
        "broken_links": broken_links,
        "deferred_edges": sorted(deferred),
        "external_edges": sorted(external_Neighbors),
    }
