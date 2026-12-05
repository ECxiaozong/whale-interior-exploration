#!/usr/bin/env python3
"""将正式 Tiled 世界绘成 6 px/格的总览，PNG 的 rooms 字段保存逐房 JSON。"""
import argparse
import json
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw, ImageFont, PngImagePlugin

DEFAULT_WORLD = Path(__file__).resolve().parent / "正式关卡/正式大世界.world"
FONT = "/System/Library/Fonts/STHeiti Medium.ttc"
CELL = 6
BG, PANEL, INK, CAVITY = "#0B1220", "#111B2E", "#E2E8F0", "#162238"
WALL = (None, "#8FA8C2", "#D97706", "#A8465E", "#7E57C2", "#CBD5E1", "#F8FAFC", "#74CAD6", "#CBD5E1")
CORE = {1: "#0D1626", 3: "#3D1521", 4: "#291A47"}
FLUID = (None, "#0EA5E9", "#4ADE80", "#93C5FD", "#93C5FD", "#93C5FD", "#A78BFA")
SECRET, LINK = "#C084FC", "#2DD4BF"
MARKERS = {
    "Spawn": "#38BDF8", "Altar": "#F8FAFC", "Orange": "#FB923C",
    "Gate": "#F43F5E", "PurpleCandle": SECRET,
    **dict.fromkeys(("LoosePlug", "HeavyAnchor", "Salt", "Crate"), "#FBBF24"),
}


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def properties(item):
    return {p["name"]: p["value"] for p in item.get("properties", [])}


@lru_cache(maxsize=16)
def tile_kinds(path, field):
    return {tile["id"]: properties(tile)[field] for tile in read_json(path)["tiles"]}


@dataclass
class Room:
    id: str
    box: tuple
    width: int
    height: int
    walls: list
    fluids: list
    fake: list
    markers: list
    doors: list
    spawns: dict

    def summary(self):
        empty = self.walls.count(0)
        return dict(id=self.id, width=self.width, height=self.height, open_cells=empty,
                    open_percent=round(100 * empty / len(self.walls), 2),
                    fake_wall_cells=sum(self.fake), exits=[d[0] for d in self.doors])


def load_room(world_dir, entry):
    path = world_dir / entry["fileName"]
    doc = read_json(path)
    w, h, tw, th = (doc[k] for k in ("width", "height", "tilewidth", "tileheight"))
    layers = {layer["name"]: layer for layer in doc["layers"]}
    refs = {Path(ref["source"]).stem: ref for ref in doc["tilesets"]}

    def decode(layer, tileset, field):
        ref = refs[tileset]
        kinds = tile_kinds((path.parent / ref["source"]).resolve(), field)
        data = layers[layer]["data"]
        if len(data) != w * h:
            raise ValueError(f"{path.name} 的{layer}格数错误")
        gids = (value & 0x0fffffff for value in data)
        return [kinds[gid - ref["firstgid"]] if gid else 0 for gid in gids]

    walls = decode("地形墙体", "墙面2x2材质", "terrain_kind")
    fluids = decode("流体与风道", "流体与风道", "fluid_kind")
    fake = [bool(gid) for gid in layers.get("伪装假墙", {}).get("data", [0] * (w * h))]
    markers, doors, spawns = [], [], {}
    layer = layers["机关与实体"]
    for obj in layer["objects"]:
        base = {}
        if "template" in obj:
            base = read_json(path.parent / obj["template"])["object"]
        props = properties(base) | properties(obj)
        obj = base | obj
        kind = obj.get("type") or obj.get("class")
        half_height = obj.get("height", 0) / 2
        x = obj["x"] + layer.get("offsetx", 0) + obj.get("width", 0) / 2
        y = obj["y"] + layer.get("offsety", 0) + (-half_height if obj.get("gid") else half_height)
        pos = (min(w * CELL - 1, max(0, int(x * CELL / tw))),
               min(h * CELL - 1, max(0, int(y * CELL / th))))
        if kind in MARKERS:
            markers.append((kind, pos))
        if kind == "Spawn":
            spawns[props["spawn_id"]] = pos
        if kind == "ExitDoor":
            doors.append((props["target_room"], props["target_spawn"], pos))
    box = (entry["x"], entry["y"], w * tw, h * th)
    return Room(properties(doc)["id"], box, w, h, walls, fluids, fake, markers, doors, spawns)


