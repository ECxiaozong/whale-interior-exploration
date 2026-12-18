#!/usr/bin/env python3
"""把一人一场的本地 JSONL 日志汇总为中文 Markdown，写到标准输出。"""
import argparse
import json
import math
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from pathlib import Path

MILESTONES = {
    "campaign_complete": "第五幕通关（三烛门）",
    "puffer": "河豚", "shrimp": "手枪虾", "octopus": "章鱼",
    "K3": "K3 二段虾", "K14": "K14 假墙淡出", "K17": "K17 重锚", "K12": "K12 全烛点亮",
}
CAUSES = {"acid": "胃酸", "spike": "尖刺", "ghost": "鲸魂", "crush": "挤压"}
CATALOGS = ("oranges", "fake_walls")


@dataclass
class Session:
    name: str
    visits: Counter = field(default_factory=Counter)
    dwell: Counter = field(default_factory=Counter)
    deaths: dict = field(default_factory=lambda: defaultdict(Counter))
    sites: dict = field(default_factory=lambda: defaultdict(Counter))
    first: dict = field(default_factory=dict)
    # 每个 (房号, 类别) 对应本场实际提供的 ID，空集合表示进了房但没有该类物件。
    offered: dict = field(default_factory=dict)
    found: dict = field(default_factory=lambda: defaultdict(set))
    ended: bool = False
    truncated: bool = False


def nonempty(row, key):
    value = row.get(key)
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"{key} 应为非空字符串")
    return value


def read_session(path):
    session = Session(path.name)
    room = None
    last = 0
    # 二进制逐行读取也能容忍强退留下的半个 UTF-8 字符。完整的损坏行须明确报错。
    with path.open("rb") as stream:
        for number, raw in enumerate(stream, 1):
            if not raw.strip():
                continue
            try:
                try:
                    row = json.loads(raw)
                except (ValueError, UnicodeDecodeError):
                    if not raw.endswith(b"\n"):
                        session.truncated = True
                        break
                    raise
                if not isinstance(row, dict):
                    raise ValueError("事件应为 JSON 对象")
                ts = row.get("ts_ms")
                if type(ts) is not int or ts < last:
                    raise ValueError("ts_ms 应为单调非负的整数毫秒")
                event = nonempty(row, "event")
                if session.ended:
                    raise ValueError("session_end 后仍有事件，请每场使用独立日志")
                if room is not None:
                    session.dwell[room] += ts - last
                last = ts
                if event == "room_enter":
                    room = nonempty(row, "room_id")
                    session.visits[room] += 1
                    for kind in CATALOGS:
                        if kind in row:
                            ids = row[kind]
                            if not isinstance(ids, list) or not all(isinstance(i, str) and i for i in ids):
                                raise ValueError(f"{kind} 应为 ID 列表")
                            session.offered.setdefault((room, kind), set()).update(ids)
                elif event == "session_end":
                    session.ended = True
                elif room is None or room != nonempty(row, "room_id"):
                    raise ValueError("事件房号与最近的 room_enter 不符")
                elif event == "campaign_complete":
                    session.first.setdefault(event, (ts, room))
                elif event == "death":
                    cause = nonempty(row, "cause")
                    coords = [row.get(k) for k in ("x", "y")]
                    if not all(type(n) in (int, float) and math.isfinite(n) for n in coords):
                        raise ValueError("死亡坐标 x/y 应为有限像素数")
                    cell = tuple(math.floor(n / 16) for n in coords)
                    session.deaths[room][cause] += 1
                    session.sites[room][(cell, cause)] += 1
                elif event == "orange_collect":
                    session.found[room, "oranges"].add(nonempty(row, "orange_id"))
                elif event == "ability_unlock":
                    ability = nonempty(row, "ability")
                    if ability in MILESTONES:
                        session.first.setdefault(ability, (ts, room))
                elif event in ("knowledge_unlock", "channel_unlock"):
                    key = row.get("knowledge")
                    if key in MILESTONES:
                        session.first.setdefault(key, (ts, room))
                    if event == "channel_unlock":
                        channel = nonempty(row, "channel")
                        if key == "K14":
                            session.found[room, "fake_walls"].add(channel)
            except (ValueError, TypeError, OverflowError) as exc:
                raise ValueError(f"{path}:{number} {exc}") from exc
    if not session.visits:
        raise ValueError(f"{path} 没有有效的进房记录")
    return session


def clock(ms):
    seconds, milliseconds = divmod(ms, 1000)
    minutes, seconds = divmod(seconds, 60)
    return f"{minutes:02}:{seconds:02}.{milliseconds:03}"


