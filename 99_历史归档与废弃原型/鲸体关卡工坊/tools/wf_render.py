"""Offline pixel previews using the same layer order and atlas indices as the editor."""
import math
from pathlib import Path

from wf_assets import ASSETS, load_assets, sprite_file
from wf_project import SIZE, deco_size, entity_size, props, room_bottom, room_right, room_tile
from wf_tiles import ATLAS_COLS, atlas_chip, tile_at

WHITEBOX = {"S": "#a664ad", "H": "#83dfea", "-": "#ffd57b", "B": "#f68b75"}
COLORS = {
    "spawn": "#87f6c6", "exit": "#a8a3ff", "checkpoint": "#f7d47a", "spike": "#ffd0bc",
    "bone_box": "#eee6ce", "salt_block": "#ffd7e8", "float_platform": "#c7a57c",
    "pressure_plate": "#f8c471", "gate": "#c3cee7", "bone_plug": "#f6dfbb",
    "candle": "#ffcf81", "teeth": "#f3e8db",
}
DIRECTIONS = {"right": (1, 0), "left": (-1, 0), "up": (0, -1), "down": (0, 1)}


def pixel(value):
    return math.floor(value * SIZE + 0.5)


def pixels(item, size):
    x, y = pixel(item["x"]), pixel(item["y"])
    return x, y, max(1, pixel(item["x"] + size[0]) - x), max(1, pixel(item["y"] + size[1]) - y)