def draw_wall(draw, x, y, kind, enclosed=False):
    color = WALL[kind]
    if kind in (5, 8):
        y += 4 if kind == 8 else 0
        draw.rectangle((x, y, x+5, y+1), fill=color)
    elif kind == 6:
        draw.polygon([(x, y), (x+5, y), (x+5, y+2), (x+4, y+5),
                      (x+3, y+2), (x+1, y+4)], fill=color)
    else:
        draw.rectangle((x, y, x+5, y+5), fill=CORE.get(kind, color) if enclosed else color)
        if kind == 2:
            draw.line([(x+4, y), (x+2, y+2), (x+3, y+3), (x+1, y+5)], fill=CORE[1])


def draw_fluid(draw, x, y, kind, surface=True):
    color = FLUID[kind]
    if kind in (3, 4, 5):
        tip = {3: (3, 1), 4: (1, 3), 5: (4, 3)}[kind]
        draw.point((x+tip[0], y+tip[1]), fill=color)
        draw.point((x+3, y+3), fill=color)
    else:
        draw.rectangle((x, y, x+5, y+5), fill=(*ImageColor.getrgb(color), 125))
        if surface:
            draw.line((x, y, x+5, y), fill=color)


def draw_secret(draw, x, y):
    draw.line((x, y+4, x+4, y), fill=SECRET)
    draw.line((x+3, y+5, x+5, y+3), fill=SECRET)


def draw_marker(draw, x, y, kind):
    color = MARKERS[kind]
    if kind == "Spawn":
        draw.polygon([(x, y-2), (x+2, y+2), (x-2, y+2)], fill=color)
    elif kind == "Altar":
        draw.polygon([(x, y-2), (x+2, y), (x, y+2), (x-2, y)], fill=color)
    elif kind == "Orange":
        draw.ellipse((x-2, y-2, x+2, y+2), fill=color)
    elif kind == "Gate":
        draw.rectangle((x-1, y-2, x, y+2), fill=color)
        draw.line((x-2, y-1, x+1, y-1), fill=color)
    elif kind == "PurpleCandle":
        draw.line((x-2, y, x+2, y), fill=color)
        draw.line((x, y-2, x, y+2), fill=color)
    else:
        draw.rectangle((x-2, y-2, x+1, y+1), fill=color)


def room_image(room):
    w, h = room.width, room.height
    image = Image.new("RGB", (w * CELL, h * CELL), CAVITY)
    draw = ImageDraw.Draw(image, "RGBA")
    for i, kind in enumerate(room.walls):
        col, row = i % w, i // w
        x, y = col * CELL, row * CELL
        if kind:
            enclosed = (0 < col < w-1 and 0 < row < h-1 and
                        all(room.walls[j] in (1, 2, 3, 4) for j in (i-1, i+1, i-w, i+w)))
            draw_wall(draw, x, y, kind, enclosed)
        if room.fluids[i]:
            draw_fluid(draw, x, y, room.fluids[i], row == 0 or room.fluids[i-w] != room.fluids[i])
        if room.fake[i]:
            draw_secret(draw, x, y)
    for kind, (x, y) in room.markers:
        draw_marker(draw, min(max(2, x), image.width-3), min(max(2, y), image.height-3), kind)
    return image


def door_lines(rooms, origins):
    by_id = {room.id: room for room in rooms}
    segments = set()
    for room in rooms:
        x, y, w, h = room.box
        for target, spawn, pos in room.doors:
            other = by_id[target]
            tx, ty, tw, th = other.box
            overlap_x = min(x+w, tx+tw) - max(x, tx)
            overlap_y = min(y+h, ty+th) - max(y, ty)
            if not ((overlap_x == 0 and overlap_y > 0) or (overlap_y == 0 and overlap_x > 0)):
                continue
            # 双向门连到最近的对侧门洞；单向门连到显式指定的出生点。
            start = (origins[room.id][0] + pos[0], origins[room.id][1] + pos[1])
            ox, oy = origins[target]
            ends = [(ox+p[0], oy+p[1]) for back, _, p in other.doors if back == room.id]
            if not ends:
                px, py = other.spawns[spawn]
                ends.append((ox+px, oy+py))
            end = min(ends, key=lambda p: (p[0]-start[0])**2 + (p[1]-start[1])**2)
            segments.add(tuple(sorted((start, end))))
    return segments


