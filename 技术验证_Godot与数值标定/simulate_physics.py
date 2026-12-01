#!/usr/bin/env python3
"""鲸魂曲 60 Hz 白盒标尺。直接运行打印 Markdown 表，无第三方依赖、无文件输出。

x 向右，y 向下，位置为脚底中心（格），速度为格/秒。发射时序为有效物理帧，
硬面命中的 2 帧顿帧不产生位移，另计于墙钟时间。中心轨迹不计脚趾极限、
土狼时间或空中掉到目标平面以下再补救。落点为下降穿越台面时的帧内插值。
"""
from __future__ import annotations

from __future__ import annotations

import json
import math
from dataclasses import dataclass
from pathlib import Path

CFG = json.loads(Path(__file__).with_name("physics_calibrated.json").read_text(encoding="utf-8"))
HZ, PX = CFG["simulation_hz"], CFG["tile_px"]
DT = 1 / HZ
M, S, P, W, C = (CFG[key] for key in ("movement", "shrimp", "puffer", "water", "calibration"))
# 鼠标瞄准方向，反冲方向相反。输入的斜向向量在发射时归一化。
AIMS = {"↑": (0, -1), "↗": (1, -1), "→": (1, 0), "↘": (1, 1),
        "↓": (0, 1), "↙": (-1, 1), "←": (-1, 0), "↖": (-1, -1)}
# 起跳中心为 x=0，硬地延伸到 x=+0.5；远岸从落地中心前0.5格开始。
LAUNCH_FLOOR = (-1000., 0., C["ledge_inset_tiles"], 3.)
BACK_WALL = (-1.47, -5.0, -0.47, -3.1)


def launch_speed(height):
    """连续反解含半帧修正的速度；离散采样在单帧重力误差内。"""
    correction = M["gravity"] * DT / 2
    return correction + math.sqrt(2 * M["gravity"] * height + correction**2)


def hard_hit(x, y, size, aim, blocks=(LAUNCH_FLOOR,)):
    """从身体中心到矩形边界，再延伸等长射程，与控制器的 _ray 相同。"""
    ax, ay = AIMS[aim]
    length = math.hypot(ax, ay)
    dx, dy = ax / length, ay / length
    offset = size / (2 * max(abs(dx), abs(dy)))
    origin = (x, y - size / 2)
    for left, top, right, bottom in blocks:
        near, far = 0., offset + S["reach_tiles"]
        for pos, direction, low, high in zip(origin, (dx, dy), (left, top), (right, bottom)):
            if direction == 0:
                if not low <= pos <= high:
                    far = -1.
                    break
            else:
                a, b = (low - pos) / direction, (high - pos) / direction
                near, far = max(near, min(a, b)), min(far, max(a, b))
        if near <= far and far > 1e-9:
            return True
    return False


def vy_next(vy, puffy=False, wet=False):
    if wet:
        g = -W["buoyancy"] if puffy else W["gravity"]
        return min(W["fall_speed"], (vy + g * DT) * math.exp(-W["vertical_drag_per_s"] * DT))
    if puffy and vy >= 0:
        return min(P["fall_speed"], vy + P["fall_gravity"] * DT)
    return min(M["fall_speed"], vy + M["gravity"] * DT)


def shot(aim, hard, puffy, wet, vy):
    distance = S["hard_tiles"] if hard else S["air_tiles"]
    if puffy:
        distance *= P["recoil_scale"]
    if wet:
        distance *= W["recoil_scale"]
    ax, ay = AIMS[aim]
    norm = math.hypot(ax, ay)
    if ay:
        vy = -ay / norm * launch_speed(distance)
    return -ax / norm * distance, vy


@dataclass
class Flight:
    peak: float
    x: float
    seconds: float
    first_apex: int
    fire_tick: int | None


