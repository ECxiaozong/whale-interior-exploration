#!/usr/bin/env python3
"""从 Godot 更新搭图工具箱里压板、闸门、骨箱和拉杆的贴图。"""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

from PIL import Image

from build_tiled_world import HERE, NAMES, VERSION, prop, read, write


ENGINE = HERE.parent / "Godot4_LDtk实时热重载无字主工程"
SHEET = HERE / "tilesets/常用机关.tsj"
ART = HERE / "assets/常用机关"
PADDING = 16
TILE_OFFSET_Y = 5
CLASS_ALIASES = {NAMES[kind]: kind for kind in ("Plate", "Gate", "Crate")} | {"交替开关": "ToggleSwitch"}
# Tile IDs are saved in maps. Append new variants to this list.
SAMPLES = [
    ("Plate", "plain", 16, 16),
    ("Plate", "echo", 16, 16),
    ("Plate", "linked", 48, 2),
    ("Gate", "bone", 16, 48),
    ("Gate", "energy", 16, 48),
    ("Crate", "hard_rough", 16, 16),
    ("Crate", "soft_rough", 32, 32),
    ("Crate", "soft_smooth", 32, 64),
    ("ToggleSwitch", "toggle", 16, 16),
    ("ToggleSwitch", "unlock", 16, 16),
    ("Plate", "linked", 16, 2),
    ("Plate", "linked", 32, 2),
    ("Plate", "linked", 40, 4),
    ("Plate", "linked_echo", 32, 4),
    ("Gate", "bone", 16, 32),
    ("Gate", "bone", 16, 80),
]


def sample_fields(kind, variant):
    fields = {"channel": "preview"}
    if kind == "Plate":
        fields.update(linked_gate=None, show_link=variant.startswith("linked"),
                      accepts_echo=variant.endswith("echo"))
    elif kind == "Crate":
        fields["surface"] = variant
    elif kind == "ToggleSwitch":
        fields["lever_mode"] = variant
    return fields


def template_sample(obj, base=None):
    base = base or {}
    kind = obj.get("type") or obj.get("class") or base.get("type") or base.get("class")
    kind = CLASS_ALIASES.get(kind, kind)
    fields = {item["name"]: item["value"] for src in (base, obj) for item in src.get("properties", [])}
    if kind == "Plate":
        echo = fields.get("accepts_echo", obj.get("name", base.get("name")) == "替身压板")
        variant = ("linked_echo" if echo else "linked") if fields.get("show_link") else ("echo" if echo else "plain")
    elif kind == "Gate":
        variant = "energy" if fields.get("momentary") else "bone"
    elif kind == "Crate":
        variant = fields.get("surface", "hard_rough")
    elif kind == "ToggleSwitch" and fields.get("lever_mode"):
        variant = fields["lever_mode"]
    else:
        return None
    return kind, variant, obj.get("width", base.get("width")), obj.get("height", base.get("height"))


def build(binary, out):
    art_dir = out / ART.relative_to(HERE)
    sheet = out / SHEET.relative_to(HERE)
    art_dir.mkdir(parents=True, exist_ok=True)
    manifest = [dict(kind=kind, variant=variant, width=w, height=h, fields=sample_fields(kind, variant))
                for kind, variant, w, h in SAMPLES]
    tiles = []
    with tempfile.TemporaryDirectory(prefix="whale-mechanisms-") as scratch:
        folder = Path(scratch)
        request = folder / "samples.json"
        write(request, manifest)
        result = subprocess.run([binary, "--audio-driver", "Dummy", "--path", ENGINE, "--script",
                                 "res://scripts/export_tiled_mechanisms.gd", "--", request, folder],
                                text=True, capture_output=True, timeout=90, check=False)
        if result.returncode or "TILED_MECHANISM_ART_PASS" not in result.stdout or "ERROR:" in result.stderr:
            raise ValueError(result.stdout + result.stderr)
        for index, (kind, variant, w, h) in enumerate(SAMPLES):
            with Image.open(folder / f"{index}.png") as captured:
                image = captured.convert("RGBA")
            left, top, right, bottom = image.getchannel("A").getbbox()
            if left < PADDING or right > PADDING + w or bottom > PADDING + h + TILE_OFFSET_Y:
                raise ValueError(f"{kind} {variant} {w}×{h} 跨出摆放范围")
            top = min(PADDING, top)
            bottom = PADDING + h + TILE_OFFSET_Y
            image = image.crop((PADDING, top, PADDING + w, bottom))
            path = art_dir / f"{kind}-{variant}-{w}x{h}.png"
            image.save(path)
            tiles.append(dict(id=index, image=os.path.relpath(path, sheet.parent),
                              imagewidth=w, imageheight=image.height,
                              properties=[prop("mechanism_kind", kind), prop("mechanism_variant", variant),
                                          prop("body_height", h)]))
    sheet.parent.mkdir(parents=True, exist_ok=True)
    write(sheet, dict(**VERSION, type="tileset", name="常用机关", columns=0, objectalignment="bottomleft",
                      tileoffset={"x": 0, "y": TILE_OFFSET_Y},
                      grid=dict(orientation="orthogonal", width=1, height=1), tilecount=len(tiles),
                      tilewidth=max(tile["imagewidth"] for tile in tiles),
                      tileheight=max(tile["imageheight"] for tile in tiles), tiles=tiles))
    return tiles


def update_toolbox(tiles):
    for path in sorted((HERE / "搭图工具箱").rglob("*.tj")):
        template = read(path)
        obj = template["object"]
        if template.get("tileset", {}).get("source", "").endswith("/" + SHEET.name):
            obj["height"] = SAMPLES[obj["gid"] - 1][3]
        sample = template_sample(obj)
        if sample is None:
            continue
        tile = tiles[SAMPLES.index(sample)]
        template["tileset"] = dict(firstgid=1, source=os.path.relpath(SHEET, path.parent))
        obj.update(gid=tile["id"] + 1, height=tile["imageheight"])
        write(path, template)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--out", type=Path, default=HERE,
                        help="输出到其他目录时只生成图集，保留搭图工具箱模板")
    args = parser.parse_args()
    tiles = build(args.godot, args.out.resolve())
    if args.out.resolve() == HERE:
        update_toolbox(tiles)
    print(f"已导出 {len(tiles)} 张 Godot 机关贴图")