WALL_NAMES = ("硬骨", "脆岩", "柔肉", "黏液", "单向骨台", "封口门牙", "光滑硬壁", "下沿单向骨台")
LEGEND = ([("wall", i, name) for i, name in enumerate(WALL_NAMES, 1)]
          + [("fluid", i, name) for i, name in ((1, "清水"), (2, "胃酸"), (3, "风道"), (6, "镜面水"))]
          + [("fake", None, "K14 假墙"), ("link", None, "连通门洞")]
          + [("marker", k, name) for k, name in (("Spawn", "出生点"), ("Altar", "祭坛"),
             ("Orange", "橘子"), ("Gate", "闸门"), ("PurpleCandle", "紫烛"), ("Crate", "骨栓／重锚／盐块／骨箱"))])


def render(world, out):
    rooms = [load_room(world.parent, entry) for entry in read_json(world)["maps"]]
    if not rooms or len({room.id for room in rooms}) != len(rooms):
        raise ValueError("世界必须包含房间，且房间 ID 须唯一")
    title, label, small = [ImageFont.truetype(FONT, size) for size in (24, 15, 13)]
    # 按世界位置排版，在不同起始列、行之间留出门线与房签的空间。
    xs = sorted({r.box[0] for r in rooms})
    top = min(r.box[1] for r in rooms)
    # 只在上下房间确实共边时预留房签高度，错层共用的侧门保持水平。
    caption_rows = set()
    for upper in rooms:
        ux, uy, uw, uh = upper.box
        for lower in rooms:
            lx, ly, lw, _ = lower.box
            if uy + uh == ly and max(ux, lx) < min(ux + uw, lx + lw):
                caption_rows.add(ly)
    origins = {}
    for room in rooms:
        x, y, w, h = room.box
        caption_space = 28 * sum(row <= y for row in caption_rows)
        origins[room.id] = (24 + round((x-xs[0]) * CELL * room.width / w) + xs.index(x)*16,
                            100 + round((y-top) * CELL * room.height / h) + caption_space)
    widths = [26 + round(small.getlength(name)) for _, _, name in LEGEND]
    width = max(sum(widths) + 48, max(origins[r.id][0] + r.width*CELL + 24 for r in rooms))
    height = max(origins[r.id][1] + r.height*CELL for r in rooms) + 68
    image = Image.new("RGB", (width, height), BG)
    draw = ImageDraw.Draw(image, "RGBA")
    draw.rectangle((0, 0, width-1, 54), fill=PANEL)
    draw.text((24, 27), "鲸魂曲   /   正式大世界", font=title, fill=INK, anchor="lm")
    lines = door_lines(rooms, origins)
    draw.text((width-24, 27), f"{len(rooms)} 间房   ·   {len(lines)} 处连通门洞   ·   6 px / 格",
              font=label, fill=INK, anchor="rm")
    summaries = []
    for room in rooms:
        x, y = origins[room.id]
        image.paste(room_image(room), (x, y))
        info = room.summary()
        summaries.append(info)
        draw.text((x, y-7), f"{room.id} · {info['open_percent']:.0f}%   {room.width}×{room.height}",
                  font=label, fill=INK, anchor="lb")
    for a, b in lines:
        draw.line((a, b), fill=LINK, width=2)
    x, y = 24, height-22
    draw.rectangle((0, y-21, width-1, height-1), fill=PANEL)
    for (group, kind, name), advance in zip(LEGEND, widths):
        if group == "wall":
            draw_wall(draw, x, y-3, kind)
        elif group == "fluid":
            draw_fluid(draw, x, y-3, kind)
        elif group == "fake":
            draw_secret(draw, x, y-3)
        elif group == "link":
            draw.line((x, y, x+7, y), fill=LINK, width=2)
        else:
            draw_marker(draw, x+3, y, kind)
        draw.text((x+12, y), name, font=small, fill=INK, anchor="lm")
        x += advance
    metadata = PngImagePlugin.PngInfo()
    metadata.add_itxt("rooms", json.dumps(summaries, ensure_ascii=False))
    image.save(out, format="PNG", pnginfo=metadata)
    return len(rooms), image.size


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--world", type=Path, default=DEFAULT_WORLD)
    parser.add_argument("--out", type=Path, default=Path("/tmp/formal_overview.png"))
    args = parser.parse_args()
    if args.out.suffix.lower() != ".png":
        parser.error("--out 必须是 PNG 路径")
    count, (width, height) = render(args.world, args.out)
    print(f"已渲染 {count} 间房，{width}×{height} px，输出至 {args.out}")


if __name__ == "__main__":
    main()
