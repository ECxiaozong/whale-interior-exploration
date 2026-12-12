"""逐格采样候选轨迹。状态只在落脚、贴墙和浮升处重新展开，空中不能无限起跳。"""
from collections import deque
from functools import lru_cache
import math
from pathlib import Path
import tempfile

from . import ENGINE, storage
from .tiles import WALL, FLOW

PHYS = storage.read(ENGINE / "assets/data/physics_calibrated.json")
ABILITIES = ("shrimp", "puffer", "octopus")
COLORS = {"base": "#4cd6a0", "shrimp": "#43afff", "puffer": "#ffcd56",
          "octopus": "#c399ff", "combo": "#ff9748", "unknown": "#a74456"}
LIMITS = ("静态候选，不能证明通关或绝对不可达。按一格身体采样，闸门关闭，膨胀河豚可沿有净空的酸面漂浮，"
          "有虾时假设脆岩可清除。未求解推箱、开关时序、伤害、镜像重力和动态机关。")


def abilities(text):
    if text == "all":
        return frozenset(ABILITIES)
    if text == "base":
        return frozenset()
    values = frozenset(text.split(","))
    if not values <= set(ABILITIES):
        raise ValueError("能力为 base、all 或 shrimp,puffer,octopus 的任意组合")
    return values


def cells(rect):
    return {(x, y) for y in range(math.floor(rect["y"]/16), math.ceil((rect["y"]+rect["height"])/16))
            for x in range(math.floor(rect["x"]/16), math.ceil((rect["x"]+rect["width"])/16))}


def target_cells(room, target):
    if isinstance(target, str) and "," in target:
        x, y = map(int, target.split(","))
        room.tiles.rect(x, y, 1, 1)
        return {(x, y)}
    for entity in room.entities():
        if str(entity["id"]) == str(target):
            return cells(entity["body_px"])
    raise ValueError(f"{room.rid} 无目标 {target}，可指定对象 ID 或 x,y")


def arc(height, wet, floating, walk):
    """从标定表读取速度和重力，生成相对格。硬地反冲和空中补射分段计算。"""
    hz = PHYS["simulation_hz"]
    env = PHYS["water" if wet else "movement"]
    gravity = env["gravity"]
    speed = PHYS["puffer"]["walk_speed"] if floating else env["walk_speed"]
    vy = -env["jump_speed"] if height else 0
    boost = height in ("air", "double")
    if height in ("hard", "double"):
        gravity *= 1.58
        vy = -math.sqrt(2 * gravity * PHYS["shrimp"]["hard_tiles"])
    x = y = 0.0
    last = (0, 0)
    for tick in range(hz * 18):
        if boost and vy >= 0:
            boost = False
            gravity = env["gravity"] * 1.58
            vy = -math.sqrt(2 * gravity * PHYS["shrimp"]["air_tiles"])
        g = gravity if vy < 0 else env["gravity"] * (1 if wet else 1.38)
        cap = env["fall_speed"]
        if floating and vy >= 0:
            g, cap = PHYS["puffer"]["fall_gravity"], PHYS["puffer"]["fall_speed"]
        vy = min(cap, vy + g/hz)
        if wet:
            vy *= math.exp(-env["vertical_drag_per_s"]/hz)
        y += vy/hz
        if tick >= walk:
            x += speed/hz
        point = (round(x), round(y))
        if point != last:
            yield point[0]-last[0], point[1]-last[1]
            last = point
        if y > 38:
            return


# 生成器只能消耗一次，缓存不可变采样结果。
@lru_cache(maxsize=128)
def steps(*args):
    return tuple(arc(*args))


