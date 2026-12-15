"""对同一轮验证分别记录静态断言、指定落点与真实输入穿门的证据。"""
from collections import Counter
import json
from pathlib import Path

from . import checks, intent, regression, sandbox, scope, storage, transitions


def evaluate(rid, design, edges, tests):
    results = []
    for item in design.get("arrivals", []):
        arrivals = [e.get("landing", {}) for e in edges if e["target"] == rid
                    and e["source"] == item["source"] and e["spawn"] == item["spawn"]]
        ok = bool(arrivals) and all(r.get("status") == "stable" and r["floor_frames"] >= item["floor_frames"]
                                    for r in arrivals)
        results.append(dict(kind="arrival", passed=ok, required=item, observed=arrivals))
    for item in design.get("crossings", []):
        door = next((e for e in edges if e["source"] == rid and e["door"] == item["door"]), None)
        test = next((t for t in tests if t["script"] == item["script"] and t["passed"]), None)
        events = []
        if door and test and door["crossed"]:
            events = [c for c in test["crossings"] if transitions.crossing_key(c) == transitions.crossing_key(door)]
        orders = item["orders"]
        required = set(orders[0]) if orders else set()
        seen = [[key for key in c["unlocked"] if key in required] for c in events]
        ok = bool(seen) and all(order in seen for order in orders) and all(set(s) == required for s in seen)
        results.append(dict(kind="crossing", passed=ok, required=item, observed=seen))
    return results


def coverage(rooms, edges, tests, execute):
    rows = {}
    totals = Counter(static=0, declared=0, observed=0, runtime=0)
    for rid, room in rooms.items():
        path = room.path.with_suffix(".intent.json")
        state = "missing"
        data = {}
        row = rows[rid] = {}
        if path.exists():
            info = intent.describe(room)
            state = info["intent_state"]
            if info["problems"]:
                row["errors"] = info["problems"]
            else:
                data = info["intent"]
        named = data.get("playtests", [])
        observed = [t["script"] for t in tests if t["passed"] and rid in t["rooms"]]
        row.update(state=state, static=len(data.get("checks", [])), declared=named, observed=observed,
                   runtime=len(data.get("arrivals", [])) + len(data.get("crossings", [])),
                   forbidden_notes=len(data.get("forbidden_routes", [])))
        if execute:
            row["assertions"] = evaluate(rid, data, edges, tests)
            row["unobserved"] = sorted(set(named) - set(observed))
        totals.update(k for k in ("static", "declared", "observed", "runtime") if row[k])
        totals[state] += 1
    return dict(total=len(rows), counts=dict(totals), runtime_executed=execute, rooms=rows)


def verify(a):
    snapshot = sandbox.files(storage.FORMAL)
    plan, rooms, edges = scope.select(a)
    if a.group == "intent":
        return coverage(rooms, edges, [], False)
    result = dict(scope=plan, failures=[], review=[])
    full = a.group == "verify"
    playing = full or a.playtest
    if not playing or getattr(a, "static_only", False):
        plan["scripts"] = []
    if a.plan:
        return dict(scope=plan, mode="plan")
    static = full and a.static_only
    result["mode"] = "static" if static else "playtest" if playing else "landing"
    if not rooms and not plan["unregistered"] and not plan["scripts"]:
        return result | {"mode":"no_matching_changes", "executed":False}
    failures = result["failures"]
    try:
        result["world"] = checks.check_world(seams=True)
    except ValueError as exc:
        failures.append(str(exc))
    if full:
        result["regressions"] = regression.compare(details=True)
        additions = result["regressions"]["added"]
        failures.extend(additions)
        if a.room:
            # Keep the full gate intact, but identify diagnostics for the requested room.
            result["regressions"]["room_added"] = [
                issue for issue in additions if issue.partition(" | ")[0] in rooms]
        for rid in plan["unregistered"]:
            if storage.room_path(rid).exists():
                failures.append(f"{rid} 未注册到正式世界")
    tests = []
    if not static and "world" in result:
        tests = transitions.run(edges, plan["scripts"], a.godot, a.frames)
        failures.extend(t["script"] for t in tests if not t["passed"])
        if full and not tests:
            result["review"].append("范围内没有匹配的实走脚本")
        for edge in edges:
            status = edge.get("landing", {}).get("status")
            if status and status not in ("stable", "wind_supported"):
                issue = f'{edge["source"]}#{edge["door"]} → {edge["target"]}/{edge["spawn"]} {edge["form"]} {status}'
                if status in ("repeated_displacement", "bounce_loop") or (status == "fall_reset" and edge["mode"] == "authored"):
                    failures.append(issue)
                else:
                    result["review"].append(issue)
    result.update(summary=transitions.summarize(edges, tests), edges=edges, tests=tests)
    if full:
        result["coverage"] = coverage(rooms, edges, tests, not static and "world" in result)
        for rid, row in result["coverage"]["rooms"].items():
            if row.get("errors"):
                failures.extend(f"{rid} {error}" for error in row["errors"])
            for assertion in row.get("assertions", []):
                if not assertion["passed"]:
                    failures.append(f"{rid} {assertion['kind']} 未满足意图")
            for script in row.get("unobserved", []):
                result["review"].append(f"{rid} {script} 未观察到进入该房")
    if sandbox.files(storage.FORMAL) != snapshot:
        failures.append("验证期间地图或意图有变动，请重新执行")
    result["passed"] = not failures
    result["status"] = ("failed" if failures else "static_only" if static else
                        "review" if result["review"] else "passed")
    if a.out:
        from .report import write_html
        dest = Path(a.out).resolve()
        dest.mkdir(parents=True, exist_ok=True)
        result["report"] = str(dest / "verification.json")
        result["html"] = str(dest / "verification.html")
        write_html(result, Path(result["html"]))
        Path(result["report"]).write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return result
