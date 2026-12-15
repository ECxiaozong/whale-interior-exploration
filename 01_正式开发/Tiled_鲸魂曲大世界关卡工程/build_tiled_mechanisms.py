#!/usr/bin/env python3
"""从 Godot 更新搭图工具箱里机关贴图，可同步刷新正式关卡。"""
import argparse
from collections import Counter
from functools import cache
import json
import os
import shutil
from pathlib import Path
import subprocess
import tempfile

from PIL import Image, ImageDraw

from build_tiled_world import HERE, OBJECT_LABELS, OBJECT_NAME_ALIASES, VERSION, prop, read, write
from tiled_object_geometry import ACT_TINTS, MECHANISM_TILESET, body_geometry, map_bindings, properties, terrain_tint
from tiled_object_geometry import resolve_object, tile_geometry


ENGINE = HERE.parent / "Godot4_LDtk实时热重载无字主工程"
SHEET = HERE / "tilesets" / MECHANISM_TILESET
ART = HERE / "assets/常用机关"
TILE_OFFSET_Y = 5
FORMAL = HERE / "正式关卡"
TOOLBOX = HERE / "搭图工具箱"
CLASS_ALIASES = {label: kind for kind, label in OBJECT_LABELS.items()} | OBJECT_NAME_ALIASES
CLASS_ALIASES.update({"鱼骨刺": "Spike", "红蓝块": "ToggleBlock", "装饰物": "DecorProp"})
FIXED_ART = {
    "AeroBubble", "KeyChest", "KeyDoor", "PurpleCandle", "Salt", "AcidRaft", "HeavyAnchor", "LoosePlug",
    "GazeEye", "ShyGate", "Altar", "Orange", "ElectricJelly", "RollingUrchin", "AbyssalEye", "HoldoutGate",
}
LAYER_NAMES = {"机关与实体", "Entities"}
LOGIC_REGIONS = {"Spawn", "ExitDoor", "DarkPocket", "Sunbeam", "DesignNote", "GlowSwarm"}
# Tile IDs are saved in maps. Append new variants to this list.
AERO_SAMPLE = ("AeroBubble", "idle", 16, 16)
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


def variant_for(obj, fields, act, timed_targets=(), gate_targets=None):
    kind = obj.get("type") or obj.get("class")
    kind = CLASS_ALIASES.get(kind, kind)
    if kind == "Plate":
        echo = fields.get("accepts_echo", obj.get("name") == "替身压板")
        linked = fields.get("show_link") and (gate_targets is None or plate_target(fields) in gate_targets)
        variant = ("linked_echo" if echo else "linked") if linked else ("echo" if echo else "plain")
        # high_visibility 只增强运行时光晕，沿用同一块压板缩略图。
    elif kind == "Gate":
        timed = fields.get("requires_plates", 0) > 0 and any(t in timed_targets for t in gate_keys(obj, fields))
        mode = fields.get("gate_mode", "沿用旧配置")
        energy = (fields.get("momentary") or timed) if mode == "沿用旧配置" else mode in ("持续门", "限时门")
        variant = "energy" if energy else "bone"
    elif kind == "Crate":
        variant = fields.get("surface") or "hard_rough"
    elif kind == "ToggleSwitch":
        variant = fields.get("lever_mode") or "touch"
    elif kind == "ToggleBlock":
        variant = str(int(fields.get("phase", 0)) & 1)
    elif kind == "SpecialOrange":
        # The editor atlas has 12 legacy thumbnails; the runtime variant remains unrestricted.
        orange_id = int(fields.get("variant", 1))
        variant = str(orange_id if 1 <= orange_id <= 12 else 1)
    elif kind == "Spike":
        direction = str(fields.get("direction", "up")).lower()
        variant = direction if direction in ("up", "down", "left", "right") else "up"
    elif kind == "AnglerLure":
        stalk = max(12, min(72, fields.get("stalk_px", 28)))
        variant = f"{stalk:g}" + ("_stomach" if act == 2 else "")
    elif kind == "EchoMimic":
        variant = "shy" if fields.get("shy") else "echo"
    elif kind == "DecorProp":
        variant = fields.get("sprite") or fields.get("kind")
        if variant == "tendril_veil":
            variant += f"_{act}"
        elif variant not in decor_sprites():
            return None
    elif kind == "Act2AcidDrop":
        delta = fields["mount_y"] - (obj["y"] + obj["height"] / 2) if "mount_y" in fields else None
        variant = "idle" if delta is None else f"pipe_{delta:g}"
    elif kind == "Act2Platform":
        channel = fields.get("channel")
        variant = channel if channel in ("orange", "cyan", "violet", "red") else "idle"
    elif kind == "Spirit":
        variant = str(fields.get("animal", "shrimp")).lower()
    elif kind in FIXED_ART:
        variant = "idle"
    else:
        return None
    return kind, variant, obj["width"], obj["height"]