class Map:
    def __init__(self, room, spawn=None):
        self.room = room
        self.w, self.h = room.tiles.w, room.tiles.h
        self.wall, self.flow = room.tiles.grid[WALL], room.tiles.grid[FLOW]
        self.objects = list(room.entities())
        self.gates = set()
        starts = {}
        for obj in self.objects:
            if obj["kind"] in ("Gate", "Act3SlowGate", "KeyDoor", "ShyGate", "HoldoutGate", "GlassWall"):
                self.gates.update(cells(obj["body_px"]))
            if obj["kind"] == "Spawn":
                b = obj["body_px"]
                sid = obj["fields"]["spawn_id"]
                if sid in starts:
                    raise ValueError(f"出生点重名 {sid}")
                # tiled_world_loader 用对象中心生成 px，ldtk_room 将 Spawn 的 px 作为脚底。
                starts[sid] = (b["x"]+b["width"]/2, b["y"]+b["height"]/2)
        self.spawn = spawn if spawn is not None else ("start" if "start" in starts else next(iter(starts), None))
        if self.spawn not in starts:
            raise ValueError(f"找不到出生点 {self.spawn}，可用 {list(starts)}")
        self.starts = list(starts)
        fx, fy = starts[self.spawn]
        self.authored = (math.floor(fx/16), math.floor((fy-8)/16))
        self.start = self.authored
        # 模拟 safe_spawn 的最近净空格，按行优先打破平局。动态碰撞仍需引擎核实。
        if self.kind(*self.start) not in (0, 5, 8):
            free = ((x,y) for y in range(self.h) for x in range(self.w) if self.kind(x,y) in (0,5,8))
            self.start = min(free, key=lambda p: (16*p[0]+8-fx)**2 + (16*p[1]+16-fy)**2,
                             default=self.authored)

    def kind(self, x, y):
        if not (0 <= x < self.w and 0 <= y < self.h):
            return -1
        if (x,y) in self.gates or self.flow[y*self.w+x] == 2:
            return -2
        return self.wall[y*self.w+x]

    def search(self, powers, *, drop_policy="authored"):
        if drop_policy not in ("authored", "all", "none"):
            raise ValueError("未知平台规则")
        shrimp, puff, octo = (k in powers for k in ABILITIES)
        clear = {0, 5, 8} | ({2} if shrimp else set())
        if self.kind(*self.start) not in (0, 5, 8):
            raise ValueError(f"出生点 {self.spawn} 位于障碍或胃酸中，不能估算")
        # (格坐标, 动作, 上一个采样点)。经过某格和在该格获得下一次起跳机会分开存储。
        root = (self.start, "spawn", None)
        paths = {self.start: root}
        todo = deque([root])
        queued = {self.start}

        def visit(pos, prev, action, rest=False):
            node = (pos, action, prev)
            paths.setdefault(pos, node)
            if rest and pos not in queued:
                queued.add(pos)
                todo.append(node)
            return node

        def floatable(x, y):
            return (puff and 0 < y < self.h-1 and 0 <= x < self.w
                    and self.flow[(y+1)*self.w+x] == 2 and self.kind(x,y-1) in clear)

        while todo:
            origin = todo.popleft()
            x, y = start = origin[0]
            below = self.kind(x, y+1)
            ground = (below > 0 and below not in clear) or below in (5, 8)
            fluid = self.flow[y*self.w+x]
            wet = fluid in (1, 6)
            if below in (5, 8) and not wet and (drop_policy == "all" or (
                    drop_policy == "authored" and self.room.tiles.can_drop((y+1)*self.w+x))):
                visit((x, y+1), origin, "drop", True)
            lift = puff and (wet or fluid == 3)
            grip = octo and any(self.kind(x+dx, y+dy) in (1, 3) for dx, dy in ((1,0),(-1,0),(0,-1)))
            afloat = floatable(x,y)
            if ground or lift or grip or afloat:
                for dx, dy in ((1,0),(-1,0),(0,-1),(0,1)):
                    if dy and not (lift or grip):
                        continue
                    dest = (x+dx, y+dy)
                    if self.kind(*dest) not in clear or (dy > 0 and below in (5, 8)):
                        continue
                    if dy < 0 and lift and not grip and self.flow[dest[1]*self.w+dest[0]] not in (1,3,6):
                        continue
                    visit(dest, origin, "climb" if grip else "lift" if lift else "float" if afloat else "walk", True)
            jumps = ["fall"]
            if ground or grip:
                jumps.append("jump")
                if shrimp and not wet:
                    jumps.append("air")
                    if below in (1, 7):
                        jumps.extend(("hard", "double"))
            for action in jumps:
                for delay in ((0, 16) if action != "fall" else (0,)):
                    for direction in (-1, 0, 1):
                        if not direction and delay:
                            continue
                        px, py = start
                        prev = origin
                        for dx, dy in steps(action if action != "fall" else "", wet, puff and action == "fall", delay):
                            if dx and direction and self.kind(px+direction, py) in clear:
                                nxt = (px+direction, py)
                                prev = visit(nxt, prev, action)
                                px += direction
                            if not dy:
                                continue
                            dest = (px, py+dy)
                            kind = self.kind(*dest)
                            if kind not in clear or (dy > 0 and kind in (5,8)):
                                if dy > 0 and (kind > 0 or floatable(px,py)):
                                    visit((px,py), prev[2], prev[1], True)
                                break
                            can_hold = (puff and self.flow[dest[1]*self.w+px] in (1,3,6)) or (
                                octo and any(self.kind(px+i, dest[1]) in (1,3) for i in (-1,1)))
                            prev = visit(dest, prev, action, can_hold)
                            py += dy
        return paths


def route(paths, targets):
    node = next((paths[p] for p in paths if p in targets), None)
    result = []
    while node:
        pos, action, node = node
        result.append(dict(at=pos, action=action))
    return result[::-1]


def analyze(room, ability="all", spawn=None, target=None, out=None):
    board = Map(room, spawn)
    powers = abilities(ability)
    profiles = [("base", frozenset())] + [(k, frozenset([k])) for k in ABILITIES if k in powers]
    if len(powers) > 1:
        profiles.append(("combo", powers))
    colors, paths = {}, {}
    for name, profile in profiles:
        for point, node in board.search(profile).items():
            colors.setdefault(point, name)
            paths.setdefault(point, node)
    exits = {e["id"]: e["fields"]["target_room"] for e in board.objects if e["kind"] == "ExitDoor"}
    targets = [target] if target is not None else list(exits)
    routes = {str(t): route(paths, target_cells(room, t)) for t in targets}
    dynamic = {e["kind"] for e in board.objects if e["kind"] not in (
        "Spawn","ExitDoor","Altar","Orange","SpecialOrange","DecorProp","Sunbeam","DesignNote")}
    result = dict(room=room.rid, review_in_engine=sorted(dynamic), spawn=board.spawn, entrances=board.starts,
                  authored_cell=board.authored, start_cell=board.start, ability=ability,
                  model="static", limitations=LIMITS, exits=exits, reachable_cells=len(paths),
                  routes=routes, reachable={key: bool(path) for key, path in routes.items()})
    if out is not False:
        from .visual import draw_map
        dest = Path(out or tempfile.mkdtemp(prefix="whale-reach-"))
        result["png"] = draw_map(board, colors, routes, dest)
    return result
