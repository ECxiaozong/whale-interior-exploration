"""Cached sprite/tile/prop loaders, true-blue hippo renderer, and crisp 5x7 bitmap font."""
import bisect
import json
import math
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw

OUT = Path(__file__).resolve().parents[1]
ROOT = OUT.parent
ART = ROOT / "美术精灵动画帧包"
ENV = ROOT / "场景瓦片与视差背景包"
NPC = ROOT / "NPC与Boss精灵动画帧包"
UI = ROOT / "特效粒子与UI像素资产包"
GAME = ROOT / "Godot4_鲸魂曲原型工程"
AUDIO = ROOT / "音频与原声带包"
ALBUM = ROOT / "原声带数字专辑包"

NEAR = Image.Resampling.NEAREST
FLIP = Image.Transpose.FLIP_LEFT_RIGHT
INVERT = Image.Transpose.FLIP_TOP_BOTTOM
SIZE = (320, 180)
TAU = math.tau
SR = 44100
SPIRITS = ("shrimp", "puffer", "octopus")
BASE, PUFF, HAT, CLAW = (
    "hippo_base_sheet",
    "hippo_puffer_sheet",
    "octopus_hat_cling_sheet",
    "shrimp_claw_vfx_sheet",
)
MAGIC, HIT = "vfx_world_magic", "vfx_combat_impact"


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


@lru_cache(None)
def art_img(path):
    with Image.open(path) as src:
        return src.convert("RGBA")


def crop_rect(im, rect):
    x, y, w, h = rect
    return im.crop((x, y, x + w, y + h))


def paste_at(im, sp, x, y):
    rx, ry = round(x), round(y)
    if im.mode == "RGBA":
        im.alpha_composite(sp, (rx, ry))
    else:
        im.paste(sp, (rx, ry), sp.getchannel("A"))


def sat(x):
    return 0.0 if x < 0.0 else 1.0 if x > 1.0 else float(x)


def ease(x):
    u = sat(x)
    return u * u * (3.0 - 2.0 * u)


def lerp(a, b, p):
    return a + (b - a) * sat(p)


SHEETS = {
    p.stem: p
    for folder in (
        ART,
        NPC / "ambient_creatures",
        NPC / "whale_ghost_boss",
        NPC / "spirits_and_skeletons",
        UI / "vfx",
    )
    for p in folder.glob("*.json")
}
PHYS = read_json(GAME / "assets/data/physics_calibrated.json")
ACTS = sorted((ENV / "parallax").glob("act*"))
MURALS = sorted((ROOT / "叙事壁画与宣发资产包/murals").glob("*.png"))


@lru_cache(None)
def clip_data(sheet, name):
    path = SHEETS[sheet]
    data = read_json(path)
    track = data["animations"][name]
    atlas = art_img(path.parent / data["image"])
    cells = tuple(crop_rect(atlas, f["rect"]) for f in track["frames"])
    ends = np.cumsum([f.get("duration", 1) for f in track["frames"]]).tolist()
    return cells, ends, track["fps"], track["loop"], tuple(track["frames"])


def sprite_cell(sheet, name, time_s, index=None):
    cells, ends, fps, loop, _ = clip_data(sheet, name)
    if index is None:
        tick = max(0, math.floor(time_s * fps + 1e-7))
        tick = tick % ends[-1] if loop else min(tick, ends[-1] - 1)
        index = bisect.bisect_right(ends, tick)
    return cells[index]