def gate_keys(obj, fields):
    return ("gate", obj.get("id")), ("channel", fields.get("channel"))


def plate_target(fields):
    link = fields.get("linked_gate_id")
    return ("gate", link) if link else ("channel", fields.get("channel"))


@cache
def decor_sprites():
    return read(ENGINE / "assets/environment/props/extra_props_decor_sheet.json")["sprites"]


def sample_fields(kind, variant):
    fields = {"channel": "preview"}
    if kind == "Plate":
        fields.update(linked_gate=None, show_link=variant.startswith("linked"),
                      accepts_echo=variant.endswith("echo"))
    elif kind == "Crate":
        fields["surface"] = variant
    elif kind == "ToggleSwitch":
        fields["lever_mode"] = "" if variant == "touch" else variant
    elif kind in ("ToggleBlock", "SpecialOrange"):
        fields["phase" if kind == "ToggleBlock" else "variant"] = int(variant)
    elif kind == "Spike":
        fields["direction"] = variant
    elif kind == "AnglerLure":
        fields["stalk_px"] = float(variant.removesuffix("_stomach"))
    elif kind == "DecorProp":
        fields["sprite"] = "tendril_veil" if variant.startswith("tendril_veil_") else variant
    elif kind == "Altar":
        fields["ability"] = ""
    elif kind == "Orange":
        fields["orange_id"] = "preview"
    elif kind == "Spirit":
        fields["animal"] = variant
    elif kind == "EchoMimic":
        fields["shy"] = variant == "shy"
    elif kind == "Act2Platform":
        fields["channel"] = variant
    return fields


def sample_manifest(samples):
    return [
        dict(kind=kind, variant=variant, width=w, height=h, fields=sample_fields(kind, variant),
             act=(2 if variant.endswith("_stomach") else int(variant.rsplit("_", 1)[1])
                  if variant.startswith("tendril_veil_") else 1))
        for kind, variant, w, h in samples
    ]


def room_objects(path, doc):
    bindings = map_bindings(path, doc)
    objects = []
    for layer in doc["layers"]:
        if layer["type"] != "objectgroup" or not ({layer["name"], layer.get("class")} & LAYER_NAMES):
            continue
        for instance in layer["objects"]:
            obj, fields, tile = resolve_object(path, instance, bindings)
            objects.append((instance, obj | body_geometry(obj, tile), fields))
    gates = set()
    timed = set()
    for _, obj, fields in objects:
        kind = obj.get("type") or obj.get("class")
        kind = CLASS_ALIASES.get(kind, kind)
        if kind == "Gate":
            gates.update(gate_keys(obj, fields))
        elif kind == "Plate" and fields.get("hold_seconds", 0) > 0:
            timed.add(plate_target(fields))
    for instance, obj, fields in objects:
        yield instance, obj, variant_for(obj, fields, properties(doc)["act"], timed, gates)


def template_objects(path, doc):
    bindings = [(doc["tileset"]["firstgid"], (path.parent / doc["tileset"]["source"]).resolve())] if "tileset" in doc else []
    # Template coordinates are local to the stamp; Tiled writes the instance anchor on placement.
    instance = dict(x=0, y=0) | doc["object"]
    obj, fields, tile = resolve_object(path, instance, bindings)
    return obj | body_geometry(obj, tile), fields


def formal_paths():
    return [FORMAL / entry["fileName"] for entry in read(FORMAL / "正式大世界.world")["maps"]]


def tile_sample(tile):
    fields = properties(tile)
    return (fields["mechanism_kind"], fields["mechanism_variant"],
            fields.get("body_width", tile["imagewidth"]), fields["body_height"])


def preview_tile(sample, tiles):
    """原尺寸优先。自定大小沿用同款图，灯须长度只在同一幕配色内取最近值。"""
    if sample in tiles:
        return tiles[sample]
    kind, variant, w, h = sample
    # CeilingPlate 与运行时一样使用倒置的普通压板，保持旧图集的编号。
    if (kind, variant) == ("ToggleSwitch", "ceiling_plate"):
        return preview_tile(("Plate", "plain", w, h), tiles)
    choices = []
    for (name, style, width, height), tile in tiles.items():
        if name != kind:
            continue
        distance = 0
        if style != variant:
            if kind != "AnglerLure" or style.endswith("_stomach") != variant.endswith("_stomach"):
                continue
            distance = abs(float(style.split("_")[0]) - float(variant.split("_")[0]))
        choices.append((distance, abs(width - w) + abs(height - h), tile["id"], tile))
    return min(choices)[-1] if choices else None


