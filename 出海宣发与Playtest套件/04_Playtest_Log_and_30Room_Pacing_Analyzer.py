#!/usr/bin/env python3
"""Audit the design blueprint or diagnose a versioned playtest JSONL."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import mean, median
import sys

sys.dont_write_bytecode = True
from telemetry_io import KIT, ROOT, read_log

BLUEPRINT = ROOT / "完整关卡策划蓝图/rooms_blueprint.json"
SURFACES = ("hard_rough", "hard_smooth", "soft_rough", "soft_smooth")


def table(headers, rows):
    return ["| " + " | ".join(map(str, row)) + " |"
            for row in (headers, ["---"] * len(headers), *rows)] + [""]


def fraction(n, d):
    return f"{n}/{d} ({n/d:.0%})" if d else "— (0 exposed)"


def midpoint(values):
    return f"{median(values):.1f}" if values else "—"


def pressure(curve, i, count):
    points = [int(x) for x in curve.split("→")]
    t = i * (len(points) - 1) / max(1, count - 1)
    left = int(t)
    return points[left] + (points[min(left + 1, len(points) - 1)] - points[left]) * (t - left)


def dry_runs(rooms, predicate):
    runs, current = [], []
    for room in rooms:
        if predicate(room["economy"]):
            if current:
                runs.append(current)
            current = []
        else:
            current.append(room["id"])
    return runs + ([current] if current else [])


def pacing(d):
    rooms = sorted(d["rooms"], key=lambda r: r["id"])
    if [r["id"] for r in rooms] != [f"R{i:02}" for i in range(1, 31)]:
        raise ValueError("expected 30 unique blueprint rooms R01–R30")
    lines = ["# Whale Requiem · 30 房节奏审计", "",
             f"设计基线 **{d['version']}** · 按 R01 → R30 首访顺序。数值是设计压力代理量，尚待真人复核。", "",
             "## 六幕曲线", "",
             "情绪压迫度取蓝图每幕的锚点，按房间序号等距线性插值（1–5）。柱形每房一格；幕均负荷与知识密度可和情绪转折对照。", ""]
    acts, details, flags = [], [], []
    dry = orange_total = altar_visits = 0
    previous = None
    for act, (name, curve, motif, _) in enumerate(d["acts"], 1):
        group = [r for r in rooms if r["act"] == act]
        scores, densities, emotion = [], [], []
        for i, r in enumerate(group):
            k, e = r["knowledge"], r["economy"]
            n = len(set(k["teach"] + k["combine"] + k["exam"]))
            kinds = len({s["kind"] for s in r["segments"]})
            score = kinds + 2*len(k["teach"]) + 2*len(k["combine"]) + 3*len(k["exam"])
            spike = score >= 10 or (previous is not None and score - previous >= 5)
            delta = "—" if previous is None else f"{score-previous:+d}"
            previous = score
            dry = 0 if e["oranges"] or e["altar_id"] else dry + 1
            orange_total += e["oranges"]
            altar_visits += bool(e["altar_id"])
            p = pressure(curve, i, len(group))
            scores.append(score)
            densities.append(n)
            emotion.append(p)
            details.append([r["id"]+" "+r["name"], act, "/".join(str(len(k[x])) for x in ("teach","combine","exam")),
                            n, kinds, f"**{score}**" if spike else score, delta, f"{p:.1f}",
                            e["oranges"], e["altar"] or "—", dry])
            if spike:
                tasks = ", ".join(k["exam"] or k["combine"] or k["teach"]) or "连续动作"
                if any(s["route"]=="高路" for s in r["segments"]):
                    action = "分开计时高路和低路；若低路玩家也反复折返，提前露出低路入口，保留高路的可选考察。"
                elif any("可选" in s["route"] for s in r["segments"]):
                    action = "分开统计主门与可选上龛；若主线受阻，先让主门出口保持可见，再测绕路比例。"
                elif "K13" in k["combine"]+k["exam"]:
                    action = "保留镜面和空中落脚位的同屏对照，再测第一枪是否瞄向镜中硬骨。"
                else:
                    action = "把一次组合的失败落点移近起跳侧，复测首次成功用时与重置数。"
                flags.append(f"- **{r['id']} {r['name']}**（负荷 {score}，相邻变化 {delta}）。"
                             f"回看 {tasks}。{action}")
        bars = "".join("▁▃▅▆█"[round(p)-1] for p in emotion)
        acts.append([name, curve, bars, f"{mean(scores):.1f}", f"{mean(densities):.1f}", motif])
    lines += table(["幕","设计锚点","逐房压迫","平均负荷","K/房","视觉转折"], acts)
    lines += ["## 补给与挫败峰值", "",
              f"共 {orange_total} 颗可选橘子，经过 {altar_visits} 个祭坛房次，涉及 "
              f"{len({r['economy']['altar_id'] for r in rooms if r['economy']['altar_id']})} 座祭坛。"
              "去返按不同房次计；下表间隔是连续没有对应机会的房数，含起终点边界。", ""]
    supplies = [("橘子", lambda e: e["oranges"]), ("祭坛", lambda e: e["altar_id"]),
                ("橘子或祭坛", lambda e: e["oranges"] or e["altar_id"])]
    for label, pred in supplies:
        runs = dry_runs(rooms, pred)
        spans = "、".join(f"{x[0]}–{x[-1]} ({len(x)})" for x in runs)
        lines.append(f"- **{label}**　{spans or '全程覆盖'}。")
    lines += ["", "按任一补给连续缺席 ≥4 房标记长段；假设经过果房即有拾取机会。漏果、回访已空果枝与返程捷径会改变实玩间隔。", ""]
    for run in dry_runs(rooms, supplies[-1][1]):
        if len(run) >= 4:
            lines.append(f"- **{run[0]}–{run[-1]} · 连续 {len(run)} 房无补给机会**。记录入段半心数及死亡回跑时长；"
                         "优先在中段给可见的安全试错台，若低血回跑仍集中，再 A/B 测试一枚偏离主路的橘子。")
    lines += ["", *flags, "", "## 逐房读数", "",
              "密度 K/房 = 首教、组合、考察三类不同知识点的并集大小。动作种类按段的 kind 去重。"
              "负荷 = 动作种类 + 2×首教 + 2×组合 + 3×考察；伏笔不计入。负荷 ≥10 或比前房升 ≥5 加粗。"
              "这是包含可选上龛与高低路的房间内容总量，走低路的玩家可能绕过高分组合。", ""]
    lines += table(["房间","幕","教/组/考","K/房","动作种类","负荷","Δ","压迫","果","坛","连续空房"],details)
    return "\n".join(lines)


def observations(session):
    first, opened, walls, boss = {}, {}, {}, {}
    health = Counter()
    low_rooms = set()
    health_rooms = Counter()
    for r in session.rows:
        event, data, ms = r["event"], r["data"], r["ms"]
        key = data.get("rule")
        if event == "rule_seen" and key not in first:
            probe = {"start":ms, "hint":False, "solved":False, "ms":0}
            first[key] = opened[key] = probe
        elif event in ("hint", "rule_solved") and key in opened:
            probe = opened[key]
            if event == "hint":
                probe["hint"] = True
            else:
                probe.update(solved=True, ms=ms-probe["start"])
                del opened[key]
        elif event == "room_leave":
            for probe in opened.values():
                probe["ms"] = ms-probe["start"]
            opened.clear()
        elif event == "material":
            walls.setdefault(data["surface"], (data["shot"], data["hold"]))
        elif event == "boss":
            boss.setdefault(data["part"], data["prediction"])
        elif event == "health":
            health[data["cause"]] += 1
            if data["after"] < data["before"]:
                health["lost"] += data["before"]-data["after"]
                health_rooms[r["room"]] += 1
                if data["after"] <= 2:
                    low_rooms.add(r["room"])
    return first, walls, boss, health, low_rooms, health_rooms


def diagnosis(sessions):
    lines = ["# Whale Requiem · Blind playtest diagnosis", "",
             "时钟为前台有效游玩时间。分母只含实际暴露者，每人每项取首次。— 表示没有有效样本。"
             "成功时长只含独立完成者；中断与受提示者单列。比例用于回看录像与选择下一轮题目。", ""]
    cohorts = defaultdict(list)
    for sid, s in sessions.items():
        m = s.meta
        cohort = tuple(m[k] for k in ("source","variant","build","platform","language","route"))
        cohorts[cohort].append((sid, s))
    for cohort, group in sorted(cohorts.items()):
        lines += ["## " + " · ".join(cohort), "",
                  ("**仿真样本 / SYNTHETIC** · 以下仅演示分析口径。" if cohort[0]=="synthetic"
                   else "**实测记录** · 仅代表本组暴露者。"), ""]
        obs = [observations(s) for _,s in group]
        summary = []
        for (sid, s), (_, _, _, h, low, _) in zip(group, obs):
            last = s.rows[-1]
            entries = [r for r in s.rows if r["event"]=="room_enter"]
            first15 = [r["room"] for r in entries if r["ms"]<=900000]
            summary.append([sid,s.meta["experience"],last["data"]["result"],f"{last['ms']/60000:.1f}",
                            len(entries),first15[-1] if first15 else "—",h["lost"],h["orange"],
                            h["altar"],h["respawn"],len(low),sum(r["event"]=="reset" for r in s.rows)])
        lines += table(["Session","经验","结束","分钟","进房次","前15分钟最后进入","损失半心","吃果","触坛","复活","曾≤1心房数","R"],summary)
        lines += ["### 材质首判 · 预测发生在首次反馈前", ""]
        wall_rows = []
        for surface in SURFACES:
            replies = [o[1][surface] for o in obs if surface in o[1]]
            shot = "strong" if surface.startswith("hard") else "muted"
            hold = "grip" if surface.endswith("rough") else "slip"
            wall_rows.append([surface, fraction(sum(a==shot for a,b in replies),len(replies)),
                              fraction(sum(b==hold for a,b in replies),len(replies)),
                              fraction(replies.count((shot,hold)),len(replies))])
        lines += table(["表面","反冲预测正确","吸附预测正确","两轴均正确"],wall_rows)
        lines += ["### 无字教学 · 从可操作机会到有意复现", ""]
        rules = []
        for i in range(1,18):
            k = f"K{i}"
            probes = [o[0][k] for o in obs if k in o[0]]
            clean = [p["ms"]/1000 for p in probes if p["solved"] and not p["hint"]]
            censored = [p["ms"]/1000 for p in probes if not p["solved"]]
            rules.append([k + {13:" 镜桥理解",17:" 巨锚发现"}.get(i,""),len(probes),fraction(len(clean),len(probes)),
                          midpoint(clean),sum(p["hint"] for p in probes),len(censored),midpoint(censored),
                          sum(p["ms"]>=60000 for p in probes)])
        lines += table(["规则","暴露","独立发现","独立中位秒","曾提示","未解","未解已观察中位秒","耗时≥60s"],rules)
        lines += ["### 鲸魂与生命预算", ""]
        for part, truth in [("body","safe"),("head","damage")]:
            replies = [o[2][part] for o in obs if part in o[2]]
            wrong = sum(x not in (truth, "unknown") for x in replies)
            lines.append(f"- **{part}** · 预判错误 {fraction(wrong,len(replies))}，"
                         f"不确定 {replies.count('unknown')}，预判正确 {replies.count(truth)}。")
        total = sum((o[3] for o in obs),Counter())
        hotspots = sum((o[5] for o in obs),Counter())
        lines += [f"- 头部实际扣血 {total['head']} 次；累计伤害 {total['lost']/2:g} 心，"
                  f"吃果 {total['orange']} 次，祭坛 {total['altar']} 次，归零复活 {total['respawn']} 次。"
                  f"伤害集中房间（次数） · {', '.join(f'{room} ({n})' for room,n in hotspots.most_common(3)) or '—'}。", "",
                  "### 下一轮复测", ""]
        for surface in SURFACES:
            replies = [o[1][surface] for o in obs if surface in o[1]]
            expected = ("strong" if surface.startswith("hard") else "muted",
                        "grip" if surface.endswith("rough") else "slip")
            if replies and replies.count(expected) / len(replies) < 0.7:
                lines.append(f"- **{surface}** · 两轴均正确 {fraction(replies.count(expected),len(replies))}。"
                             "在相同亮度下放大表面纹理，保留硬度色块；随机轮换四面复测首次预测。")
        for number, label, suggestion in [
            (13, "镜桥", "保持上方空位与下方支点同屏，回看玩家第一次把重心移到空处的时刻。"),
            (17, "重锚", "对比单拉与吸牢后开枪的反馈，回看玩家是否在击发前松手。")]:
            probes = [o[0][f"K{number}"] for o in obs if f"K{number}" in o[0]]
            clean = [p["ms"]/1000 for p in probes if p["solved"] and not p["hint"]]
            if probes and (len(clean)/len(probes) < 0.7 or (clean and median(clean)>45)):
                lines.append(f"- **K{number} {label}** · 独立 {fraction(len(clean),len(probes))}，"
                             f"独立中位 {midpoint(clean)} 秒。{suggestion}")
        body = [o[2]["body"] for o in obs if "body" in o[2]]
        if "damage" in body:
            lines.append(f"- **鲸魂躯干** · {fraction(body.count('damage'),len(body))} 预判掉血。"
                         "用等长的头部接触与躯干穿越实机片段复测，记录玩家先看轮廓还是发光区域。")
        if any(o[4] for o in obs):
            lines.append("- 将首次降到一心的落点与最近可见果枝对照，区分漏看补给和连续受击，再决定是否移动橘子。")
        lines += ["", "同一人反复尝试保留在首个观察窗口内。≥60 秒为本轮复看片段的阈值。"
                  "首次提示后的成功仍属辅助完成；离房未解为右删失，报告其已观察时长。", ""]
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--analyze-telemetry", type=Path, metavar="RUN.jsonl")
    ap.add_argument("--output", type=Path, help="override report destination")
    args = ap.parse_args()
    if args.analyze_telemetry:
        report = diagnosis(read_log(args.analyze_telemetry))
        target = args.output or KIT / ("sample_playtest_diagnosis.md" if args.analyze_telemetry.resolve()
                                       == KIT / "sample_blind_playtest.jsonl" else "playtest_diagnosis.md")
    else:
        report = pacing(json.loads(BLUEPRINT.read_text(encoding="utf-8")))
        target = args.output or KIT / "pacing_audit_report.md"
    target.write_text(report.rstrip()+"\n",encoding="utf-8")
    print(target)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as err:
        sys.exit(str(err))
