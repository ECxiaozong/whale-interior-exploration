#!/usr/bin/env python3
"""验收 Godot 色板、Tiled 地形落笔、对象图集与 1:1 实机画布。"""
import argparse
import concurrent.futures
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageChops

import build_tiled_mechanisms as mechanisms
import build_tiled_world as build
from tiled_object_geometry import body_geometry, map_bindings, resolve_object


ENGINE = build.HERE.parent / "Godot4_LDtk实时热重载无字主工程"


def run(command):
    result = subprocess.run(command, capture_output=True, text=True, timeout=90)
    if result.returncode or "ERROR:" in result.stderr or "ObjectDB instances leaked" in result.stderr:
        raise ValueError(result.stdout + result.stderr)
    return result.stdout + result.stderr


def require(ok, message):
    if not ok:
        raise ValueError(message)


def rgba(path):
    with Image.open(path) as image:
        return image.convert("RGBA")


def match_image(a, b, description):
    require(a.size == b.size and a.tobytes() == b.tobytes(), description)


def match_mechanism_image(saved, captured, description):
    # GPU readback quantizes premultiplied colors. Compare their visible result in Tiled.
    require(saved.size == captured.size, description)
    alpha_diff = ImageChops.difference(saved.getchannel("A"), captured.getchannel("A"))
    require(alpha_diff.getextrema()[1] <= 1, description)
    for tint in ((25, 28, 35, 255), (255, 255, 255, 255)):
        backdrop = Image.new("RGBA", saved.size, tint)
        before = Image.alpha_composite(backdrop, saved).convert("RGB")
        after = Image.alpha_composite(backdrop, captured).convert("RGB")
        diff = ImageChops.difference(before, after)
        require(max(high for _, high in diff.getextrema()) <= 2, description)


def render(rasterizer, source, target):
    run([rasterizer, "--no-smoothing", source, target])
    return rgba(target)


def check_brushes(tiled, rasterizer, preview, scratch):
    files = [build.HERE / "tilesets" / (name + ".tsj") for name in build.SETS[:2]]
    sets = [build.read(path) for path in files]
    width = max(len(ts["wangsets"]) for ts in sets)
    firstgids = build.FIRST[:2]
    fixture = scratch / "笔刷验收.tmj"
    build.write(fixture, dict(type="map", orientation="orthogonal", renderorder="right-down",
        tilewidth=16, tileheight=16, width=width, height=2, infinite=False, nextlayerid=2,
        tilesets=[dict(firstgid=gid, source=os.path.relpath(path, scratch))
                  for gid,path in zip(firstgids,files)],
        layers=[dict(id=1, type="tilelayer", name="地形笔刷", x=0, y=0, opacity=1, visible=True,
                     width=width, height=2, data=[0]*(width*2))]))
    atlas = preview / "实机对象图集.tsj"
    log = run([tiled, "--new-instance", "--evaluate", build.HERE / "verify_tiled_preview.mjs", fixture, atlas])
    require("TILED_PREVIEW_BRUSH_PASS" in log, log or "Tiled 未执行笔刷验收")
    screen = render(rasterizer, fixture, scratch / "brush.png")
    for row,(ts,path) in enumerate(zip(sets,files)):
        source = rgba(path.parent / ts["image"])
        for x, brush in enumerate(ts["wangsets"]):
            slot = brush["tile"]
            left, top = slot % ts["columns"] * 16, slot // ts["columns"] * 16
            match_image(source.crop((left,top,left+16,top+16)),
                        screen.crop((x*16,row*16,x*16+16,row*16+16)), brush["name"]+"画布像素不同")
    return sum(len(ts["wangsets"]) for ts in sets)


def check_canvas(rasterizer, preview, scratch):
    world = build.read(preview / "实机预览.world")
    source_world = build.read(build.HERE / "正式关卡/正式大世界.world")
    require(bool(world["maps"]) and len(world["maps"]) == len(source_world["maps"]), "预览房间数量与正式世界不同")

    def check_room(entry):
        source = preview / entry["fileName"]
        room = build.read(source)
        require(room["layers"][0]["type"] == "imagelayer" and room["layers"][0]["locked"], source.name+"预览层未锁定")
        screen = render(rasterizer, source, scratch / (source.stem + ".png"))
        godot = rgba(source.with_suffix(".png"))
        require(godot.size == (entry["width"],entry["height"]), source.name+"未覆盖整个房间")
        match_image(godot, screen, source.name+" Tiled 画布与 Godot 渲染不同")

    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(check_room,world["maps"]))
    refs = build.read(preview / "实机对象图集.tsj")["tiles"]
    for item in refs:
        x,y,w,h = (item[k] for k in ("x","y","width","height"))
        require(0 <= x < x+w <= item["imagewidth"] and 0 <= y < y+h <= item["imageheight"],
                "对象图集切片超出房间")
    return len(world["maps"]),len(refs)