def collect_samples():
    # Existing IDs belong to saved tile objects. Even no-longer-used sizes keep their IDs.
    samples = [tile_sample(tile) for tile in read(SHEET)["tiles"]] if SHEET.is_file() else SAMPLES[:]
    additions = set()
    dimensions = {}

    def add(sample):
        if sample:
            additions.add(sample)
            kind, _, w, h = sample
            dimensions.setdefault(kind, set()).add((w, h))

    for sample in [*SAMPLES, AERO_SAMPLE]:
        add(sample)
    for path in formal_paths():
        for _, _, sample in room_objects(path, read(path)):
            add(sample)
    for path in TOOLBOX.rglob("*.tj"):
        obj, fields = template_objects(path, read(path))
        add(variant_for(obj, fields, 1))
    for name, (_, _, w, h) in decor_sprites().items():
        add(("DecorProp", name, w, h))
    for kind, modes in {
        "Gate": ("bone", "energy"), "ToggleBlock": ("0", "1"),
        "Plate": ("plain", "echo", "linked", "linked_echo"),
        "Crate": ("hard_rough", "soft_rough", "soft_smooth"),
        "Act2Platform": ("idle", "orange", "cyan", "violet", "red"),
        "ToggleSwitch": ("touch", "toggle", "unlock", "mirror_flip"), "Spike": ("up", "down", "left", "right"),
        "EchoMimic": ("echo", "shy"), "SpecialOrange": tuple(map(str, range(1, 13))),
    }.items():
        for w, h in dimensions.get(kind, {(16, 16)}):
            for mode in modes:
                add((kind, mode, w, h))
    for kind, variant, w, h in list(additions):
        if kind == "AnglerLure":
            length = variant.removesuffix("_stomach")
            add((kind, length, w, h))
            add((kind, length + "_stomach", w, h))
        elif kind == "DecorProp" and variant.startswith("tendril_veil_"):
            for act in range(1, 7):
                add((kind, f"tendril_veil_{act}", w, h))
    # A scaled instance uses the same artwork and its own gameplay rectangle.
    # Do not append new global IDs for every fractional size saved by Tiled.
    registered = {tile_sample(tile): tile for tile in read(SHEET)["tiles"]} if SHEET.is_file() else {}
    return samples + sorted(s for s in additions.difference(samples) if preview_tile(s, registered) is None)


def build(binary, out):
    art_dir = out / ART.relative_to(HERE)
    sheet = out / SHEET.relative_to(HERE)
    samples = collect_samples()
    tiles = []
    with tempfile.TemporaryDirectory(prefix="whale-mechanisms-") as scratch:
        folder = Path(scratch)
        request = folder / "samples.json"
        write(request, sample_manifest(samples))
        result = subprocess.run([binary, "--audio-driver", "Dummy", "--path", ENGINE, "--script",
                                 "res://scripts/export_tiled_mechanisms.gd", "--", request, folder],
                                text=True, capture_output=True, timeout=120, check=False)
        if result.returncode or "TILED_MECHANISM_ART_PASS" not in result.stdout or "ERROR:" in result.stderr:
            raise ValueError(f"Godot 导出退出码 {result.returncode}\n{result.stdout}{result.stderr}")
        staged = folder / "art"
        staged.mkdir()
        tiles = write_tiles(samples, folder, staged)
        art_dir.mkdir(parents=True, exist_ok=True)
        for image in staged.iterdir():
            shutil.copyfile(image, art_dir / image.name)
    if out != HERE or not sheet.is_file():
        write_sheet(sheet, tiles)
    return tiles


def write_sheet(sheet, tiles):
    sheet.parent.mkdir(parents=True, exist_ok=True)
    write(sheet, dict(**VERSION, type="tileset", name="常用机关", columns=0, objectalignment="bottomleft",
                      tileoffset={"x": 0, "y": TILE_OFFSET_Y},
                      grid=dict(orientation="orthogonal", width=1, height=1), tilecount=len(tiles),
                      tilewidth=max(tile["imagewidth"] for tile in tiles),
                      tileheight=max(tile["imageheight"] for tile in tiles), tiles=tiles))