def render(room, out, scale, whitebox, grid, rulers, overrides=None, *, rooms=None):
    try:
        from PIL import Image
    except ImportError as error:
        raise ValueError("渲染需要 Pillow：python3 -m pip install Pillow") from error
    if rooms is None:
        x, y = 0, 0
        cols, rows = room["cols"], room["rows"]
    else:
        x = min(room["worldX"] for room in rooms)
        y = min(room["worldY"] for room in rooms)
        cols, rows = max(map(room_right, rooms)) - x, max(map(room_bottom, rooms)) - y
    if cols * rows * (SIZE * scale) ** 2 > 64_000_000:
        raise ValueError("预览超过 6400 万像素，请减小 --scale")
    atlas, manifest = None, None
    if not whitebox:
        manifest, overrides = load_assets(overrides)
        with Image.open(ASSETS / manifest["atlas"]) as texture:
            atlas = texture.convert("RGBA")
    if rooms is None:
        canvas = room_image(room, whitebox, grid, rulers, manifest, overrides, atlas)
    else:
        canvas = Image.new("RGBA", (cols * SIZE, rows * SIZE), "#111827")
        for neighbor in rooms:
            tile = room_tile(rooms, neighbor)
            image = room_image(neighbor, whitebox, grid, rulers, manifest, overrides, atlas, tile)
            canvas.alpha_composite(image, ((neighbor["worldX"] - x) * SIZE, (neighbor["worldY"] - y) * SIZE))
    out = Path(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    dimensions = (cols * SIZE * scale, rows * SIZE * scale)
    canvas.convert("RGB").resize(dimensions, Image.Resampling.NEAREST).save(out, format="PNG")
    return {"out": str(out), "width": dimensions[0], "height": dimensions[1], "whitebox": whitebox}


def room_image(room, whitebox, grid, rulers, manifest, overrides, atlas, tile=None):
    from PIL import Image, ImageColor, ImageDraw

    sprites = {}
    w, h = room["cols"] * SIZE, room["rows"] * SIZE
    canvas = Image.new("RGBA", (w, h))
    draw = ImageDraw.Draw(canvas)

    def gradient(layer, top, bottom):
        first, last = ImageColor.getcolor(top, "RGBA"), ImageColor.getcolor(bottom, "RGBA")
        target = ImageDraw.Draw(layer)
        for y in range(layer.height):
            t = y / max(1, layer.height - 1)
            color = tuple(round(a + (b - a) * t) for a, b in zip(first, last))
            target.line((0, y, layer.width - 1, y), fill=color)

    gradient(canvas, "#18212f" if whitebox else "#31263e", "#10151e" if whitebox else "#171d2a")

    def rect(x, y, width, height, fill):
        if width > 0 and height > 0:
            draw.rectangle((x, y, x + width - 1, y + height - 1), fill=fill)

    def sprite_image(key):
        if whitebox or key not in manifest["slots"]:
            return None
        if key not in sprites:
            slot = manifest["slots"][key]
            with Image.open(sprite_file(manifest, overrides, key)) as file:
                img = file.convert("RGBA")
            if key not in overrides and slot["source"] == "ooo" and "studyCrop" in slot:
                x, y, width, height = slot["studyCrop"]
                img = img.crop((x, y, x + width, y + height))
            sprites[key] = img
        return sprites[key]

    def sprite(key, x, y, width, height, *, align="bottom", native=False, rotate=0, stretch_x=False):
        img = sprite_image(key)
        if img is None:
            return False
        if rotate:
            img = img.rotate(rotate, expand=True)
        ratio = (
            1 if native and key not in overrides and manifest["slots"][key]["source"] == "ooo"
            else min(width / img.width, height / img.height)
        )
        dw = width if stretch_x else max(1, round(img.width * ratio))
        dh = max(1, round(img.height * ratio))
        dy = {"top": 0, "center": (height - dh) / 2, "bottom": height - dh}[align]
        canvas.alpha_composite(img.resize((dw, dh), Image.Resampling.NEAREST),
                               (math.floor(x + (width - dw) / 2 + 0.5), math.floor(y + dy + 0.5)))
        return True

    def deco(item):
        kind = item["type"]
        x, y, width, height = pixels(item, deco_size(item))
        key = "candle" if kind == "deco_candle" else kind
        has_sprite = sprite(key, x, y, width, height, align="top" if height != width else "bottom")
        if not has_sprite:
            if kind == "bg_eye":
                draw.ellipse((x + width * .06, y + height * .2, x + width * .94, y + height * .8),
                             fill="#9b7195")
            else:
                rect(x + 4, y + 4, width - 8, min(height, width) - 8, "#9b7195")
        if kind == "bg_eye":
            cx, cy = x + width / 2, y + height / 2
            dx, dy = eye_target[0] - cx, eye_target[1] - cy
            length = max(width * .4, math.hypot(dx, dy))
            ai_eye = has_sprite and key not in overrides and manifest["slots"][key]["source"] == "ai"
            px = cx + dx / length * width * (.16 if ai_eye else .26)
            py = cy + dy / length * height * (.075 if ai_eye else .18)
            rx = max(2, width * (.085 if ai_eye else .1))
            ry = max(2, height * (.095 if ai_eye else .12))
            draw.ellipse((px - rx, py - ry, px + rx, py + ry), fill="#151628")
            rect(round(px - width * .025), round(py - height * .06), 2, 2, "#ffedff")

    def wind(entity, data):
        x, y, width, height = pixels(entity, entity_size(entity))
        overlay = Image.new("RGBA", (width, height), "#88bed523")
        pen = ImageDraw.Draw(overlay)
        pen.rectangle((0, 0, width - 1, height - 1), outline="#b7edfa80")
        if data["active"]:
            dx, dy = DIRECTIONS[data["dir"]]
            for ax in range(10, width, 21 if dx else 17):
                for ay in range(8, height, 17 if dx else 21):
                    tip = ax + dx * 4, ay + dy * 4
                    pen.line(((ax - dx * 5, ay - dy * 5), tip), fill="#b7edfad9")
                    pen.line(((ax + dx - dy * 3, ay + dy + dx * 3), tip,
                              (ax + dx + dy * 3, ay + dy - dx * 3)), fill="#b7edfad9")
                    pen.point((ax - dx * 9 - dy * 4, ay - dy * 9 + dx * 4), fill="#a7eafd99")
        else:
            cx, cy = width // 2, height // 2
            pen.ellipse((cx - 5, cy - 5, cx + 5, cy + 5), outline="#b7c9da")
            pen.line((cx - 3, cy + 3, cx + 3, cy - 3), fill="#b7c9da")
        canvas.alpha_composite(overlay, (x, y))

    def acid(entity):
        x, y, width, height = pixels(entity, entity_size(entity))
        overlay = Image.new("RGBA", (width, height))
        gradient(overlay, "#49e4ad94", "#16594cca")
        pen = ImageDraw.Draw(overlay)
        pen.line([(i, max(0, round(1 + math.sin(i / 7) * 1.15))) for i in range(width)],
                 fill="#92ffd0")
        canvas.alpha_composite(overlay, (x, y))
        for i in range(4, width - 3, 17):
            py = y + max(0, height - 4 - round(i * 4.3) % max(1, height - 3))
            if not sprite("acid_bubble", x + i, py, 4, min(4, height)):
                rect(x + i, py, 2, min(2, height), "#bbffdf")

    def entity_sprite(entity):
        kind, data = entity["type"], props(entity)
        x, y, width, height = pixels(entity, entity_size(entity))
        color = COLORS.get(kind, "#ffb4df")
        if kind == "mirror_line":
            rect(x, y + 5, width, 7, "#553f62")
            rect(x, y + 8, width, 1, "#dfcaff")
        elif kind == "float_platform":
            if not sprite(kind, x, y, width, height, align="top", stretch_x=True):
                rect(x, y, width, min(6, height), "#73585a")
                rect(x, y, width, min(2, height), "#efc092")
        elif kind == "gate":
            for offset in range(0, height, SIZE):
                chip = min(SIZE, height - offset)
                if not sprite(kind, x, y + offset, width, chip):
                    rect(x, y + offset, width, chip, color)
        elif kind == "teeth":
            jaw = max(1, height // 2)
            for key, top, alignment in [("teeth_down", y, "bottom"),
                                         ("teeth_up", y + height - jaw, "top")]:
                if not sprite(key, x, top, width, jaw, align=alignment):
                    rect(x, top, width, jaw, color)
        else:
            key = {"spawn": "hippo_idle", "checkpoint": "checkpoint_corrupt" if
                   data.get("state") == "corrupt" else "checkpoint"}.get(kind, kind)
            rotate = {"up": 0, "down": 180, "left": 90, "right": 270}.get(data.get("dir"), 0)
            if not sprite(key, x, y, width, height, native=kind == "exit",
                          rotate=rotate if kind == "spike" else 0):
                if kind == "spike":
                    triangle = [(0, 1), (.5, .25), (1, 1)]
                    for _ in range(rotate // 90):
                        triangle = [(b, 1 - a) for a, b in triangle]
                    draw.polygon([(x + a*(width-1), y + b*(height-1)) for a, b in triangle], fill=color)
                else:
                    rect(x + 1, y + 1, max(1, width - 2), max(1, height - 2), color)

    terrain, entities = room["terrain"], room["entities"]
    if tile is None:
        def tile(col, row):
            return tile_at(terrain, col, row)
    spawn = next((entity for entity in entities if entity["type"] == "spawn"), None)
    eye_target = (pixel(spawn["x"] + .5), pixel(spawn["y"] + .5)) if spawn else (w / 2, h / 2)
    for item in room["decos"]:
        if item.get("layer") != "fg":
            deco(item)
    for entity in entities:
        if entity["type"] == "wind":
            wind(entity, props(entity))
    for row, line in enumerate(terrain):
        for col, char in enumerate(line):
            x, y = col * SIZE, row * SIZE
            if char == ".":
                continue
            if whitebox:
                rect(x, y, SIZE, 4 if char == "-" else SIZE, WHITEBOX[char])
            elif char == "B" and sprite("breakable", x, y, SIZE, SIZE):
                continue
            else:
                chip = atlas_chip(terrain, col, row, char, tile)
                sx, sy = chip % ATLAS_COLS * SIZE, chip // ATLAS_COLS * SIZE
                canvas.alpha_composite(atlas.crop((sx, sy, sx + SIZE, sy + SIZE)), (x, y))
                if char in ("H", "S"):
                    tint = "#69e2ea3b" if char == "H" else "#40164f57"
                    canvas.alpha_composite(Image.new("RGBA", (SIZE, SIZE), tint), (x, y))
                if char == "H" and tile(col, row - 1) != "H":
                    rect(x, y, SIZE, 2, "#baffff")
    for entity in entities:
        if entity["type"] == "acid":
            acid(entity)
    for entity in entities:
        if entity["type"] not in ("acid", "wind"):
            entity_sprite(entity)
    for item in room["decos"]:
        if item.get("layer") == "fg":
            deco(item)
    if grid:
        overlay = Image.new("RGBA", canvas.size)
        guides = ImageDraw.Draw(overlay)
        for x in range(0, w, SIZE):
            guides.line((x, 0, x, h - 1), fill="#dae0f027")
        for y in range(0, h, SIZE):
            guides.line((0, y, w - 1, y), fill="#dae0f027")
        canvas.alpha_composite(overlay)
    if rulers and spawn:
        for n, color in [(3, "#e7e3a3"), (6, "#f99f86"), (8, "#8dd8f6"), (10, "#a99bff")]:
            y = pixel(spawn["y"] + 1 - n)
            if y >= 0:
                for x in range(0, w, 7):
                    draw.line((x, y, min(w - 1, x + 3), y), fill=color)
                draw.text((3, max(0, y - 9)), str(n), fill=color)

    return canvas