def flight(start="jump", *, form="body", wet=False, aim=None, when="apex", drop=0.,
           steer=1, back_wall=False):
    """完整飞行。start 为 jump/hard；form 为 body/always/apex。
    aim 为一次额外射击；back_wall 时须击中后方硬壁，否则必须打空。两岸均会截光。
    """
    assert start in ("jump", "hard")
    puffy = form == "always"
    x = y = peak = pulse_delta = vy = 0.
    frozen = pulse_left = 0
    apex = fired = shot_origin = None
    if start == "jump":
        if wet and puffy:
            raise ValueError("水中河豚仅可被动上浮")
        vy = -(W if wet else M)["jump_speed"]
    elif start == "hard":
        assert hard_hit(x, y, P["size_tiles"] if puffy else M["size_tiles"], "↓")
        _, vy = shot("↓", True, puffy, wet, 0.)
        frozen = S["hitstop_frames"]
    for tick in range(2000):
        if apex is None and vy_next(vy, puffy, wet) >= 0:
            apex = tick
        if form == "apex" and tick == apex:
            puffy = True
        trigger = tick == (apex if when == "apex" else when)
        if aim and trigger:
            if tick < (S["cooldown_frames"] if start == "hard" else 1):
                return None
            size = P["size_tiles"] if puffy else M["size_tiles"]
            shot_origin = (x, y, size, aim)
            if hard_hit(*shot_origin) or (back_wall and not hard_hit(*shot_origin, (BACK_WALL,))):
                return None
            if back_wall:
                frozen += S["hitstop_frames"]
            distance, vy = shot(aim, back_wall, puffy, wet, vy)
            pulse_left = S["pulse_frames"]
            pulse_delta = distance / pulse_left
            fired = tick
        speed = (0 if puffy else W["walk_speed"]) if wet else (P if puffy else M)["walk_speed"]
        dx = steer * speed * DT + (pulse_delta if pulse_left else 0)
        pulse_left = max(0, pulse_left - 1)
        vy = vy_next(vy, puffy, wet)
        dy = vy * DT
        if dy > 0 and y + dy >= drop - 1e-10:
            if y > drop + 1e-10:  # 整条上升弧低于抬高的目标台面。
                return None
            fraction = min(1., max(0., (drop-y) / dy))
            if aim and fired is None:
                return None
            landing_x = x + dx * fraction
            ledge_x = landing_x - C["ledge_inset_tiles"]
            landing_ledge = (ledge_x, drop, ledge_x + 4, drop + 3)
            if shot_origin and hard_hit(*shot_origin, (landing_ledge,)):
                return None
            return Flight(peak, landing_x, (tick + fraction + frozen) * DT, apex, fired)
        x += dx
        y += dy
        peak = max(peak, -y)
        if back_wall:
            left, top, right, bottom = BACK_WALL
            size = P["size_tiles"] if puffy else M["size_tiles"]
            if x + size/2 > left and x - size/2 < right and y > top and y-size < bottom:
                return None  # 飞行需要擦穿后壁的候选输入不可行。
    raise RuntimeError("2000 帧内未穿过落台平面")


def surface(depth):
    """静止沉底膨胀，脚底穿出水面时清除跨界超调，下一帧开始空气弹道。"""
    y, vy, frames = depth, 0., 0
    while y > 0:
        vy = vy_next(vy, True, True)
        y += vy * DT
        frames += 1
    height = min(W["surface_height_cap_tiles"], depth * W["exit_height_per_depth"])
    vy = -launch_speed(height) if height else 0.
    peak = y = 0.
    while vy < 0:
        vy = vy_next(vy, True)
        y += vy * DT
        peak = max(peak, -y)
    return frames * DT, peak


def safe_gap(x):
    allowance = 2 * C["ledge_inset_tiles"] + C["timing_margin_tiles"]
    return max(0, math.floor(x - allowance))


def optimum(start, aim, **kwargs):
    """在首次下降穿过目标平面前，逐帧搜索唯一一次补枪的最远着陆。"""
    base = flight(start, **kwargs)
    max_tick = math.ceil(base.seconds * HZ)
    first_tick = max(1, base.first_apex) if kwargs.get("form") == "apex" else 1
    options = (flight(start, aim=aim, when=tick, **kwargs) for tick in range(first_tick, max_tick + 1))
    # 水平脉冲走完后，不同射时可能物理等价；平局取第一帧，抑制浮点尾差。
    best = None
    for result in options:
        if result and (best is None or result.x > best.x + 1e-9):
            best = result
    return best


def best_direction(start, **kwargs):
    candidates = ((optimum(start, aim, **kwargs), aim) for aim in AIMS)
    return max((pair for pair in candidates if pair[0]), key=lambda pair: pair[0].x)


def table(headers, rows):
    print("| " + " | ".join(headers) + " |")
    print("|" + "|".join(["---"] * len(headers)) + "|")
    for row in rows:
        print("| " + " | ".join(str(cell) for cell in row) + " |")
    print()


