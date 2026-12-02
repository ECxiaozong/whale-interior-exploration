"""Seeded placement over empty space and supported surfaces."""
import math
import random
from collections import Counter

from wf_project import HANGING, SOLID, bounds, deco_size, entity_size


def decorate(room, style, seed, clear=False):
    manual = [deco for deco in room["decos"] if deco.get("auto") is not True]
    removed = len(room["decos"]) - len(manual)
    room["decos"] = manual
    if clear:
        return {"added": 0, "removed": removed, "types": {}}

    terrain = room["terrain"]
    cols, rows = room["cols"], room["rows"]
    occupied = [bytearray(tile != "." for tile in line) for line in terrain]
    rng = random.Random(seed)
    added = []
    ids = {item["id"] for item in manual + room["entities"]}

    def reserve(box):
        left, top, right, bottom = box
        left = max(0, math.floor(left))
        right = min(cols, math.ceil(right))
        if left < right:
            for row in range(max(0, math.floor(top)), min(rows, math.ceil(bottom))):
                occupied[row][left:right] = bytes([1]) * (right - left)

    for entity in room["entities"]:
        # Keep breathing room around entry/exit points as well as clear footprints.
        pad = int(entity["type"] in {"spawn", "exit"})
        left, top, right, bottom = bounds(entity, entity_size(entity))
        reserve((left - pad, top - pad, right + pad, bottom + pad))
    for deco in manual:
        reserve(bounds(deco, deco_size(deco)))

    def free(x, y, w, h):
        return x >= 0 and y >= 0 and x + w <= cols and y + h <= rows and all(
            not any(occupied[row][x:x + w]) for row in range(y, y + h)
        )

    def solid(x, y):
        return 0 <= x < cols and 0 <= y < rows and terrain[y][x] in SOLID

    def floor(x, y):
        return y + 1 < rows and terrain[y + 1][x] in "SHB-"

    positions = [(x, y) for y in range(rows) for x in range(cols)]
    rng.shuffle(positions)
    spawn = next((item for item in room["entities"] if item["type"] == "spawn"), None)

    def candidates(kind, size, location):
        height = size * (2 if kind in HANGING else 1)
        for x, y in positions:
            if not free(x, y, size, height):
                continue
            if location == "ceiling" and not solid(x, y - 1):
                continue
            if location == "floor" and not floor(x, y):
                continue
            if location == "wall" and not (solid(x - 1, y) or solid(x + 1, y)):
                continue
            if location == "wall_floor" and not (floor(x, y) and (
                solid(x - 1, y) or solid(x + 1, y) or solid(x - 2, y) or solid(x + 2, y)
            )):
                continue
            if location == "cavity" and not free(x - 1, y - 1, size + 2, size + 2):
                continue
            yield x, y

    def place(kind, size, x, y):
        base = f"auto_{kind}_{x}_{y}"
        eid = base
        index = 1
        while eid in ids:
            eid = f"{base}_{index}"
            index += 1
        ids.add(eid)
        deco = {"id": eid, "type": kind, "x": x, "y": y, "scale": size, "layer": "bg", "auto": True}
        reserve(bounds(deco, deco_size(deco)))
        room["decos"].append(deco)
        added.append(deco)

    def scatter(kind, count, size, location, *, target=None, fallback=None, spacing=3):
        for _ in range(count):
            positions = [p for p in candidates(kind, size, location) if all(
                abs(p[0] - old["x"]) + abs(p[1] - old["y"]) >= spacing
                for old in added if old["type"] == kind
            )]
            if not positions and fallback is not None:
                positions = [p for p in candidates(kind, size, fallback) if all(
                    abs(p[0] - old["x"]) + abs(p[1] - old["y"]) >= spacing
                    for old in added if old["type"] == kind
                )]
            if not positions:
                break
            x, y = min(positions, key=target) if target else positions[0]
            place(kind, size, x, y)

    def paired_candles():
        pairs = [(x, y) for x, y in candidates("deco_candle", 1, "floor")
                 if x < (cols - 1) / 2 and free(cols - 1 - x, y, 1, 1) and floor(cols - 1 - x, y)]
        for x, y in pairs[:3]:
            place("deco_candle", 1, x, y)
            place("deco_candle", 1, cols - 1 - x, y)
        if not pairs:
            scatter("deco_candle", 3, 1, "floor")

    high = lambda point: abs(point[0] - (cols - 3) / 2) + 1.5 * abs(point[1] - rows / 4)
    dark = lambda point: min(point[0], cols - point[0]) + abs(point[1] - rows / 2)
    density = min(3, max(1, cols // 12))
    if style == "mouth":
        scatter("bg_eye", 1, 3, "cavity", target=high)
        scatter("deco_lamp", density, 1, "ceiling", spacing=7)
        if spawn:
            near = lambda point: abs(point[0] - spawn["x"]) + 2 * abs(point[1] - spawn["y"])
            scatter("deco_candle", 2, 1, "floor", target=near)
    elif style == "stomach":
        scatter("bg_eye", 1, 2, "cavity", target=dark)
        scatter("deco_mushroom", density + 1, 1, "wall_floor", fallback="floor")
        scatter("deco_vine", density, 1, "ceiling", spacing=5)
        scatter("deco_torch", density, 1, "wall", spacing=5)
    elif style == "lungs":
        scatter("deco_lamp", density + 1, 1, "ceiling", target=lambda p: p[1], spacing=7)
        scatter("deco_vine", max(1, density - 1), 1, "ceiling", spacing=9)
        scatter("deco_candle", density, 1, "floor", target=lambda p: p[1])
    else:
        scatter("bg_eye", 2 + density, 2, "cavity", target=high, spacing=5)
        paired_candles()
        scatter("deco_lamp", density, 1, "ceiling", target=high, spacing=6)
    return {"added": len(added), "removed": removed, "types": dict(Counter(d["type"] for d in added))}