@lru_cache(maxsize=128)
def _rim_cell(rgba, size, rim_q, light_dir):
    """Add warm golden edge highlight (#fff2bd) without bleaching sky-blue body fur."""
    arr = np.frombuffer(rgba, "uint8").reshape(size[1], size[0], 4).copy()
    alpha = arr[:, :, 3] > 0
    up_empty = np.zeros_like(alpha)
    up_empty[1:, :] = ~alpha[:-1, :]
    up_empty[0, :] = True
    side_empty = np.zeros_like(alpha)
    if light_dir <= 0:
        side_empty[:, 1:] = ~alpha[:, :-1]
        side_empty[:, 0] = True
    else:
        side_empty[:, :-1] = ~alpha[:, 1:]
        side_empty[:, -1] = True
    # Exclude dark contour (#0d1020) and red scarf; warm only lit silhouette fur pixels.
    lum = arr[:, :, 0].astype("int32") + arr[:, :, 1].astype("int32") + arr[:, :, 2].astype("int32")
    not_red = arr[:, :, 0].astype("int32") - arr[:, :, 2].astype("int32") < 45
    edge = alpha & (up_empty | side_empty) & (lum > 180) & not_red
    w = rim_q / 20.0
    warm = np.array([255.0, 242.0, 189.0], dtype="float32")
    arr[:, :, :3][edge] = np.clip(arr[:, :, :3][edge] * (1.0 - 0.58 * w) + warm * (0.58 * w), 0, 255).astype("uint8")
    return Image.fromarray(arr)


def draw_hippo(im, x, foot, t, pose="walk", sheet=BASE, index=None, flip=False, rim=0.0, light_dir=-1, shield=False, invert=False):
    cell = sprite_cell(sheet, pose, t, index)
    if flip:
        cell = cell.transpose(FLIP)
    if invert:
        cell = cell.transpose(INVERT)
    if rim > 0.02:
        cell = _rim_cell(cell.tobytes(), cell.size, max(1, min(16, round(rim * 20))), light_dir)
    px, py = round(x - cell.width // 2), round(foot - cell.height + 1)
    if shield:
        cx, cy = round(x), round(foot - cell.height // 2 + 2)
        sh = Image.new("RGBA", SIZE, (0, 0, 0, 0))
        sd = ImageDraw.Draw(sh)
        r = 16 + round(math.sin(t * 9.0))
        sd.ellipse((cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2), fill=(72, 226, 214, 34), outline=(140, 252, 232, 165))
        sd.arc((cx - r, cy - r, cx + r, cy + r), int((t * 140) % 360), int((t * 140) % 360) + 120, fill=(255, 244, 186, 210))
        paste_at(im, sh, 0, 0)
    paste_at(im, cell, px, py)


def draw_spirit(im, who, x, foot, t, pose="idle", flip=False, alpha_mul=1.0):
    cell = sprite_cell(f"{who}_spirit", pose, t)
    if flip:
        cell = cell.transpose(FLIP)
    if alpha_mul < 0.999:
        arr = np.array(cell, copy=True)
        arr[:, :, 3] = np.rint(arr[:, :, 3] * sat(alpha_mul)).astype("uint8")
        cell = Image.fromarray(arr)
    paste_at(im, cell, x - cell.width // 2, foot - cell.height + 1)


@lru_cache(None)
def prop_img(name, index=0):
    path = ENV / "props/props_sheet.json"
    d = read_json(path)
    return crop_rect(art_img(path.parent / d["image"]), d["sprites"][name]["frames"][index]["rect"])


def draw_prop(im, name, x, foot, index=0, flip=False):
    p = prop_img(name, index)
    if flip:
        p = p.transpose(FLIP)
    paste_at(im, p, x - p.width // 2, foot - p.height)


def draw_fx(im, name, x, y, age, sheet=MAGIC):
    cells, ends, fps, _, _ = clip_data(sheet, name)
    if 0.0 <= age < ends[-1] / fps:
        cell = sprite_cell(sheet, name, age)
        paste_at(im, cell, x - cell.width // 2, y - cell.height // 2)


def draw_claw(im, x, y, angle_deg, age):
    if 0.0 <= age < 0.26:
        s = sprite_cell(CLAW, "claw_flash", age).rotate(-angle_deg, NEAR)
        paste_at(im, s, x - s.width // 2, y - s.height // 2)