def md(text):
    return str(text).replace("\\", "\\\\").replace("|", "\\|").replace("\n", " ").replace("\r", " ")


def table(header, rows):
    return ["| " + " | ".join(header) + " |", "|" + "---|" * len(header),
            *("| " + " | ".join(map(md, row)) + " |" for row in rows)]


def discovery(sessions, rooms, kind):
    found = offered = missing = 0
    for session in sessions:
        for room in rooms:
            if room not in session.visits:
                continue
            key = room, kind
            if key not in session.offered:
                missing += 1
                continue
            ids = session.offered[key]
            offered += len(ids)
            found += len(ids & session.found.get(key, set()))
    if offered:
        rate = f"{found}/{offered}（{100 * found / offered:.0f}%）"
    else:
        rate = "—（分母未知）" if missing else "—（无机会）"
    return rate if not missing else f"{rate}，缺 {missing} 场房间清单"


def summarize(paths):
    paths = [Path(p) for p in paths]
    if not paths or len(set(p.resolve() for p in paths)) != len(paths):
        raise ValueError("请至少提供一份日志，每场只传一次")
    sessions = [read_session(p) for p in paths]
    visits, dwell = Counter(), Counter()
    deaths, sites = defaultdict(Counter), defaultdict(Counter)
    for session in sessions:
        visits.update(session.visits)
        dwell.update(session.dwell)
        for room, counts in session.deaths.items():
            deaths[room].update(counts)
            sites[room].update(session.sites[room])
    rooms = sorted(visits)
    lines = ["# 《鲸魂曲》盲测试玩复盘", "", f"共 {len(sessions)} 场，进入 {len(rooms)} 间房。"]
    for index, session in enumerate(sessions, 1):
        if not session.ended or session.truncated:
            note = "，末行残缺" if session.truncated else ""
            lines.append(f"\n场 {index}（{md(session.name)}）日志不完整{note}。仅计至最后一个有效事件，停留时长为下限。")

    lines += ["", "## 房间停留排行", "", "按累计停留降序，含回访和暂停。结合场数与次均时长判断卡点。", ""]
    rows = []
    for room in sorted(rooms, key=lambda r: (-dwell[r], r)):
        count = visits[room]
        rows.append([room, sum(room in s.visits for s in sessions), count, clock(dwell[room]),
                     clock(round(dwell[room] / count))])
    lines += table(["房号", "到访场数", "进房次数", "累计 分:秒.毫秒", "次均 分:秒.毫秒"], rows)

    lines += ["", "## 死亡与危险位置", ""]
    rows = []
    for room in sorted(rooms, key=lambda r: (-sum(deaths[r].values()), r)):
        breakdown = "、".join(f"{CAUSES.get(c, c)} {n}" for c, n in deaths[room].most_common())
        hotspots = "、".join(f"({x}, {y}) {CAUSES.get(c, c)} ×{n}"
                            for ((x, y), c), n in sites[room].most_common(3))
        rows.append([room, sum(deaths[room].values()), breakdown or "—", hotspots or "—"])
    lines += table(["房号", "死亡次数", "死因分布", "前三个致死格（房内 16 px/格）"], rows)

    lines += ["", "## 三灵与知识锁首次达成", "", "每场从日志开启起独立计时。", ""]
    rows = []
    for index, session in enumerate(sessions, 1):
        label = f"{index} · {session.name}"
        for key, (ts, room) in sorted(session.first.items(), key=lambda pair: pair[1][0]):
            rows.append([label, clock(ts), room, MILESTONES[key]])
        absent = [name for key, name in MILESTONES.items() if key not in session.first]
        if absent:
            rows.append([label, "未观测到", "—", "、".join(absent)])
    lines += table(["场次 · 日志", "首次时间", "房号", "达成项"], rows)

    lines += ["", "## 橘子与隐藏假墙发现率", "",
              "分子为实际拾取的橘子或触发淡出的独立墙片。分母为每场已到访房间提供的对应物件数。同场重访、重拾均去重。", ""]
    rows = [[room, *(discovery(sessions, [room], k) for k in CATALOGS)] for room in rooms]
    rows.append(["全场合计", *(discovery(sessions, rooms, k) for k in CATALOGS)])
    lines += table(["范围", "橘子 已发现/可发现", "假墙 已触发/可发现"], rows)
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path, metavar="试玩日志")
    args = parser.parse_args()
    try:
        print(summarize(args.logs), end="")
    except (OSError, ValueError) as exc:
        parser.exit(2, f"无法生成试玩复盘：{exc}\n")


if __name__ == "__main__":
    main()