def add_aero_stamp(tiles):
    """Ship a native-size stamp even when Godot's graphical exporter is unavailable."""
    if any(tile_sample(tile) == AERO_SAMPLE for tile in tiles):
        return tiles
    kind, variant, w, h = AERO_SAMPLE
    image = Image.new("RGBA", (w, h + TILE_OFFSET_Y))
    draw = ImageDraw.Draw(image)
    draw.ellipse((1, 1, 14, 14), fill="#c7fbff9d", outline="#55b6d5")
    draw.arc((2, 2, 13, 13), 342, 105, fill="#a6fff2", width=2)
    draw.arc((2, 2, 13, 13), 109, 146, fill="#ebc4f4", width=2)
    draw.line(((3, 7), (3, 5), (5, 3), (7, 3)), fill="#ffffff", width=1)
    draw.point((5, 7), fill="#ffffff")
    draw.line(((8, 12), (10, 12), (12, 10)), fill="#eaffff")
    image_path = ART / f"{kind}-{variant}-{w}x{h}.png"
    image.save(image_path)
    tile = dict(id=max(tile["id"] for tile in tiles) + 1,
                image="../assets/常用机关/" + image_path.name,
                imagewidth=image.width, imageheight=image.height,
                properties=[prop("mechanism_kind", kind), prop("mechanism_variant", variant), prop("body_height", h)])
    updated = [*tiles, tile]
    write_sheet(SHEET, updated)
    return updated


def write_tiles(samples, folder, art_dir, first_id=0):
    tiles = []
    existing = {tile_sample(t): t for t in read(SHEET)["tiles"]} if SHEET.is_file() else {}
    for index, (kind, variant, w, h) in enumerate(samples, first_id):
        with Image.open(folder / f"{index}.png") as captured:
            image = captured.convert("RGBA")
        bounds = image.getchannel("A").getbbox()
        if not bounds or any(edge in (0, image.size[axis % 2]) for axis, edge in enumerate(bounds)):
            raise ValueError(f"{kind} {variant} {w}×{h} 导出为空或碰到画布边缘")
        # The existing 5 px tile offset is shared by all tiles. Record extra overhang relative to the body anchor.
        body_x, body_y = (image.width - w) // 2, (image.height - h) // 2
        x0, y0, x1, y1 = bounds
        left, top = min(body_x, x0), min(body_y, y0)
        right, bottom = max(body_x + w, x1), max(body_y + h + TILE_OFFSET_Y, y1)
        # Keep transparent margins from existing stamps. Removing them would move
        # the physics body of every instance saved with the previous image size.
        old = existing.get((kind, variant, w, h))
        if old:
            meta = properties(old)
            left = body_x + meta.get("body_left_offset", 0)
            bottom = body_y + h + TILE_OFFSET_Y + meta.get("body_bottom_offset", 0)
            right, top = left + old["imagewidth"], bottom - old["imageheight"]
            if x0 < int(left) or y0 < int(top) or x1 > int(right) or y1 > int(bottom):
                raise ValueError(f"{kind} {variant} {w}×{h} 超出既有预览图边界，须同步迁移旧地图锚点")
        image = image.crop((int(left), int(top), int(right), int(bottom)))
        path = art_dir / f"{kind}-{variant}-{w:g}x{h:g}.png"
        image.save(path)
        metadata = [prop("mechanism_kind", kind), prop("mechanism_variant", variant), prop("body_height", h)]
        if image.width != w:
            metadata += [prop("body_width", w)]
        if left != body_x:
            metadata += [prop("body_left_offset", left - body_x)]
        if bottom != body_y + h + TILE_OFFSET_Y:
            metadata += [prop("body_bottom_offset", bottom - body_y - h - TILE_OFFSET_Y)]
        tiles.append(dict(id=index, image="../assets/常用机关/" + path.name, imagewidth=image.width,
                          imageheight=image.height, properties=metadata))
    return tiles


def update_toolbox(tiles):
    by_sample = {tile_sample(tile): tile for tile in tiles}
    count = 0
    for path in sorted(TOOLBOX.rglob("*.tj")):
        template = read(path)
        obj, fields = template_objects(path, template)
        kind = obj.get("type") or obj.get("class")
        if CLASS_ALIASES.get(kind, kind) in LOGIC_REGIONS and "gid" in template["object"]:
            template["object"].pop("gid")
            template["object"].update(width=obj["width"], height=obj["height"])
            template.pop("tileset", None)
            write(path, template)
            continue
        sample = variant_for(obj, fields, 1)
        if sample is None:
            continue
        tile = preview_tile(sample, by_sample)
        if tile is None:
            raise ValueError(f"{path.name} 缺少 {sample} 预览图")
        template["tileset"] = dict(firstgid=1, source=os.path.relpath(SHEET, path.parent))
        # Instances receive their position from Tiled. Store native art dimensions in the stamp.
        geometry = tile_geometry(obj, tile)
        template["object"].update(gid=tile["id"] + 1, width=geometry["width"], height=geometry["height"])
        write(path, template)
        count += 1
    return count


