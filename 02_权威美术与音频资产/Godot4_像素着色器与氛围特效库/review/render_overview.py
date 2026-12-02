"""Render frozen native-resolution shader witnesses and the bilingual review plate."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
CATALOG = json.loads((ROOT / "scenes/catalog.json").read_text(encoding="utf-8"))
OUTPUT = ROOT / "00_八大像素着色器效果对比总览图.png"
PANEL_W, IMAGE_Y, SAMPLE_W, SAMPLE_H = 448, 89, 111, 116
SNAPSHOTS = [
    "strength  0.72", "surface_y  0.60     strength  0.83",
    "wind  (1, 0)     strength  0.78", "pressure  0.84     96 BPM",
    "ripple_px  2     reveal  1.00", "head_mask  0 / 1     aura  0.86",
    "flash_mode  2     outline  0.88", "dawn  0.80     sun_x  0.66",
]


def origin(i):
    return 40 + i % 4 * 464, 155 + i // 4 * 437


def smooth(a, b, x):
    u = np.clip((x - a) / (b - a), 0, 1)
    return u * u * (3 - 2 * u)


def normalized(im):
    return np.asarray(im.convert("RGBA"), dtype=float) / 255.0


def rgba(values):
    return Image.fromarray(np.uint8(np.rint(np.clip(values, 0, 1) * 255)))


def vec(*values):
    return np.array(values)


def frame_effect(i, image, plate):
    src = normalized(image)
    h, w = src.shape[:2]
    y, x = np.indices((h, w))
    u, v = (x + .5) / w, (y + .5) / h
    t, power = plate["time"], plate["value"]
    rgb = src[:, :, :3]
    if i == 0:
        column = u + v * .27 + .018 * np.sin(v * 7 + t * .42)
        beams = (.5 + .5 * np.cos(column * 31 + t * .31)) ** 8
        weave = np.sin(x * .064 + t * .67) + np.sin(y * .13 + x * .031 - t * .43)
        lace = 1 - smooth(.025, .19, abs(weave))
        light = beams * (1 - v * .72) * (.72 + .13 * np.sin(t)) + lace * (.10 + v * .16)
        rgb += (1 - rgb) * vec(.21, .56, .60) * light[..., None] * power
    elif i == 1:
        crest = np.floor(h * .60 + 2.4 * np.sin(x * .065 + t * 1.6) + np.sin(x * .11 - t))
        depth = y - crest
        plume = (.5 + .5 * np.sin(x * .12 + t)) * np.exp(-abs(depth + 4) / 7)
        cell = x // 17
        seed = (cell * 37 + cell ** 2 * 3) % 89
        radius = np.hypot(x % 17 - (3 + seed % 11), depth + (t * 9 + seed) % 28)
        rim = abs(radius - (1 + cell % 2)) < .72
        blend = (depth >= 0)[..., None] * .82
        acid = rgb * (1 - blend) + (vec(.065, .32, .16) + rgb * .34) * blend
        acid += vec(.44, .82, .24) * (.78 * (abs(depth) <= 1) + .22 * plume + .62 * rim)[..., None]
        rgb[:] += (acid - rgb) * power
    elif i == 2:
        # The review snapshot uses the gallery's initial horizontal wind.
        across = y + 3 * np.sin(x * .036 - t * 1.6)
        phase = (x - t * 34 + np.floor(across / 18) * 19) % 74
        ribbon = (across % 18 < 1.45) * (1 - smooth(3, 46, phase))
        mote = (across % 18 < 2.5) & (phase < 3)
        dy = np.rint(np.sin(x * .044 - t * 2) * 1.7 * power).astype(int)
        src[:] = src[np.clip(y + dy, 0, h - 1), x]
        rgb += vec(.48, .83, .78) * (ribbon * .55 + mote * .36)[..., None] * power
    elif i == 3:
        phase = (t * 96 / 60) % 1
        a, b = phase / .060, max(phase - .26, 0) / .045
        beat = a * np.exp(1 - a) + .68 * b * np.exp(1 - b)
        cx, cy = (u - .5) * 2, (v - .5) * 2
        edge = smooth(.18, 1.24, np.hypot(cx, cy))
        shift = edge * beat * power * 2.6
        dx, dy = np.rint(cx * shift).astype(int), np.rint(cy * shift).astype(int)
        src[:] = src[np.clip(y + dy, 0, h - 1), np.clip(x + dx, 0, w - 1)]
        veil = (edge * power * (.30 + .48 * beat))[..., None]
        rgb[:] = rgb * (1 - veil * vec(.28, .92, .82)) + vec(.34, .026, .055) * veil
    elif i == 4:
        line = int(h * .59)
        row = y[line:] - line
        dx = np.rint(np.sin((row // 2) * .49 - t * 2.1) * power).astype(int)
        sx, sy = np.clip(x[line:] + dx, 0, w - 1), np.clip(line - 1 - row, 0, h - 1)
        reflected = src[sy, sx].copy()
        reflected[..., 0] = src[sy, np.maximum(sx - 2, 0), 0]
        reflected[..., 2] = src[sy, np.minimum(sx + 2, w - 1), 2]
        reflected[..., :3] *= vec(.70, .78, .93)
        reflected[..., :3] += vec(.027, .046, .10) + vec(.12, .016, .16)
        reflected[..., :3] += (row == 0)[..., None] * vec(.19, .31, .38)
        src[line:] = reflected
    elif i == 7:
        luma = rgb @ vec(.299, .587, .114)
        warm = vec(.19, .13, .22) + smooth(.02, .86, luma)[..., None] * vec(.81, .65, .24)
        radius = np.hypot((u - .66) * w / h, v - .37)
        glow = (.53 * np.exp(-radius * 4.2) + .32 * (radius < .065)) * (1 - smooth(.53, .9, v))
        morning = warm * .73 + rgb * .27 + vec(1, .66, .25) * glow[..., None]
        rgb[:] += (morning - rgb) * smooth(0, 1, power)
    return rgba(src)


def sprite_effect(i, image, role, plate):
    src = normalized(image)
    h, w = src.shape[:2]
    y, x = np.indices((h, w))
    t, power = plate["time"], plate["value"]
    is_head = role == "head"
    offset = 0
    if i == 5 and not is_head:
        offset = np.rint(np.sin(x * .145 - t * 3 + np.sin(y * .09)) * power).astype(int)
    # A two-texel guard band emulates the shader's transparent out-of-bounds reads.
    pad = np.pad(src, ((2, 2), (2, 2), (0, 0)))
    qy, qx = y + offset + 2, x + 2
    out = pad[qy, qx].copy()
    halo = np.maximum.reduce([pad[qy + dy, qx + dx, 3] for dx, dy in ((1,0),(-1,0),(0,1),(0,-1))])
    inside = out[..., 3] > 0
    if i == 5:
        flame = .5 + .5 * np.sin(x * .32 + y * .18 - t * 3)
        glow = vec(1, .88, .67) if is_head else vec(.28, .86, .88)
        mix = power * (.16 + .23 * flame + .14 * is_head)
        out[..., :3] += (glow - out[..., :3]) * mix[..., None]
        if not is_head:
            out[..., 3] *= 1 - power * (.30 + .33 * flame)
        alpha = halo * power * (1 if is_head else .20 + .65 * flame)
    else:
        glow = vec(1, .84, .48)
        alpha = halo * power * (.75 + .25 * np.sin(t * 3))
        if role == "hero":
            out[inside, :3] = vec(.79, 1, 1)
    out[~inside, :3] = glow
    out[~inside, 3] = alpha[~inside]
    return rgba(out)


def pair(i):
    plate = CATALOG[i]
    before = Image.new("RGBA", (320, 180), "black")
    after = before.copy()
    for path, x, y, role in plate["layers"]:
        with Image.open(ROOT / path.removeprefix("res://")) as asset:
            layer = asset.convert("RGBA")
        before.alpha_composite(layer, (x, y))
        if role != "base":
            layer = sprite_effect(i, layer, role, plate)
        after.alpha_composite(layer, (x, y))
    if i not in (5, 6):
        after = frame_effect(i, before, plate)
    cx, cy = plate["crop"]
    x, y = cx - SAMPLE_W // 2, cy - SAMPLE_H // 2
    y = min(max(y, 0), 180 - SAMPLE_H)
    window = (x, y, x + SAMPLE_W, y + SAMPLE_H)
    return [im.crop(window).convert("RGB").resize((222, 232), Image.Resampling.NEAREST)
            for im in (before, after)]


def render():
    page = Image.new("RGB", (1920, 1080), "#0B171F")
    ink = ImageDraw.Draw(page)
    paper, muted, rule = "#F0ECDC", "#ABC1C3", "#40555E"
    fontfile = Path(__file__).with_name("ReviewLettering.ttf")

    def label(x, y, message, size, color=paper, anchor="lt", chinese=False):
        font = ImageFont.truetype(str(fontfile), size) if chinese else ImageFont.load_default(size=size)
        ink.text((x, y), message, fill=color, font=font, anchor=anchor)

    label(40, 28, "WHALE REQUIEM     /     FIELD ATLAS", 17, "#A8DBD7")
    label(40, 62, "鲸魂曲", 58, chinese=True)
    ink.line((253, 65, 253, 117), fill=rule, width=1)
    label(281, 66, "深海像素着色器图谱", 37, chinese=True)
    label(285, 112, "A comparative atlas of eight pixel shaders", 18, muted)
    label(1878, 36, "GODOT  4.4.1     /     CANVAS ITEM", 19, anchor="rt")
    label(1878, 74, "320 x 180   NATIVE FRAME", 17, "#9CD4CD", anchor="rt")
    label(1878, 105, "111 x 116   DETAIL AT 2x", 15, muted, anchor="rt")
    for i, plate in enumerate(CATALOG):
        x, y = origin(i)
        accent = "#" + plate["color"]
        ink.rectangle((x, y, x + PANEL_W - 1, y + 416), fill="#142730")
        ink.rectangle((x, y, x + PANEL_W - 1, y + 2), fill=accent)
        label(x + 13, y + 16, f"{i + 1:02}", 27, accent)
        label(x + 62, y + 13, plate["cn"], 30, chinese=True)
        label(x + 63, y + 52, plate["en"].upper(), 15, muted)
        before, after = pair(i)
        page.paste(before, (x, y + IMAGE_Y))
        page.paste(after, (x + 226, y + IMAGE_Y))
        label(x + 7, y + 329, "原图", 15, muted, chinese=True)
        label(x + 49, y + 330, "SOURCE", 13, muted)
        label(x + 233, y + 329, "着色", 15, accent, chinese=True)
        label(x + 275, y + 330, "SHADER", 13, accent)
        ink.line((x + 12, y + 354, x + 436, y + 354), fill=rule)
        label(x + 12, y + 365, plate["caption"], 17, chinese=True)
        label(x + 13, y + 395, SNAPSHOTS[i], 15, accent)
    ink.line((40, 1030, 1880, 1030), fill=rule)
    label(40, 1045, "WHALE REQUIEM   /   ART & ENGINEERING", 15, muted)
    label(1880, 1043, "同一取景并排对照   ·   整数像素采样", 19, muted, "rt", chinese=True)
    page.save(OUTPUT, optimize=True)


if __name__ == "__main__":
    render()
