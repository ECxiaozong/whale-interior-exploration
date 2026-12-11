#!/usr/bin/env python3
"""类银河恶魔城 Tiled (.tmj/.world) 拓扑图、洪泛可达空间、房间原型与 ASCII 剖面分析器。
用法: python3 inspect_rooms.py A2_09 A2_10 --graph [--archetype Lab] [--summary-only]
"""
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from room_graph_analyzer import analyze_platform_jumps, analyze_space, analyze_topology, infer_archetype

TERRAIN_CHAR = {1: "#", 2: "B", 3: "F", 4: "M", 5: "=", 6: "T", 7: "S"}
FLUID_CHAR = {1: "~", 2: "a", 3: "^", 4: "<", 5: ">", 6: "m"}
ENTITY_MARK = {
    "Spawn": "@", "出生点": "@", "ExitDoor": "D", "出口": "D", "Altar": "A", "祭坛": "A",
    "Gate": "G", "闸门": "G", "Plate": "P", "压力板": "P", "Act2Control": "P", "Act2PhaseLever": "P",
    "ToggleSwitch": "P", "Crate": "C", "推箱": "C", "Salt": "s", "盐块": "s",
    "AcidRaft": "R", "酸筏": "R", "Act2Platform": "R", "SpecialOrange": "*", "奇异橘子": "*",
    "Orange": "o", "橘子": "o", "DarkPocket": "?", "暗道区域": "?",
    "Spike": "!", "鱼骨刺": "!", "ElectricJelly": "!", "发光水母": "!", "RollingUrchin": "!", "Act2AcidDrop": "!",
}
PUZZLE_KINDS = {"Gate", "闸门", "Plate", "压力板", "Crate", "推箱", "Salt", "盐块", "ToggleSwitch", "Act2Control", "Act2PhaseLever", "PurpleCandle"}
TSJ_CACHE = {}


def props_dict(raw):
    return {p["name"]: p.get("value") for p in raw.get("properties", [])}


def find_repo_root() -> Path:
    for start in (Path.cwd().resolve(), Path(__file__).resolve()):
        for candidate in (start, *start.parents):
            if (candidate / "01_正式开发/Tiled_鲸魂曲大世界关卡工程").is_dir():
                return candidate
    return Path.cwd().resolve()


def load_tsj_kinds(tsj_path: Path):
    if tsj_path not in TSJ_CACHE:
        doc = json.loads(tsj_path.read_text(encoding="utf-8")) if tsj_path.is_file() else {}
        mapping = {}
        for t in doc.get("tiles", []):
            pr = props_dict(t)
            if "terrain_kind" in pr:
                mapping[t["id"]] = ("terrain", pr["terrain_kind"])
            elif "fluid_kind" in pr:
                mapping[t["id"]] = ("fluid", pr["fluid_kind"])
        TSJ_CACHE[tsj_path] = mapping
    return TSJ_CACHE[tsj_path]


def resolve_targets(args, repo_root: Path):
    tiled_root = repo_root / "01_正式开发/Tiled_鲸魂曲大世界关卡工程"
    found = []
    for item in args:
        p = Path(item)
        if p.is_file() and p.suffix == ".world":
            wdoc = json.loads(p.read_text(encoding="utf-8"))
            found.extend((p.parent / m["fileName"]).resolve() for m in wdoc.get("maps", []))
        elif p.is_file():
            found.append(p.resolve())
        elif p.is_dir():
            found.extend(sorted(p.rglob("*.tmj")))
        else:
            stem = item[:-4] if item.endswith(".tmj") else item
            hits = (sorted((tiled_root / "正式关卡").rglob(f"{stem}.tmj"))
                    or sorted((tiled_root / "正式关卡").rglob(f"{stem}_*.tmj"))
                    or sorted(tiled_root.rglob(f"{stem}.tmj"))
                    or sorted(tiled_root.rglob(f"{stem}_*.tmj")))
            if not hits:
                sys.exit(f"未找到房间: {item}")
            found.append(hits[0])
    return list(dict.fromkeys(found))