def update_formal(tiles):
    by_sample = {tile_sample(tile): tile for tile in tiles}
    changes = []
    counts = Counter()
    for path in formal_paths():
        original = path.read_text(encoding="utf-8")
        doc = json.loads(original)
        edits = []
        bindings = map_bindings(path, doc)
        for instance, body, sample in room_objects(path, doc):
            if sample is None:
                continue
            tile = preview_tile(sample, by_sample)
            if tile is None:
                raise ValueError(f"{path.stem} 的 {sample} 尚无贴图，请指定 --godot 重新导出")
            if "gid" not in instance and body.get("gid"):
                # 继承模板的对象应跟随模板更新，尤其是旋转的独立装饰图。
                continue
            if body.get("rotation", 0):
                raise ValueError(f"{path.stem}#{instance['id']} 含旋转，请在 Tiled 里核对锚点")
            if sample[:2] == ("ToggleSwitch", "ceiling_plate"):
                body["gid"] = int(body.get("gid", 0)) | 0x40000000
            edits.append((instance, body, tile))
        source = Path(os.path.relpath(SHEET, path.parent)).as_posix()
        if edits:
            ref = next((r for r in doc["tilesets"] if r["source"] == source), None)
            other_max = max(
                (r["firstgid"] + max([rd.get("tilecount", 0)] + [t["id"] + 1 for t in rd.get("tiles", [])])
                 for r in doc["tilesets"] if r["source"] != source
                 for rd in [read(path.parent / r["source"])]),
                default=1,
            )
            if ref is None:
                first = other_max
                doc["tilesets"].append(dict(firstgid=first, source=source))
            elif any(r["firstgid"] > ref["firstgid"] and ref["firstgid"] + len(tiles) > r["firstgid"] for r in doc["tilesets"]):
                first = other_max
                ref["firstgid"] = first
            else:
                first = ref["firstgid"]
            for instance, body, tile in edits:
                current = resolve_object(path, instance, bindings)[2]
                if current and tile_sample(current)[:2] == tile_sample(tile)[:2]:
                    # 同款自定义缩放保持原图和锚点。仅图集重排时换编号。
                    tile = current
                    if instance["gid"] == (int(body["gid"]) & 0xf0000000) | (first + tile["id"]):
                        continue
                flags = int(body.get("gid", 0)) & 0xf0000000
                updated = tile_geometry(body, tile) | {"gid": flags | (first + tile["id"])}
                if any(instance.get(key) != value for key, value in updated.items()):
                    instance.update({key: int(value) if isinstance(value, float) and value.is_integer() else value
                                     for key, value in updated.items() if instance.get(key) != value})
                    counts[properties(tile)["mechanism_kind"]] += 1
        if doc != json.loads(original):
            changes.append((path, original, doc))
    for path, original, doc in changes:
        if path.read_text(encoding="utf-8") != original:
            raise ValueError(f"{path} 刷新期间被修改，请重新运行")
        write_room(path, original, doc)
    return counts


def write_room(path, original, doc):
    first_key = original.splitlines()[1] if "\n" in original else ""
    indent = len(first_key) - len(first_key.lstrip(" "))
    path.write_text(json.dumps(doc, ensure_ascii=False, indent=indent or 2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", help="重新导出图集时使用的 Godot 4.4.1 可执行文件")
    parser.add_argument("--out", type=Path, default=HERE,
                        help="输出到其他目录时只生成图集")
    parser.add_argument("--refresh-formal", action="store_true", help="同步刷新正式大世界里的对象")
    args = parser.parse_args()
    out = args.out.resolve()
    if args.godot:
        tiles = build(args.godot, out)
        print(f"已导出 {len(tiles)} 张 Godot 机关贴图")
    elif args.refresh_formal and out == HERE:
        tiles = add_aero_stamp(read(SHEET)["tiles"])
    else:
        parser.error("请用 --godot 重新导出，或用 --refresh-formal 同步既有图集")
    if out == HERE:
        if args.refresh_formal:
            counts = update_formal(tiles)
            print(f"已刷新 {sum(counts.values())} 个正式地图对象 {dict(sorted(counts.items()))}")
        print(f"已同步 {update_toolbox(tiles)} 个搭图工具箱贴图模板")
        if args.godot:
            write_sheet(SHEET, tiles)
