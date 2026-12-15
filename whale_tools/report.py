"""离线审阅同一份验证记录，页面不加载游戏或外部资源。"""
from html import escape


def table(headers, rows):
    heading = "".join(f"<th>{name}</th>" for name in headers)
    body = "".join("<tr>" + "".join(f"<td>{escape(str(v))}</td>" for v in row) + "</tr>" for row in rows)
    return f"<div><table><thead><tr>{heading}</tr></thead><tbody>{body}</tbody></table></div>"


def write_html(result, path):
    summary = result["summary"]
    tests = result["tests"]
    status = {"passed":"检查通过", "review":"有待复核项", "failed":"检查失败", "static_only":"仅静态检查"}
    content = ["""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>鲸魂曲 · 房间验收</title><style>
body{font:16px/1.65 system-ui;background:#071624;color:#deecf1;margin:3vw auto;padding:0 4vw;max-width:1140px}
h1,h2,a,summary{color:#88eadb}h2{margin:2em 0 .5em}strong{color:#ffcb91}
div,pre{overflow:auto;max-height:65vh}table{border-collapse:collapse;width:100%;white-space:nowrap}
td,th{padding:.45em .9em;text-align:left;border-bottom:1px solid #294055}
th{position:sticky;top:0;background:#17334a}tr:hover{background:#183047}
details{margin-top:1em}summary{cursor:pointer}pre{white-space:pre-wrap}
</style><body><a href="verification.json">查看完整 JSON</a>""",
               f'<h1>鲸魂曲 · {status[result["status"]]}</h1>',
               f'<p>范围包含 {len(result["scope"]["rooms"])} 间房，关联 {summary["total"]} 个有向出口。'
               f'本轮实走确认 {summary["crossed"]} 个出口，执行 {len(tests)} 个脚本。</p>',
               '<p>落点按零偏移、松手模拟。过门证据来自通过的脚本。未观察到穿门的路线仍需实走。</p>']
    issues = result.get("regressions", {})
    if "room_added" in issues:
        content.append(f'<p>目标房间新增 {len(issues["room_added"])} 条，全图共新增 {len(issues["added"])} 条。全图新增项均计入失败。</p>')
    for heading, messages in (("失败", result["failures"]), ("需复核", result["review"])):
        if messages:
            content.append(f"<h2>{heading} · {len(messages)}</h2>")
            content.extend(f"<p><strong>{escape(m)}</strong></p>" for m in messages)
    rows = result.get("coverage", {}).get("rooms", {})
    if rows:
        content.append("<h2>房间意图</h2>")
        content.append(table(["房间", "记录", "静态断言", "实机断言通过 / 定义", "声明脚本", "实测进入该房的脚本"],
                             ((rid, row["state"], row["static"],
                               f'{sum(a["passed"] for a in row.get("assertions", []))} / {row["runtime"]}',
                               len(row["declared"]), len(row["observed"])) for rid, row in rows.items())))
    content.append("<h2>出口与落点</h2>")
    content.append(table(["出发房与门号", "目标房", "出生点", "类型", "到达形态", "松手结果", "普通形态对照", "末段站稳帧数", "实走过门"],
                         ((f'{e["source"]} #{e["door"]}', e["target"], e["spawn"], e["mode"],
                           {"base":"普通", "puffer":"河豚"}.get(e.get("landing", {}).get("form"), "—"),
                           e.get("landing", {}).get("status", "未测"), e.get("base_landing", {}).get("status", "—"),
                           e.get("landing", {}).get("floor_frames", "—"),
                           "已确认" if e["crossed"] else "未确认") for e in result["edges"])))
    if tests:
        content.append("<h2>实走轨迹</h2>")
        for t in tests:
            name = escape(t["script"])
            state = "通过" if t["passed"] else "失败"
            lines = [f'{c["frame"]}  {c["source"]} → {c["target"]} / {c["spawn"]}' for c in t["crossings"]]
            detail = escape("\n".join(lines + [t.get("log", "")]) or "未记录正式世界的穿门信号")
            content.append(f"<details><summary>{name} · {state}</summary><pre>{detail}</pre></details>")
    path.write_text("\n".join(content) + "</body></html>\n", encoding="utf-8")


def brief(result):
    plan, summary = result["scope"], result["summary"]
    tests = result["tests"]
    lines = [f'{result["status"]} · {len(plan["rooms"])} 间房 · {summary["total"]} 个有向出口']
    if result["mode"] != "static":
        lines.append("落点  " + "  ".join(f"{k} {v}" for k, v in summary["landings"].items()))
        if tests:
            lines.append(f'实走  {sum(t["passed"] for t in tests)}/{len(tests)} 个脚本通过，'
                         f'观察到 {summary["crossed"]} 个出口')
        else:
            lines.append("本轮没有执行实走脚本")
    if "regressions" in result:
        issues = result["regressions"]
        lines.append(f'全图基线  存量 {issues["existing"]}  新增 {len(issues["added"])}  消失 {len(issues["resolved"])}')
        if "room_added" in issues:
            lines.append(f'目标房间新增 {len(issues["room_added"])} 条。全图新增项均计入失败。')
    for label, key in (("失败", "failures"), ("复核", "review")):
        lines.extend(f"{label}  {m}" for m in result[key])
    for t in tests:
        if not t["passed"]:
            lines.append(t["log"])
    if "html" in result:
        lines.append(result["html"])
    return "\n".join(lines)