def main():
    assert (HZ, PX) == (60, 16)
    assert M["size_tiles"] == 1 and P["size_tiles"] == 1.5
    print("单位：格。鼠标箭头为开枪方向。各轨迹起落测脚底中心。")
    print("X 对应两端各半脚支撑的净空；脚尖极限 < X+(起步宽+落地宽)/2。")
    print("安全净宽=floor(X-两端各0.5格内缩-0.5格操作余量)，最低为0。")
    print("同高的高度与横距分别读取，同一次轨迹不能同时兑现最高点与落点。\n")
    ledges = []
    for height, expected in ((0, 4.912), (1, 4.461), (2, 3.874), (2.5, 3.459), (3, 2.499)):
        r = flight(drop=-height)
        assert abs(r.x - expected) < .002
        ledges.append((height, f"{r.x:.3f}", safe_gap(r.x)))
    assert flight(drop=-3.1) is None
    print("普通跳：下降时脚底穿过升高台面；仅量轨迹交点，侧壁与头顶须另核净空。")
    table(["对岸高出", "交点X", "几何安全净宽"], ledges)
    window_rows = []
    for start, label, expected in (("jump", "跳+空枪", 5.821), ("hard", "硬地+空枪", 7.841)):
        center = flight(start).first_apex
        results = [flight(start, aim="↓", when=tick) for tick in range(center-5, center+6)]
        minimum = min(r.peak for r in results)
        assert abs(minimum - expected) < .002
        window_rows.append((label, center, f"{center-5}–{center+5}", f"{minimum:.3f}"))
    print("鼠标向下，补枪在顶点前后各五个有效帧，总计11个输入时刻。")
    table(["起手", "顶点帧", "测试帧", "窗口最低峰高"], window_rows)
    actions = [("普通跳", "jump", None), ("跳+空枪", "jump", "↓"),
               ("硬地起手", "hard", None), ("硬地+空枪", "hard", "↓")]
    for wet in (False, True):
        rows = []
        for label, start, aim in actions:
            r = flight(start, wet=wet, aim=aim)
            rows.append((label, f"{r.peak:.3f}", f"{r.x:.3f}", safe_gap(r.x),
                         f"{r.seconds:.3f}", r.fire_tick or "—"))
        print("全程在清水中，水面须高于轨迹" if wet else "空气中，同高双岸，最高点向下补枪")
        table(["动作", "峰高", "中心横距 X", "安全净宽", "总秒数", "补枪有效帧（从0）"], rows)
    rows = []
    for aim in AIMS:
        row = [aim]
        for start in ("jump", "hard"):
            apex = flight(start, aim=aim)
            best = optimum(start, aim)
            row.extend([f"{apex.peak:.2f}", f"{apex.x:.2f}", f"{best.x:.2f}",
                        safe_gap(best.x), best.fire_tick])
        rows.append(row)
    print("全程按右，同高落台。顶点补枪与逐帧择时上限分列。")
    table(["瞄准", "跳峰高", "跳顶点X", "跳择时X", "安全", "开枪帧",
           "硬地峰高", "硬地顶点X", "硬地择时X", "安全", "开枪帧"], rows)

    rows = []
    for form in ("body", "always"):
        puff = form == "always"
        for hard in (False, True):
            label = ("河豚" if puff else "本体") + ("硬面" if hard else "空气")
            # 孤立横射：枪口前一格放竖直硬壁；对照时移走硬壁。向左开枪。
            size = P["size_tiles"] if puff else M["size_tiles"]
            wall = (-size/2-2, -5., -size/2-1, 5.)
            blocks = (wall,) if hard else ()
            assert hard_hit(0., 0., size, "←", blocks) == hard
            values = []
            for wet in (False, True):
                dx, _ = shot("←", hard, puff, wet, 0)
                _, vy = shot("↓", hard, puff, wet, 0)
                # 水中河豚持续受向上浮力，不存在相对于中性介质的单枪弹道峰。
                y = peak = 0.
                if not (puff and wet):
                    while vy < 0:
                        vy = vy_next(vy, puff, wet)
                        y += vy * DT
                        peak = max(peak, -y)
                values.extend([f"{dx:.2f}", "持续起浮" if puff and wet else f"{peak:.2f}"])
                if puff and not wet:
                    assert abs(peak - (3.75 if hard else 2.25)) < .01
            rows.append([label, *values])
    print("单枪，横射不按方向键且完整走完脉冲；竖射峰相对开枪脚底。")
    table(["介质命中", "水上横移", "水上上冲", "水下横移", "水下上冲"], rows)

    rows = []
    for drop in C["abyss_drop_tiles"]:
        for form, label in (("body", "普通跳全程本体"), ("always", "持续河豚地面跳"),
                            ("apex", "普通跳→顶点E")):
            base = flight(form=form, drop=drop)
            horizontal = flight(form=form, drop=drop, aim="←")
            hard = flight(form=form, drop=drop, aim="←", back_wall=True)
            best, direction = best_direction("jump", form=form, drop=drop)
            wall_best, wall_direction = best_direction("jump", form=form, drop=drop, back_wall=True)
            assert wall_direction == "←" and abs(wall_best.x - hard.x) < 1e-8
            rows.append((drop, label, f"{base.x:.2f}", f"{horizontal.x:.2f}",
                         safe_gap(horizontal.x), f"{horizontal.seconds:.2f}",
                         f"{hard.x:.2f}", safe_gap(hard.x), f"{best.x:.2f}", direction, best.fire_tick,
                         f"{wall_best.x:.2f}", wall_direction, wall_best.fire_tick))
    print("K6 无风向右，横射在顶点开枪。硬档单独在后方加硬壁，仅许打一发。")
    print("硬壁 x=[-1.47,-0.47]、y=[-5,-3.1]（起跳脚底为原点），射程/身体净空逐帧检查。")
    print("空枪与打中后壁两档各自遍历八向和有效帧；顶点E方案只搜索膨胀后的一枪。")
    table(["落差", "形态", "无枪X", "空气横射X", "安全", "滞空秒数", "硬壁横射X",
           "安全", "空枪择时X", "瞄准", "帧", "命中后壁择时X", "瞄准", "帧"], rows)
    lower, direction = best_direction("hard", drop=4)
    assert abs(lower.x - 13.501) < .002 and direction == "↙"
    print(f"低4格对岸，本体先打硬底，全八向单发空气补枪最大 X={lower.x:.3f}，"
          f"瞄准{direction}，第{lower.fire_tick}有效帧。\n")

    rows = []
    for depth in C["float_depth_tiles"]:
        seconds, peak = surface(depth)
        rows.append((depth, f"{seconds:.3f}", f"{peak:.3f}"))
        assert abs(peak - min(depth * W["exit_height_per_depth"], W["surface_height_cap_tiles"])) < .01
    print("清水静止起浮，d 为开启河豚处脚底至水面的深度。H=min(10,1.0×d)。")
    table(["深度 d", "到水面秒数", "脚底跃出峰高"], rows)

    # 固定 12/2 样房的基准值；调参数后若标尺改变，先审阅对应房间再更新断言。
    references = [
        ("jump", None, 3.001, 4.912, 3, 2.001, 2.582),
        ("jump", "↓", 6.001, 8.431, 6, 3.673, 4.387),
        ("hard", None, 5.002, 6.342, 4, 2.501, 2.936),
        ("hard", "↓", 8.003, 9.729, 8, 4.172, 4.743),
    ]
    for start, aim, h_air, x_air, gap, h_wet, x_wet in references:
        dry, wet = flight(start, aim=aim), flight(start, aim=aim, wet=True)
        assert abs(dry.peak - h_air) < .002 and abs(dry.x - x_air) < .002
        assert safe_gap(dry.x) == gap
        assert abs(wet.peak - h_wet) < .002 and abs(wet.x - x_wet) < .002
    assert safe_gap(1.49) == 0 and safe_gap(4.49) == 2
    for a, (ax, ay) in AIMS.items():
        mirrored = next(b for b, xy in AIMS.items() if xy == (-ax, ay))
        for hard in (False, True):
            for puff in (False, True):
                dx, vy = shot(a, hard, puff, False, -1)
                rdx, rvy = shot(mirrored, hard, puff, False, -1)
                assert abs(dx + rdx) < 1e-12 and abs(vy - rvy) < 1e-12
                distance = (S["hard_tiles"] if hard else S["air_tiles"]) * (P["recoil_scale"] if puff else 1)
                assert abs(dx + ax * distance / math.hypot(ax, ay)) < 1e-12
                if ay == 0:
                    assert vy == -1
        assert flight("jump", aim=a) and flight("hard", aim=a)
    for drop, x_air, x_hard, x_best in zip(C["abyss_drop_tiles"],
                                         [11.01, 14.85, 18.69], [12.51, 16.35, 20.19],
                                         [15.15, 18.99, 22.83]):
        air = flight(form="apex", drop=drop, aim="←")
        hard = flight(form="apex", drop=drop, aim="←", back_wall=True)
        best = max(optimum("jump", a, form="apex", drop=drop).x for a in AIMS)
        assert abs(air.x - x_air) < .01 and abs(hard.x - x_hard) < .01
        assert abs(best - x_best) < .01
        assert abs(hard.x - air.x - 1.5) < .001
        assert abs(hard.seconds - air.seconds - 2/HZ) < .001
    heights = [flight(start, aim=aim).peak for _, start, aim in actions]
    assert all(abs(a-b) < .01 for a,b in zip(heights, (3,6,5,8)))
    assert abs(flight(wet=True).peak - 2) < .03
    assert flight(form="apex", drop=4, aim="←").x > flight(drop=4, aim="←").x
    assert abs(flight(aim="←").x - flight().x - S["air_tiles"]) < .001
    assert flight(wet=True, start="hard", aim="↓").peak < heights[-1]
    assert hard_hit(0, 0, 1, "↓") and not hard_hit(0, -3, 1, "↓")
    for form in ("body", "always"):
        assert vy_next(0, form == "always") > 0
    print("PASS  60 Hz 弹道、8 向、硬面射线、虾脉冲、沉底跳、慢落与水面深度标尺。")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("请使用普通 python3 运行；-O 会关闭标定断言。")
    main()