def parse_room(path: Path, forced_arch: str = "auto") -> dict:
    tiled_dir = find_repo_root() / "01_正式开发/Tiled_鲸魂曲大世界关卡工程"
    if str(tiled_dir) not in sys.path:
        sys.path.insert(0, str(tiled_dir))
    from tiled_object_geometry import resolve_object, body_geometry
    doc = json.loads(path.read_text(encoding="utf-8"))
    w, h = doc["width"], doc["height"]
    mprops = props_dict(doc)
    rid = mprops.get("id", path.stem)
    bindings = sorted([(ts.get("firstgid", 1), (path.parent / ts["source"]).resolve())
                       for ts in doc.get("tilesets", []) if "source" in ts], reverse=True)
    grid = [["." for _ in range(w)] for _ in range(h)]
    solid, brittle, oneway, fluids = set(), set(), set(), {}
    for layer in doc.get("layers", []):
        if layer.get("type") == "tilelayer":
            for idx, raw_gid in enumerate(layer.get("data", [])):
                gid = raw_gid & 0x0FFFFFFF
                info = next((load_tsj_kinds(tsj).get(gid - first) for first, tsj in bindings if gid and gid >= first), None)
                if not info:
                    continue
                x, y = idx % w, idx // w
                if info[0] == "terrain":
                    grid[y][x] = TERRAIN_CHAR.get(info[1], "#")
                    if info[1] == 5:
                        oneway.add((x, y))
                    elif info[1] == 2:
                        brittle.add((x, y))
                    else:
                        solid.add((x, y))
                elif info[0] == "fluid" and grid[y][x] == ".":
                    grid[y][x] = FLUID_CHAR.get(info[1], "~")
                    fluids[(x, y)] = info[1]

    overlay = [r[:] for r in grid]
    doors, door_structs, spawns, notes, spawn_seeds, door_seeds = [], [], set(), [], [], []
    flags = {"has_altar": False, "has_puzzle": False, "has_collectible": False, "has_brittle": bool(brittle)}
    for layer in doc.get("layers", []):
        if layer.get("type") != "objectgroup":
            continue
        for obj in layer.get("objects", []):
            merged, pr, tile = resolve_object(path, obj, bindings)
            kind = merged.get("type") or merged.get("class") or ""
            body = body_geometry(merged, tile)
            gx = max(0, min(w - 1, int((body["x"] + layer.get("offsetx", 0) + body["width"] * 0.5) // 16)))
            gy = max(0, min(h - 1, int((body["y"] + layer.get("offsety", 0) + body["height"] * 0.5) // 16)))
            if ENTITY_MARK.get(kind) and overlay[gy][gx] in (".", "~", "a", "^", "<", ">"):
                overlay[gy][gx] = ENTITY_MARK[kind]
            if kind in ("Spawn", "出生点"):
                spawns.add(str(pr.get("spawn_id", "")))
                spawn_seeds.append((gx, gy))
            elif kind in ("ExitDoor", "出口"):
                t_room, t_spawn = str(pr.get("target_room", "?")), str(pr.get("target_spawn", ""))
                doors.append(f"{pr.get('direction', '?')}->{t_room}({gx},{gy})")
                door_structs.append({"target_room": t_room, "target_spawn": t_spawn, "x": gx, "y": gy})
                door_seeds.append((gx, gy))
            else:
                flags["has_altar"] |= kind in ("Altar", "祭坛")
                flags["has_puzzle"] |= kind in PUZZLE_KINDS
                ch = str(pr.get("channel", ""))
                if kind in ("Gate", "闸门") and ch:
                    flags.setdefault("gates", []).append((ch, gx, gy))
                elif kind in ("PurpleCandle", "紫烛") and not pr.get("indicator_only") and not pr.get("sync_key"):
                    flags.setdefault("candles", []).append((ch, gx, gy))
                if kind in ("SpecialOrange", "奇异橘子"):
                    flags["has_collectible"] = True
                    flags.setdefault("oranges", []).append(str(pr.get("variant", "?")))
                if kind and kind not in ("DecorProp", "装饰与补充物", "Sunbeam", "AnglerLure", "垂吊鮟鱇灯"):
                    tag = pr.get("ability") or pr.get("channel") or pr.get("variant") or ""
                    notes.append(f"{kind}{f'[{tag}]' if tag != '' else ''}@({gx},{gy})")

    seeds = spawn_seeds if spawn_seeds else door_seeds
    space = analyze_space(w, h, solid, fluids, seeds)
    pj = analyze_platform_jumps(w, h, solid, oneway, fluids, seeds)
    neighbors = {d["target_room"] for d in door_structs if d["target_room"] and d["target_room"] != rid}
    map_arch = mprops.get("room_archetype", "")
    arch = (forced_arch if forced_arch != "auto" else (map_arch if map_arch else infer_archetype(rid, w, h, neighbors, space, flags)))
    hints = []
    if space["sealed_void_pct"] >= 18.0:
        hints.append(f"[结构提示] 墙内封死空腔占 {space['sealed_void_pct']}%(检查是否1格薄皮空心墙)")
    if arch == "Lab" and space["free_conn_pct"] > 50.0:
        hints.append(f"[基准参考 S03] Lab谜题房空白连通率 {space['free_conn_pct']}%>50%(偏空旷，确认是否实心雕洞)")
    if pj["high_ledges"]:
        hints.append(f"[跳跃可达预检] 高悬平台({', '.join(pj['high_ledges'])})超出L2虾炮高度(确认需河豚/章鱼或由上方落入，否则调低)")
    if arch in ("Hub", "Lab") and space["chambers"] == 1 and space["row_rhythm"] < 2.3:
        hints.append(f"[空间造型 S11] 单腔空心洞(腔室=1, 分栏节律={space['row_rhythm']}<2.3)：可参考06分册加中庭骨柱分栏或上层借道分舱")
    for cch, cx, cy in flags.get("candles", []):
        for gch, gx, gy in flags.get("gates", []):
            if cch and cch == gch and abs(cx - gx) + abs(cy - gy) <= 5 and not mprops.get("dark_room", False):
                hints.append(f"[伪谜题预警 S12] 亮室紫烛({cx},{cy})距同频道门({gx},{gy})仅{abs(cx-gx)+abs(cy-gy)}格，沦为按门铃")
    for y in range(2, h - 1):
        for x in range(1, w - 3):
            if (x - 1, y) in solid and all((x + k, y) in oneway for k in range(3)) and (x + 3, y) in solid:
                hints.append(f"[核查 S08] ({x}..{x+2},{y})整口满铺===(确认系刻意单向阀而非双向井死锁)")
    try:
        from hard_room_metrics import evaluate_hard_metrics
        hard = evaluate_hard_metrics(path, doc, force_hard=True)
        for tag, reason in hard.get("exemptions", {}).items():
            hints.append(f"[已登记意图豁免 {tag}] {reason}")
        for err in hard["errors"]:
            hints.append(f"[硬错误] {err}")
        for wrn in hard["warnings"]:
            hints.append(wrn)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        hints.append(f"[硬指标未完成] {exc}")
    else:
        if hard["axis"] is not None:
            hints = [msg for msg in hints if not msg.startswith(("[结构提示] 墙内封死", "[跳跃可达预检]"))]
            hints.append("[镜像房] 空白连通率与跳跃比例只统计普通重力。翻面、移动平台与机关时序须实走验证。")
    design = {k: mprops[k] for k in ("showcase_title", "design_note", "showcase_goal", "design_anti_cheese") if mprops.get(k)}
    return {"rid": rid, "design": design, "act": mprops.get("act"), "defer_cross_act": bool(mprops.get("defer_cross_act")),
            "path": path, "w": w, "h": h, "cam": mprops.get("camera_mode", "auto"), "arch": arch,
            "space": space, "pj": pj, "doors": doors, "door_structs": door_structs, "spawns": spawns, "notes": notes,
            "has_candle": bool(flags.get("candles")), "dark": bool(mprops.get("dark_room", False)),
            "oranges": flags.get("oranges", []), "hints": list(dict.fromkeys(hints)), "overlay": overlay}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("targets", nargs="+", help="房号、.tmj 文件、幕目录或 .world 文件")
    ap.add_argument("--graph", action="store_true", help="输出跨房间有向图拓扑、强连通环路与断链报告")
    ap.add_argument("--archetype", default="auto", choices=["auto", "Hub", "Lab", "Corridor", "Sanctuary", "Secret"])
    ap.add_argument("--summary-only", action="store_true", help="仅打印拓扑与房间指标摘要，省略 ASCII 网格")
    ns = ap.parse_args()
    paths = resolve_targets(ns.targets, find_repo_root())
    records = {r["rid"]: r for r in (parse_room(p, ns.archetype) for p in paths)}
    if ns.graph or len(records) >= 2:
        topo = analyze_topology(records)
        print(f"=== 区域拓扑分析 (房间={topo['room_count']}, 连通块={topo['components']}, 简单图环路秩 β1={topo['cycle_rank']}) ===")
        if topo["broken_links"]:
            print(f"  [硬约束错误·断链错门]: {' | '.join(topo['broken_links'])}")
        if topo["deferred_edges"]:
            print(f"  [运行时暂封跨幕口] {', '.join(topo['deferred_edges'])}")
        if topo["oneway_loops"]:
            print(f"  [良性单向回环边]: {', '.join(topo['oneway_loops'])}")
        if topo["oneway_progression"]:
            print(f"  [章节单向推进边]: {', '.join(topo['oneway_progression'])}")
        if topo["oneway_traps"]:
            print(f"  [警告·潜在单向死胡同]: {', '.join(topo['oneway_traps'])}")
        if topo["dead_ends"]:
            print(f"  [单入口叶节点(通常为 Secret/起点/终点)]: {', '.join(topo['dead_ends'])}")
        orange_locs = [(r["rid"], r["arch"], v) for r in records.values() for v in r["oranges"]]
        if orange_locs:
            sec_cnt = sum(1 for _, arch, _ in orange_locs if arch == "Secret")
            items_str = ", ".join(f"#{v}@{rid}({arch})" for rid, arch, v in orange_locs)
            warn = " [提示 S09: 过多藏于Secret暗房，建议60%放必经房做明牌回溯鱼饵]" if sec_cnt > len(orange_locs) * 0.45 else ""
            print(f"  [奇异橘子分布({len(orange_locs)}枚, 暗房占{sec_cnt}枚)]: {items_str}{warn}")
        candle_rooms = [r["rid"] + ("(暗)" if r["dark"] else "(亮)") for r in records.values() if r["has_candle"]]
        if len(candle_rooms) >= 3:
            print(f"  [伪谜题复读预警 S12]: 本片区高达 {len(candle_rooms)} 间房复读点紫烛({', '.join(candle_rooms)})！建议全幕只留 1 间真暗室点烛")
        print()
    if not ns.summary_only:
        print("图例: #硬骨 B脆岩 F柔肉 M黏液 =单向台 S光滑壁 | ~水 a酸 ^<>风 | @出生 D出口 A祭坛 G门 P板/杆 C箱 s盐 R筏 *奇橘 !危险 ?暗道\n")
    for r in records.values():
        sp, pj = r["space"], r["pj"]
        print(f"=== {r['rid']} [原型:{r['arch']}] ({r['w']}x{r['h']}, cam={r['cam']}) | 腔室={sp['chambers']} 分栏节律={sp['row_rhythm']} | 空白连通={sp['free_conn_pct']}% 台面跳跃(L0={pj['l0_pct']:.0f}%/L2={pj['l2_pct']:.0f}%) 水={sp['water_pct']}% 酸={sp['acid_pct']}% ===")
        print(f"  出口({len(r['doors'])}): {', '.join(r['doors']) or '无'} | 实体: {', '.join(r['notes'][:10]) or '无'}")
        if r["hints"]:
            print(f"  提示: {' ; '.join(r['hints'])}")
        if not ns.summary_only:
            print("    " + "".join(str((x // 10) % 10) if x % 5 == 0 else " " for x in range(r["w"])))
            print("    " + "".join(str(x % 10) for x in range(r["w"])))
            for y, row in enumerate(r["overlay"]):
                print(f"{y:02d}  " + "".join(row))
        print()


if __name__ == "__main__":
    main()
