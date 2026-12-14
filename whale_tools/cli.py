"""仓库根目录执行 ./whale 或 python3 whale.py。"""
import argparse
import json
from pathlib import Path
import subprocess
import sys

from inspect_rooms import parse_room
from . import checks, storage, sandbox, intent, reach, regression
from .entities import catalog, describe
from .build import build
from .room import Room
from .tiles import MATERIALS, FLUIDS
from .world import connect, register, world, OPPOSITE


def coords(n, separator=","):
    def parse(value):
        items = tuple(map(int, value.split(separator)))
        if len(items) != n:
            raise argparse.ArgumentTypeError(f"需要 {n} 个整数，用 {separator} 分隔")
        return items
    return parse


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise ValueError(f"{self.prog}: {message}")


def parser():
    root = Parser(description=__doc__)
    root.add_argument("--json", action="store_true", help="结构化输出，也可放在命令末尾")
    root.add_argument("--sandbox", metavar="NAME", help="读写独立沙盒，放在 room/entity/world/intent 前")
    groups = root.add_subparsers(dest="group", required=True)
    rooms = groups.add_parser("room", help="房间读写、白模和验收").add_subparsers(dest="cmd", required=True)
    entities = groups.add_parser("entity", help="模板和机关").add_subparsers(dest="cmd", required=True)
    worlds = groups.add_parser("world", help="世界注册、格式与拓扑").add_subparsers(dest="cmd", required=True)

    boxes = groups.add_parser("sandbox", help="隔离施工和选择性合入").add_subparsers(dest="cmd", required=True)
    designs = groups.add_parser("intent", help="房间设计意图与路线检查").add_subparsers(dest="cmd", required=True)

    def command(group, name, help_text, room=True, write=False):
        p = group.add_parser(name, help=help_text, description=help_text)
        if room:
            p.add_argument("rid", help="正式房号")
        if write:
            p.add_argument("--dry-run", action="store_true", help="仅预览，不写文件")
            p.add_argument("--diff", action="store_true", help="列出逐格和对象变化，搭配 --dry-run 预览")
        return p

    verify = groups.add_parser("verify", help="按改动或指定范围检查接缝、落点、路线与意图")
    verify.set_defaults(cmd="verify")
    travel = command(worlds, "transitions", "按来源、目标检查双向换房落点", False)
    travel.add_argument("--from", dest="source")
    travel.add_argument("--to", dest="target")
    travel.add_argument("--playtest", action="store_true", help="同时采集真实过门信号")
    coverage = command(designs, "coverage", "列出设计记录、静态和实走断言覆盖", False)
    for action in (verify, travel, coverage):
        scope = action.add_mutually_exclusive_group(required=action is verify)
        scope.add_argument("--act", type=int, choices=range(1, 7))
        scope.add_argument("--room")
        scope.add_argument("--all", action="store_true")
        scope.add_argument("--changed", action="store_true", help="比较工作区和 HEAD，沙盒比较正式区")
        scope.add_argument("--since", metavar="REF", help="比较工作区和指定 Git 提交")
        if action is not coverage:
            action.add_argument("--godot", default="")
            action.add_argument("--frames", type=int, default=120)
            action.add_argument("--out", type=Path)
            action.add_argument("--plan", action="store_true", help="只列待执行的检查")
    verify.add_argument("--static-only", action="store_true", help="只跑静态检查，跳过实机证据")

    for op, desc in (("create", "复制 Tiled 数据到独立沙盒"), ("status", "检查变更和冲突"),
                     ("apply", "合入所列房间，默认只预览")):
        p = command(boxes, op, desc, False)
        p.add_argument("name")
        if op == "apply":
            p.add_argument("ids", nargs="+")
            p.add_argument("--write", action="store_true", help="明确写入正式区")
            p.add_argument("--diff", action="store_true")
            p.add_argument("--polish", action="store_true", help="仅合入前两幕已注册房间的视觉调整")
    command(designs, "init", "创建可编辑的 .intent.json", write=True)
    command(designs, "set", "从文件导入并校验意图", write=True).add_argument("file", type=Path)
    command(designs, "show", "读取设计意图")
    command(designs, "check", "检查意图中的可达与禁止路线")
    command(designs, "confirm", "核对后将已有意图绑定到当前地图版本，默认预览").add_argument("--write", action="store_true")
    p = command(rooms, "reachability", "从指定出生点估算能力可达格和轨迹")
    p.add_argument("--ability", default="all", help="base、all 或 shrimp,puffer,octopus 的组合")
    p.add_argument("--spawn")
    p.add_argument("--target", help="机关 ID 或 x,y，默认检查出口")
    p.add_argument("--out", type=Path)
    p = command(rooms, "cheese", "检查意图中的路线，或试探指定目标是否能被越过")
    p.add_argument("--ability", default="base")
    p.add_argument("--spawn")
    p.add_argument("--target", help="机关 ID 或 x,y，给定时预期不可达")
    command(worlds, "platforms", "逐入口复核下穿依赖和单向回路", False).add_argument("--ability", default="base")
    command(worlds, "audit", "筛查各幕风格偏差、空房、连续过道和重复布局", False).add_argument("--act", type=int, choices=range(1, 7))
    command(rooms, "style", "检查本幕材质与景深，列出样板间").add_argument("--strict", action="store_true")
    command(worlds, "regressions", "比较设计问题和缺图块引用基线", False).add_argument(
        "--details", action="store_true", help="按房间和类型汇总存量问题")
    command(rooms, "examples", "只读设计案例与路线断言", False)
    command(rooms, "list", "列出房间和世界位置", False).add_argument("--act", type=int)
    command(rooms, "inspect", "分析拓扑、空间和跳跃").add_argument("--ascii", action="store_true")
    p = command(rooms, "build", "按 JSON 批量施工，默认预览，--write 才落盘")
    p.add_argument("file", help="施工文件，- 从标准输入读取")
    p.add_argument("--diff", action="store_true")
    p.add_argument("--write", action="store_true")
    command(rooms, "diff", "比较沙盒与正式区，或正式区与 HEAD，生成前后对照图").add_argument("--out", type=Path)
    command(rooms, "impact", "查相邻房、跨房联动、存档风险和实走测试")
    p = command(rooms, "review", "汇总严格检查、全景截图和可选的实走证据")
    p.add_argument("--whitebox", action="store_true")
    p.add_argument("--mode", choices=("auto", "godot", "tiled"), default="auto")
    p.add_argument("--out", type=Path)
    p.add_argument("--godot", default="")
    p.add_argument("--playtest", action="store_true", help="运行唯一匹配的实走脚本并记录轨迹")
    p.add_argument("--script", help="指定实走脚本，隐含 --playtest")
    p = command(rooms, "create", "建立未注册白模，默认填满硬骨", write=True)
    p.add_argument("--size", type=coords(2, "x"), default=(32, 18))
    p.add_argument("--fill", choices=MATERIALS, default="hard")
    p.add_argument("--camera", choices=("lock", "snap", "follow", "auto"))
    for name, desc in [("carve", "挖空"), ("paint", "刷墙"), ("water", "刷流体或风道")]:
        p = command(rooms, name, desc, write=True)
        p.add_argument("--rect", type=coords(4), required=True, metavar="X,Y,W,H")
        if name == "paint":
            p.add_argument("--material", choices=MATERIALS, required=True)
        if name == "water":
            p.add_argument("--fluid", choices=FLUIDS, default="water")
    p = command(rooms, "stamp", "导入 ASCII 白模，- 读取标准输入", write=True)
    p.add_argument("file")
    p.add_argument("--at", type=coords(2), default=(0, 0))
    p = command(rooms, "connect", "同幕双向连接，at 从第一间房左侧或顶部数", write=True)
    p.add_argument("target")
    p.add_argument("--side", choices=OPPOSITE, required=True)
    p.add_argument("--at", type=int, required=True)
    p.add_argument("--depth", type=int, default=2)
    p = command(rooms, "check", "严格设计检查，警告也失败")
    p.add_argument("--whitebox", action="store_true")
    p.add_argument("--strict", action="store_true", help="默认启用 strict + hard")
    p = command(rooms, "dress", "按幕精装，草图房先确认白模", write=True)
    p.add_argument("--polish", action="store_true", help="前两幕已认领房间仅更新视觉，保留碰撞与全部机关")
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument("--auto", action="store_true", help="已有精装只预览重铺差异，修复分幕色")
    mode.add_argument("--rebuild", action="store_true", help="按配方重铺已有视觉层，先用 --dry-run --diff 预览")
    mode.add_argument("--recipe", type=Path)
    p = command(rooms, "render", "全景截图")
    p.add_argument("--mode", choices=("auto", "godot", "tiled"), default="auto")
    p.add_argument("--out", type=Path)
    p.add_argument("--godot", default="")
    p = command(rooms, "solve", "从真实出生点试探输入，输出双次验证的路线或未解记录")
    p.add_argument("--spawn")
    p.add_argument("--target", help="出口 ID、对象 ID 或 x,y 格")
    p.add_argument("--ability", help="base、all 或 shrimp,puffer,octopus 的组合")
    p.add_argument("--expect", choices=("reachable", "blocked"), help="目标预期，blocked 用于试探绕行")
    p.add_argument("--attempts", type=int, default=8)
    p.add_argument("--frames", type=int, default=360)
    p.add_argument("--out", type=Path)
    p.add_argument("--godot", default="")
    p = command(rooms, "playtest", "检查并运行已有的 Godot 实走测试")
    traces = p.add_mutually_exclusive_group()
    traces.add_argument("--trace", type=Path, help="输出实际物理帧记录与 PNG 轨迹的目录")
    traces.add_argument("--trace-all", type=Path, help="按固定 60 fps 回放，输出全部经过房间的逐帧 JSON 与指定房间 PNG")
    p.add_argument("--script", help="scripts 下的测试文件名")
    p.add_argument("--godot", default="")
    command(worlds, "graph", "分析已注册房间的门与环路", False)
    p = command(worlds, "chambers", "对比幕内的房间图与分舱图，查找单入口奖励和单向门", False)
    p.add_argument("--act", type=int, choices=range(1, 7), required=True)
    p.add_argument("--trace-dir", type=Path, help="可选，同一回放的逐房 *-trace.json 目录，仅作换房线索")
    p = command(worlds, "check", "校验正式大世界加载格式与重叠", False)
    p.add_argument("--seams", action="store_true", help="同时检查可步行接缝")
    p = command(worlds, "register", "按左上角世界格坐标登记房间", write=True)
    p.add_argument("--at", type=coords(2), required=True)
    command(entities, "list", "列出模板类型，指定房号则列出实例", False).add_argument("rid", nargs="?")
    command(entities, "describe", "查询模板与默认字段", False).add_argument("kind")
    for name, desc in [("add", "放置机关"), ("update", "移动或修改机关"), ("remove", "按 ID 移除机关")]:
        p = command(entities, name, desc, write=True)
        if name == "add":
            p.add_argument("kind")
            p.add_argument("--template", help="模板文件名，去掉 .tj")
        else:
            p.add_argument("oid", type=int)
        if name != "remove":
            p.add_argument("--at", type=coords(2), required=name == "add", help="碰撞体左上角格坐标")
            p.add_argument("--size", type=coords(2, "x"))
            p.add_argument("--channel")
            p.add_argument("--set", action="append", default=[], metavar="KEY=VALUE")
    return root


