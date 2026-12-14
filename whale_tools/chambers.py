"""把幕内出口分别投影到房号和静态地形连通舱。只读，不推断玩家能力或门状态。"""
from collections import defaultdict
from pathlib import Path

from room_graph_analyzer import analyze_topology
from validate_room_design import components

from . import reach, storage
from .room import Room
from .tiles import WALL
from .world import world


def _partition(room, chambers):
    """用最靠上、同高最靠左的格子标识舱，避免集合遍历顺序影响报告。"""
    w = room.tiles.w
    free = {(i % w, i // w) for i, value in enumerate(room.tiles.grid[WALL])
            if value in (0, 2, 5, 8)}
    labels = {}
    for part in components(free):
        x, y = min(part, key=lambda p: (p[1], p[0]))
        key = f"{room.rid}@{x},{y}"
        labels.update(dict.fromkeys(part, key))
        chambers[key] = dict(room=room.rid, cells=len(part), spawns=[], rewards=[])
    return labels


def _graph(nodes, pairs):
    # 与 world graph 共用去重、连通分量和环路秩的定义。此时已解析目标出生点。
    records = {n: dict(door_structs=[], spawns=[]) for n in sorted(nodes)}
    adjacent = {n: set() for n in records}
    arcs = {(a, b) for a, b in pairs if a != b}
    for a, b in sorted(arcs):
        records[a]["door_structs"].append(dict(target_room=b, target_spawn=None))
        adjacent[a].add(b)
        adjacent[b].add(a)
    topology = analyze_topology(records)
    return dict(node_count=len(records), components=topology["components"],
                cycle_rank=topology["cycle_rank"], undir_edges=topology["undir_edges"],
                leaves=[k for k, v in adjacent.items() if len(v) == 1],
                isolated=[k for k, v in adjacent.items() if not v],
                one_way=sorted((a, b) for a, b in arcs if (b, a) not in arcs),
                adjacent={k: sorted(v) for k, v in adjacent.items()})


def _trace(directory, rooms, doors, spawns):
    """历史轨迹缺少换房信号及运行标识，只报告相邻帧可能对应的门。"""
    samples = {}
    for rid in sorted(rooms):
        path = directory / f"{rid}-trace.json"
        if not path.is_file():
            continue
        for row in storage.read(path):
            frame = row["frame"]
            if row["room"] != rid or type(frame) is not int:
                raise ValueError(f"{path.name} 房名或帧号不符")
            if frame in samples:
                raise ValueError(f"重复物理帧 {frame}，请只提供同一回放的轨迹")
            samples[frame] = row
    if not samples:
        raise ValueError(f"{directory} 没有所选幕的 *-trace.json 样本")
    index = defaultdict(list)
    for edge in doors:
        index[edge["from_chamber"], edge["target"], edge["spawn"]].append(edge)
    matches = {}
    for frame, row in sorted(samples.items()):
        prior = samples.get(frame - 1)
        if not prior or prior["room"] == row["room"]:
            continue
        source = spawns.get((prior["room"], prior["entry"]))
        candidates = index.get((source, row["room"], row["entry"]), [])
        if len(candidates) == 1:
            edge = candidates[0]
            # 观察者采样的是身体中心。排除前一帧还离门超过一格的切场。
            b = edge["body_px"]
            if all(b[k]-16 <= prior[k] <= b[k]+b[size]+16 for k,size in (("x","width"), ("y","height"))):
                matches.setdefault((edge["source"], edge["door"]), frame)
    return dict(samples=len(samples), candidate_count=len(matches),
                candidates=[dict(source=rid, door=door, first_frame=f)
                            for (rid, door), f in matches.items()],
                unmatched=[(d["source"], d["door"]) for d in doors
                           if (d["source"], d["door"]) not in matches],
                limit="相邻帧和入口仅提示可能换房，无法识别重置、混用旧轨迹或证明实走。")


def analyze(act, trace_dir=None):
    rooms, chambers, spawns = {}, {}, {}
    exits, warnings, external = [], [], []
    registered = set()
    for item in world().data["maps"]:
        path = storage.FORMAL / item["fileName"]
        rid = path.stem
        if rid in registered:
            raise ValueError(f"重复房号 {rid}")
        registered.add(rid)
        if not rid.startswith(f"A{act}_"):
            continue
        room = Room(rid)
        if room.path.resolve() != path.resolve():
            raise ValueError(f"注册路径与房间路径不符 {rid}")
        labels = _partition(room, chambers)
        rooms[rid] = sorted(set(labels.values()))
        for e in room.entities():
            kind, fields = e["kind"], e["fields"]
            if kind == "Spawn":
                sid = fields["spawn_id"]
                board = reach.Map(room, sid)
                node = labels.get(board.start)
                if board.start != board.authored:
                    warnings.append(f"{rid} 出生点 {sid} 从 {board.authored} 估算移至 {board.start}，需实机核对")
                if node:
                    spawns[rid, sid] = node
                    chambers[node]["spawns"].append(sid)
                else:
                    warnings.append(f"{rid} 出生点 {sid} 未落入空舱")
            elif kind in ("ExitDoor", "SpecialOrange", "Orange"):
                touched = {labels[p] for p in reach.cells(e["body_px"]) if p in labels}
                if len(touched) != 1:
                    warnings.append(f"{rid} {kind} #{e['id']} 接触 {len(touched)} 个舱，已跳过")
                    continue
                node = touched.pop()
                if kind == "ExitDoor":
                    exits.append(dict(source=rid, door=e["id"], from_chamber=node, body_px=e["body_px"],
                                      target=fields["target_room"], spawn=fields["target_spawn"]))
                else:
                    chambers[node]["rewards"].append(dict(kind=kind, id=e["id"],
                                                          variant=fields.get("variant")))
    if not rooms:
        raise ValueError(f"第 {act} 幕没有已注册房间")
    doors = []
    for edge in exits:
        key = edge["target"], edge["spawn"]
        if edge["target"] not in registered:
            warnings.append(f"{edge['source']} #{edge['door']} 目标未注册 {edge['target']}")
        elif edge["target"] not in rooms:
            external.append(edge)
        elif key not in spawns:
            warnings.append(f"{edge['source']} #{edge['door']} 无法定位目标出生点 {key}")
        else:
            doors.append(edge | {"to_chamber": spawns[key]})
    result = dict(act=act, rooms=rooms, chambers=dict(sorted(chambers.items())), doors=doors,
                  room_graph=_graph(rooms, ((d["source"], d["target"]) for d in doors)),
                  chamber_graph=_graph(chambers, ((d["from_chamber"], d["to_chamber"]) for d in doors)),
                  external=external, warnings=warnings,
                  limit="仅统计幕内静态连接。脆岩和平台视为可穿，未模拟能力、机关和实际接缝落点。")
    if trace_dir is not None:
        result["trace"] = _trace(Path(trace_dir), rooms, doors, spawns)
    return result


def brief(result):
    lines = [f"第 {result['act']} 幕 · {result.get('sandbox', '正式区')} · 幕内有向门 {len(result['doors'])}"]
    for key, label in (("room_graph", "房间图"), ("chamber_graph", "分舱图")):
        g = result[key]
        lines.append(f"{label}  节点 {g['node_count']}，无向边 {g['undir_edges']}，连通块 {g['components']}，"
                     f"环路秩 {g['cycle_rank']}，叶节点 {len(g['leaves'])}")
    g = result["chamber_graph"]
    lines.append("单向连接  " + ("、".join(f"{a} → {b}" for a,b in g["one_way"]) or "无"))
    for key in g["leaves"]:
        rewards = result["chambers"][key]["rewards"]
        names = [f"奇异橘子 #{e['variant']}" if e["kind"] == "SpecialOrange" else "普通橘子" for e in rewards]
        lines.append(f"叶舱 {key}  唯一邻舱 {g['adjacent'][key][0]}  {'、'.join(names)}")
    if g["isolated"]:
        lines.append("孤舱  " + "、".join(g["isolated"]))
    lines.extend("待核对  " + line for line in result["warnings"])
    if "trace" in result:
        t = result["trace"]
        lines.append(f"轨迹候选 {t['candidate_count']}/{len(result['doors'])} 门。{t['limit']}")
    return "\n".join(lines + [result["limit"]])