def check_mechanisms(tiled, rasterizer, godot, scratch):
    sheet = build.read(mechanisms.SHEET)
    tiles = {tile["id"] + 1: tile for tile in sheet["tiles"]}
    templates = []
    objects = [dict(id=1, type="Spawn", name="起点", x=0, y=0, width=16, height=16,
                    properties=[build.prop("spawn_id", "start")])]
    for path in sorted((build.HERE / "搭图工具箱").rglob("*.tj")):
        template = build.read(path)
        if Path(template.get("tileset", {}).get("source", "")).name != mechanisms.SHEET.name:
            continue
        index = len(templates)
        x, y = 64 * (index % 4), 96 * (1 + index // 4)
        tile = tiles[template["object"]["gid"]]
        image = rgba(mechanisms.SHEET.parent / tile["image"])
        templates.append((tile, image, x, y))
        objects.append(dict(id=index + 2, x=x, y=y, template=os.path.relpath(path, scratch)))
    width, height = 16, 6 * ((len(templates) + 3) // 4) + 1
    fixture = scratch / "拖入模板.tmj"
    reference = build.HERE / "extensions/mechanism_tileset.tmj"
    build.write(fixture, dict(type="map", orientation="orthogonal", infinite=False, nextlayerid=4,
        nextobjectid=len(objects)+1, tilewidth=16, tileheight=16, width=width, height=height,
        properties=[build.prop(key, value) for key, value in dict(id="mechanisms", act=1,
                    shader_id=1, bgm_track="act1_mouth", mirror_y=-1).items()],
        tilesets=[dict(firstgid=1, source=os.path.relpath(build.HERE / "tilesets/墙面2x2材质.tsj", scratch))],
        layers=[dict(id=i+1, type="tilelayer", name=name, visible=True, opacity=1,
                     width=width, height=height, data=[0]*(width*height))
                for i, name in enumerate(("地形墙体", "流体与风道"))] +
                [dict(id=3, type="objectgroup", name="机关与实体", visible=True, opacity=1, objects=objects)]))
    saved = scratch / "拖入模板_保存.tmj"
    run([tiled, "--new-instance", "--export-map", fixture, saved])
    stamps = scratch / "机关画布.png"
    run([rasterizer, "--no-smoothing", "--hide-object", "起点", saved, stamps])
    rendered = rgba(stamps)
    for tile, image, x, y in templates:
        top = y + sheet["tileoffset"]["y"] - image.height
        actual = rendered.crop((x, top, x + image.width, top + image.height))
        background = Image.new("RGBA", image.size, (25, 28, 35, 255))
        diff = ImageChops.difference(Image.alpha_composite(background, image).convert("RGB"),
                                     Image.alpha_composite(background, actual).convert("RGB"))
        require(max(high for _, high in diff.getextrema()) <= 1, tile["image"] + "落到画布后的像素或对齐不同")

    formal = build.HERE / "正式关卡"
    source_world = formal / "正式大世界.world"
    world = build.read(source_world)
    updated = scratch / "机关更新.world"
    count = 0
    for entry in world["maps"]:
        original = formal / entry["fileName"]
        # Count stamps on the common sheet, including reused art (e.g. the
        # wind urchin). Separate decor templates keep their own tilesets.
        doc = build.read(original)
        bindings = map_bindings(original, doc)
        supported = sum(resolve_object(original, obj, bindings)[2] is not None
                        for obj, _, _ in mechanisms.room_objects(original, doc))
        if not supported:
            entry["fileName"] = os.path.relpath(original, scratch)
            continue
        output = scratch / original.name
        log = run([tiled, "--new-instance", "--evaluate", build.HERE / "verify_tiled_mechanisms.mjs",
                   original, output, str(supported), reference])
        require("TILED_MECHANISM_CANVAS_PASS" in log, log or f"{original.stem} 更新机关失败")
        entry["fileName"] = output.name
        count += supported
    build.write(updated, world)
    template_world = scratch / "机关模板.world"
    build.write(template_world, dict(maps=[
        dict(fileName=saved.name, x=0, y=0, width=width * 16, height=height * 16)]))
    expected = []
    for tile, image, x, y in templates:
        body = body_geometry(dict(x=x, y=y, width=image.width, height=image.height, gid=1), tile)
        expected.append(dict(x=body["x"] + body["width"] * 0.5, y=body["y"] + body["height"] * 0.5,
                             w=body["width"], h=body["height"]))
    spec = scratch / "expected.json"
    build.write(spec, expected)
    probe = scratch / "verify_mechanisms.gd"
    probe.write_text('''extends SceneTree
const Loader := preload("res://scripts/ldtk_world_loader.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var original := Loader.parse_world_from_path(args[0])
	var updated := Loader.parse_world_from_path(args[1])
	var fixtures := Loader.parse_world_from_path(args[2])
	var expected: Array = JSON.parse_string(FileAccess.get_file_as_string(args[3]))
	if original.is_empty() or updated.is_empty() or fixtures.is_empty():
		push_error("机关验收房间读取失败")
		quit(1)
		return
	for id in original:
		if entities(original[id]) != entities(updated[id]):
			push_error("更新贴图后的位置、碰撞尺寸或属性发生变化 " + id)
			quit(1)
			return
	var samples := entities(fixtures.mechanisms, false)
	for i in expected.size():
		var sample: Dictionary = samples[i + 1]
		if sample.px != [expected[i].x, expected[i].y] or sample.width != expected[i].w or sample.height != expected[i].h:
			push_error("模板落点或触发区不一致 " + sample.__identifier)
			quit(1)
			return
	print("TILED_MECHANISM_RUNTIME_PASS")
	quit()

func entities(room: Dictionary, normalize := true) -> Array:
	for layer: Dictionary in room.layerInstances:
		if layer.__identifier == "Entities":
			for entity: Dictionary in layer.entityInstances:
				# Tiled rounds fractional image sizes when saving JSON. Compare
				# geometry at 1e-8 px and keep all other fields exact.
				if normalize:
					for key in ["width", "height"]:
						entity[key] = roundi(entity[key] * 1e8)
					entity.px = [roundi(entity.px[0] * 1e8), roundi(entity.px[1] * 1e8)]
				entity.fieldInstances.sort_custom(func(a, b): return a.__identifier < b.__identifier)
			return layer.entityInstances
	return []
''', encoding="utf-8")
    log = run([godot, "--headless", "--path", ENGINE, "--script", probe, "--", source_world, updated,
               template_world, spec])
    require("TILED_MECHANISM_RUNTIME_PASS" in log, log or "Godot 未通过机关落点验收")
    return len(templates), count


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, help="Godot 4.4.1 可执行文件")
    mac_bundle = Path("/Applications/Tiled.app/Contents/MacOS")
    parser.add_argument("--tiled", default=str(mac_bundle/"Tiled") if (mac_bundle/"Tiled").is_file() else shutil.which("tiled"))
    parser.add_argument("--rasterizer", default=shutil.which("tmxrasterizer"))
    args = parser.parse_args()
    require(bool(args.tiled), "找不到 Tiled，请指定 --tiled")
    rasterizer = args.rasterizer or next((path for path in (Path(args.tiled).with_name("tmxrasterizer"),
                                                          mac_bundle/"tmxrasterizer") if path.is_file()), None)
    require(bool(rasterizer), "找不到 tmxrasterizer，请指定 --rasterizer")
    common = [args.godot, "--audio-driver", "Dummy", "--path", ENGINE, "--script"]
    with tempfile.TemporaryDirectory(prefix="whale-preview-qa-") as temp:
        scratch = Path(temp).resolve()
        palette = scratch / "palette"
        log = run([*common, "res://scripts/export_tiled_palette.gd", "--",
                   build.HERE / "tilesets/墙面2x2材质.tsj", palette])
        require("TILED_GODOT_PALETTE_PASS" in log, "Godot 色板导出失败")
        for label in build.PREVIEW_ATLAS:
            match_image(rgba(palette/label), rgba(build.HERE/"assets"/label), label+"应同步为 Godot 导出的像素")
        print("图集：墙面、流体色板与 Godot 导出一致")
        regenerated = mechanisms.build(args.godot, scratch)
        require(regenerated == build.read(mechanisms.SHEET)["tiles"], "重新导出的机关图集编号或锚点不同")
        for tile in regenerated:
            source = (mechanisms.SHEET.parent / tile["image"]).resolve()
            match_mechanism_image(rgba(source), rgba(scratch / source.relative_to(build.HERE)),
                        source.name+"应同步为 Godot 导出的像素")
        template_count, object_count = check_mechanisms(args.tiled, rasterizer, args.godot, scratch)
        print(f"原房间画布：{template_count} 个模板的贴图与落点一致，{object_count} 个已有机关的游戏数据一致")
        preview = scratch / "rendered"
        log = run([*common, "res://scripts/capture_formal_gallery.gd", "--", "--tiled", "1", "--out", preview])
        require("GALLERY_CAPTURE_PASS" in log, "Godot 房间预览失败")
        print("地形集：%d 支笔刷的代表图与实际落笔一致" % check_brushes(args.tiled, rasterizer, preview, scratch))
        rooms, objects = check_canvas(rasterizer, preview, scratch)
        print(f"画布与 Godot：{rooms} 个房间逐像素匹配，Tiled 加载了 {objects} 个对象参考切片")
        print("TILED_PREVIEW_VALIDATION_PASS")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(f"实机预览验收失败：{error}")