def fields(args):
    result = {}
    for pair in args.set:
        key, sep, value = pair.partition("=")
        if not key or not sep:
            raise ValueError("字段需要 KEY=VALUE")
        try:
            result[key] = json.loads(value)
        except json.JSONDecodeError:
            result[key] = value
    if args.channel is not None:
        result["channel"] = args.channel
    return result


def execute(a):
    cmd = a.cmd
    opts = dict(dry_run=getattr(a, "dry_run", False), detail=getattr(a, "diff", False))
    if cmd in ("verify", "transitions", "coverage"):
        from .verify import verify
        return verify(a)
    if a.group == "sandbox":
        if a.sandbox:
            raise ValueError("沙盒管理命令不能嵌套 --sandbox")
        if cmd == "apply":
            return sandbox.apply(a.name, a.ids, a.write, a.diff, polish=a.polish)
        return sandbox.create(a.name) if cmd == "create" else sandbox.status(a.name)
    if a.group == "intent":
        room = Room(a.rid)
        if cmd == "show":
            return intent.describe(room)
        if cmd == "confirm":
            return intent.confirm(room, a.write)
        if cmd == "check":
            info = intent.describe(room)
            design = info["intent"]
            if info["problems"]:
                return dict(passed=False, **info)
            result = intent.audit(room) if design["checks"] else dict(model="metadata", passed=bool(design.get("playtests")))
            result.update(intent_state=info["intent_state"], playtests=design.get("playtests", []), played=False,
                          verification="static_only" if design["checks"] else "metadata_only",
                          verify_command=f"./whale verify --room {room.rid}",
                          runtime_pending=len(design.get("arrivals", [])) + len(design.get("crossings", [])))
            result["passed"] &= info["intent_state"] != "stale"
            return result
        return intent.save(room, getattr(a, "file", None), **opts)
    if a.group == "world":
        if cmd == "platforms":
            from .platforms import audit
            return audit(a.ability)
        if cmd == "audit":
            from .style import audit
            return audit(a.act)
        if cmd == "regressions":
            return regression.compare(details=a.details)
        if cmd == "check":
            return checks.check_world(a.seams)
        if cmd == "graph":
            return checks.graph()
        if cmd == "chambers":
            from .chambers import analyze
            return analyze(a.act, a.trace_dir)
        return register(a.rid, *a.at, **opts)
    if cmd == "examples":
        return intent.examples()
    if cmd == "describe":
        return describe(a.kind)
    if cmd == "list":
        if a.group == "entity":
            return list(Room(a.rid).entities()) if a.rid else {k: len(v) for k, v in catalog().items()}
        entries = {m["fileName"]: m for m in world().data["maps"]}
        return [dict(id=p.stem, registered=entries.get(p.relative_to(storage.FORMAL).as_posix()))
                for p in sorted(storage.FORMAL.glob("*/*.tmj"))
                if a.act is None or p.parent.name.startswith(f"{a.act:02d}_")]
    if cmd == "build":
        plan = json.load(sys.stdin) if a.file == "-" else storage.read(Path(a.file))
        return build(a.rid, plan, dry_run=not a.write, detail=a.diff)
    if cmd == "connect":
        return connect(a.rid, a.target, a.side, a.at, a.depth, **opts)
    if cmd == "create":
        return Room.create(a.rid, a.size, a.fill, a.camera).save(**opts)
    r = Room(a.rid)
    extra = {}
    if cmd == "style":
        from .style import style
        result = style(r)
        if a.strict:
            result["passed"] = not result["issues"]
        return result
    if cmd == "reachability":
        return reach.analyze(r, a.ability, a.spawn, a.target, a.out)
    if cmd == "cheese":
        return intent.cheese(r, a.target, a.spawn, a.ability)
    if cmd == "inspect":
        result = parse_room(r.path)
        result.update(intent.describe(r))
        result["platforms"] = list(r.tiles.platforms())
        rows = result.pop("overlay")
        for p in result["platforms"]:
            if p["material"] == "membrane":
                for x in range(p["x"], p["x"]+p["width"]):
                    rows[p["y"]][x] = "v"
        if a.ascii:
            result["ascii"] = ["".join(row) for row in rows]
        return result
    if cmd == "check":
        return checks.evaluate(r, a.whitebox)
    if cmd in ("impact", "diff"):
        from .changes import report
        return report(r, visual=cmd == "diff", out=getattr(a, "out", None))
    if cmd == "review":
        return checks.review(r, out=a.out, whitebox=a.whitebox, mode=a.mode, godot=a.godot,
                             replay=a.playtest, script=a.script)
    if cmd == "render":
        return checks.render(r, a.mode, a.out, a.godot)
    if cmd == "solve":
        from .solve import solve
        return solve(r, spawn=a.spawn, target=a.target, ability=a.ability, expect=a.expect, attempts=a.attempts,
                     frames=a.frames, godot=a.godot, out=a.out)
    if cmd == "playtest":
        if a.trace_all is not None:
            return checks.playtest(r.rid, a.script, a.godot, a.trace_all, all_rooms=True)
        return checks.playtest(r.rid, a.script, a.godot, a.trace)
    if cmd == "carve":
        r.carve(*a.rect)
    elif cmd == "paint":
        r.paint(a.material, *a.rect)
    elif cmd == "water":
        r.water(*a.rect, fluid=a.fluid)
    elif cmd == "stamp":
        text = sys.stdin.read() if a.file == "-" else Path(a.file).read_text(encoding="utf-8")
        r.stamp(text, *a.at)
    elif cmd == "dress":
        extra = r.dress(storage.read(a.recipe) if a.recipe else None, rebuild=a.rebuild)
    elif cmd == "add":
        extra["id"] = r.add(a.kind, *a.at, size=a.size, template=a.template, **fields(a))
    elif cmd == "update":
        r.update(a.oid, at=a.at, size=a.size, **fields(a))
    elif cmd == "remove":
        r.remove(a.oid)
    return r.save(**opts, polish=cmd == "dress" and a.polish) | extra


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    machine = "--json" in argv
    try:
        args = parser().parse_args([x for x in argv if x != "--json"])
        with sandbox.use(args.sandbox):
            result = execute(args)
        if args.sandbox and isinstance(result, dict):
            result["sandbox"] = args.sandbox
        if not machine and args.cmd == "inspect" and args.ascii:
            print("\n".join(result.pop("ascii")))
        if not machine and args.cmd == "chambers":
            from .chambers import brief
            print(brief(result))
            return 0
        if not machine and args.cmd in ("verify", "transitions") and "summary" in result:
            from .report import brief
            print(brief(result))
            return int(not result["passed"])
        print(json.dumps(result, ensure_ascii=False, indent=None if machine else 2,
                         default=lambda v: sorted(v) if isinstance(v, set) else str(v)))
        return int(isinstance(result, dict) and result.get("passed") is False)
    except (ValueError, KeyError, TypeError, RuntimeError, OSError, StopIteration, subprocess.SubprocessError) as e:
        msg = f"{type(e).__name__}: {e}" if not isinstance(e, ValueError) else str(e)
        if machine:
            print(json.dumps({"error": msg}, ensure_ascii=False))
        else:
            print(msg, file=sys.stderr)
        return 2
