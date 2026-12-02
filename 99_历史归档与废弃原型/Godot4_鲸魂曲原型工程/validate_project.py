#!/usr/bin/env python3
"""Validate the portable source tree. Optionally import and run physics in Godot 4.4.1."""
import argparse
import base64
import csv
import hashlib
import json
import os
import tempfile
import re
import shutil
import struct
import subprocess
import sys
import wave
import zlib
from pathlib import Path
from functools import lru_cache

ROOT = Path(__file__).resolve().parent
ACTS = ("act1_mouth", "act2_stomach", "act3_lung", "act4_heart", "act5_brain", "act6_requiem")
ROOMS = ("room_01_mouth_teeth", "room_02_stomach_acid_cliff", "room_03_lung_wind_dive",
         "room_04_heart_anchor_vault", "room_05_brain_mirror", "room_06_requiem_chase")
SHEETS = {"hippo_base_sheet": 32, "hippo_puffer_sheet": 48,
          "shrimp_claw_vfx_sheet": 48, "octopus_hat_cling_sheet": 32}
LOCALES = ["en", "zh_CN", "ja", "ko", "es", "fr", "de", "pt_BR"]
COPY = "assets/data/03_海外提交英文与中英双语UI文案包.json"


def require(ok, reason):
    if not ok:
        raise ValueError(str(reason))


@lru_cache(maxsize=None)
def entries(folder):
    return {entry.name for entry in folder.iterdir()}


def resource(name):
    path = ROOT / name
    require(path.resolve().is_relative_to(ROOT), f"External resource: {name}")
    require(path.is_file(), f"Missing resource: {name}")
    folder = ROOT
    for part in path.relative_to(ROOT).parts:
        require(part in entries(folder), f"Resource path case mismatch: {name}")
        folder = folder / part
    return path


def document(name):
    return json.loads(resource(name).read_text(encoding="utf-8"))


def read_png(path):
    data = path.read_bytes()
    require(data[:8] == b"\x89PNG\r\n\x1a\n", path)
    at, compressed = 8, bytearray()
    width = height = 0
    while at < len(data):
        length, tag = struct.unpack_from(">I4s", data, at)
        block = data[at + 8:at + 8 + length]
        crc, = struct.unpack_from(">I", data, at + 8 + length)
        require(zlib.crc32(tag + block) == crc, f"Bad PNG CRC: {path}")
        at += length + 12
        if tag == b"IHDR":
            width, height, bits, mode, comp, filt, interlace = struct.unpack(">IIBBBBB", block)
            require((bits, comp, filt, interlace) == (8, 0, 0, 0), path)
            require(mode == 6 or (mode == 2 and (path.parent.name == "reference" or
                                          path == ROOT / "assets/data/achievement_icons.png")), path)
        elif tag == b"IDAT":
            compressed.extend(block)
        elif tag == b"IEND":
            require(at == len(data), path)
            break
    require(tag == b"IEND" and width > 0 and height > 0, path)
    raw = zlib.decompress(compressed)
    stride = width * (4 if mode == 6 else 3) + 1
    require(len(raw) == stride * height and max(raw[::stride]) <= 4, path)
    return width, height


def inspect_resource_file(path):
    content = path.read_text(encoding="utf-8")
    for name in re.findall(r'res://([^"\s]+)', content):
        resource(name)
    if path.suffix == ".gd":
        for name in re.findall(r'preload\("([^"]+)"\)', content):
            if not name.startswith("res://"):
                resource(path.parent.relative_to(ROOT) / name)
    if path.suffix not in {".tscn", ".tres"}:
        return
    for name in re.findall(r'\[ext_resource [^\]]*?path="([^"]+)"', content):
        require(name.startswith("res://"), f"Unresolved path in {path}: {name}")
    for kind, decl in [("Ext", "ext"), ("Sub", "sub")]:
        defs = re.findall(r'\[' + decl + r'_resource [^\]]+ id="([^"]+)"\]', content)
        uses = re.findall(kind + r'Resource\("([^"]+)"\)', content)
        require(len(set(defs)) == len(defs) and set(uses) <= set(defs), f"Resource IDs: {path}")
    nodes = set()
    for line in re.findall(r'^\[node [^\n]+', content, re.M):
        name = re.search(r'name="([^"]+)"', line)[1]
        parent = re.search(r'parent="([^"]+)"', line)
        if parent:
            require(parent[1] in nodes, f"Missing parent: {path}/{parent[1]}")
        node = "." if not parent else (name if parent[1] == "." else parent[1] + "/" + name)
        require(node not in nodes, f"Duplicate scene node {path}/{node}")
        nodes.add(node)


def verify_audio():
    catalog = document("assets/audio/audio_manifest.json")
    base = Path("assets/audio")
    resource(base / catalog["integration_guide"])
    indexed = set()
    for clip in catalog["assets"]:
        path = resource(base / clip["path"])
        require(path not in indexed, path)
        indexed.add(path)
        require(hashlib.sha256(path.read_bytes()).hexdigest() == clip["sha256"], f"WAV hash: {path}")
        with wave.open(str(path), "rb") as stream:
            require((stream.getnchannels(), stream.getsampwidth(), stream.getframerate(), stream.getnframes())
                    == (clip["channels"], 2, 44100, clip["frames"]), f"WAV format: {path}")
        expected = {"start_frame": 0, "end_frame_exclusive": clip["frames"]}
        require(clip["loop"] == (expected if path.parent.name == "bgm" else None), f"Loop: {path}")
    require(indexed == set((ROOT / base).rglob("*.wav")), "Manifest/file mismatch")
    require(sum(path.parent.name == "bgm" for path in indexed) == 6 and len(indexed) == 38, "Audio count")
    scripts = "\n".join(p.read_text() for p in (ROOT / "scripts").glob("*.gd"))
    for path in indexed:
        if path.parent.name == "sfx":
            require(f'"{path.stem}"' in scripts, f"Unbound SFX: {path.stem}")


def verify_art(dimensions):
    frame_count = 0
    for sheet, cell in SHEETS.items():
        base = Path("assets/sprites")
        data = document(base / (sheet + ".json"))
        size = dimensions[resource(base / data["image"])]
        require(list(size) == data["size"] and data["cell_size"] == [cell, cell], sheet)
        tres = resource(base / (sheet + ".tres")).read_text()
        for anim, info in data["animations"].items():
            require(f'&"{anim}"' in tres, f"Missing animation: {anim}")
            for frame in info["frames"]:
                x, y, w, h = frame["rect"]
                require(0 <= x <= size[0]-w and 0 <= y <= size[1]-h, sheet)
                require(f"Rect2i({x}, {y}, {w}, {h})" in tres, f"{sheet}/{anim} {frame}")
                frame_count += 1
    require(frame_count == 52, f"Core animation frames: {frame_count}")
    for act in ACTS:
        folder = Path("assets/environment/parallax") / act
        scene = resource(folder / "parallax.tscn").read_text()
        for layer in ("far", "mid", "near"):
            require(dimensions[resource(folder / f"bg_{layer}.png")] == (320, 180), act)
        require(scene.count('type="Parallax2D"') >= 3 and scene.count("repeat_size = Vector2(320, 0)") >= 3, act)
    props = document("assets/environment/props/props_sheet.json")
    atlas = resource(Path("assets/environment/props") / props["image"])
    require(tuple(props["size"]) == dimensions[atlas], "Prop atlas dimensions")
    for item in props["sprites"].values():
        for frame in item["frames"]:
            x, y, w, h = frame["rect"]
            require(0 <= x <= props["size"][0]-w and 0 <= y <= props["size"][1]-h, frame)


def valid_rect(rect, size):
    x, y, w, h = rect
    return 0 < w <= size[0] and 0 < h <= size[1] and 0 <= x <= size[0]-w and 0 <= y <= size[1]-h


def verify_integrated_art(dimensions):
    npc = Path("assets/npc")
    spirits = npc / "spirits_and_skeletons"
    boss = npc / "whale_ghost_boss"
    specs = [spirits / (animal + "_spirit.json") for animal in ("shrimp", "puffer", "octopus")]
    specs += [boss / "whale_ghost_head.json", boss / "whale_ghost_body.json",
              npc / "ambient_creatures/ambient_creatures.json",
              Path("assets/vfx/vfx_combat_impact.json"), Path("assets/vfx/vfx_world_magic.json")]
    counts = [0, 0]
    for spec in specs:
        data = document(spec)
        image = resource(spec.parent / data["image"])
        size = dimensions[image]
        require(tuple(data["size"]) == size, spec)
        animations = data["animations"]
        for name, animation in animations.items():
            for frame in animation["frames"]:
                require(valid_rect(frame["rect"], size), (spec, name))
                counts[int(spec.parent.name == "vfx")] += 1
                if spec.stem == "whale_ghost_head":
                    require(valid_rect(frame["hurtbox_rect"], data["cell_size"]), (spec, name))
        if spec.stem == "whale_ghost_body":
            require(data["solid"] is False and data["contact_damage_hearts"] == 0
                    and data["hurtbox_rect"] is None, spec)
            continue
        tres = resource(spec.with_suffix(".tres")).read_text()
        require(f'path="res://{image.relative_to(ROOT)}"' in tres, spec)
        regions = {key: list(map(int, coords.split(","))) for key, coords in re.findall(
            r'\[sub_resource type="AtlasTexture" id="([^"]+)"\][^\[]*?region = Rect2\(([^)]+)\)', tres)}
        payload = tres.split("animations = ", 1)[1].replace('&"', '"')
        payload = re.sub(r'SubResource\(("[^"]+")\)', r'\1', payload)
        parsed = json.loads(payload)
        require([item["name"] for item in parsed] == list(animations), spec)
        for item in parsed:
            info = animations[item["name"]]
            require(item["speed"] == info["fps"] and item["loop"] == info["loop"], spec)
            require([(regions[f["texture"]], f["duration"]) for f in item["frames"]] ==
                    [(f["rect"], f.get("duration", 1)) for f in info["frames"]], spec)
    require(counts == [104, 68], counts)
    ui = Path("assets/ui")
    for filename, collection in [("hud_icons", "groups"), ("keycaps", "keys"), ("ui_panels", "styles")]:
        data = document(ui / (filename + ".json"))
        size = dimensions[resource(ui / data["image"])]
        require(tuple(data["size"]) == size, filename)
        for name, item in data[collection].items():
            if "copy_key" in item:
                require(item["copy_key"] in document(COPY)["strings"], item["copy_key"])
            frames = item.get("frames", {"style": item})
            for frame in frames.values():
                require(valid_rect(frame["rect"], size), (filename, name))
            if collection == "styles":
                theme = resource(ui / "whale_ui_theme.tres").read_text()
                block = theme.split(f'id="{name}"]', 1)[1].split("[", 1)[0]
                require("region_rect = Rect2(" + ", ".join(map(str, item["rect"])) + ")" in block, name)
                for side, margin in item["patch_margin"].items():
                    require(f"texture_margin_{side} = {margin}.0" in block, name)
                for binding in item["theme_items"]:
                    require(f'{binding} = SubResource("{name}")' in theme, binding)
    require(dimensions[resource(ui / "whale_requiem_title_logo.png")] == (320,96), "Title logo")
    roar_events = document(boss / "whale_ghost_head.json")["animations"]["roar_telegraph"]["frames"][0]["events"]
    require(roar_events == [{"type": "audio", "file": "res://assets/audio/sfx/whale_ghost_roar.wav"}], "Roar event")
    for ref in ["00_NPC与Boss动画总览检视图.png", "00_VFX与UI资产总览检视图.png",
                "mouth_stage.png", "overview_lettering.json"]:
        resource(Path("assets/reference") / ref)


def verify_tiles():
    data = resource("assets/environment/tilesets/wall_2x2_tileset.tres").read_text()
    wall, fluid = data.split('[sub_resource type="TileSetAtlasSource" id="Fluid"]')
    names = ["Hard Bone", "Soft Flesh", "Slick Hard", "Mucus Soft"]
    atlas = {}
    for source, section in enumerate((wall, fluid)):
        for x, y, name in re.findall(r'(?m)^(\d+):(\d+)/0/custom_data_2 = "([^"]+)"', section):
            x, y = int(x), int(y)
            atlas[source, x, y] = name
            if source == 0:
                m = int(x >= 10) + 2 * int(y >= 5)
                require(name == names[m], name)
                prefix = f"{x}:{y}/0/"
                for idx, expected in enumerate((m in (0, 2), m in (0, 1))):
                    active = f"{prefix}custom_data_{idx} = true" in section.splitlines()
                    require(active == expected, f"Tile material flags: {name} {x}:{y}")
                require(prefix + f"physics_layer_{m}/polygon_0/points" in section, name)
    require(len(atlas) == 204, "Wall and fluid atlas cell count")
    for n, room in enumerate(ROOMS, 1):
        scene = resource(f"scenes/rooms/{room}.tscn").read_text()
        layers = {}
        for block in re.split(r"(?m)(?=^\[node )", scene):
            header = re.match(r'^\[node name="([^"]+)" type="TileMapLayer"', block)
            if not header:
                continue
            name = header[1]
            packed = re.search(r'tile_map_data = PackedByteArray\("([^"]+)"\)', block)
            require(packed, name)
            raw = base64.b64decode(packed[1], validate=True)
            require(raw[:2] == b"\0\0" and len(raw) % 12 == 2, name)
            cells = {}
            for x, y, src, ax, ay, alt in struct.iter_unpack("<hhHHHH", raw[2:]):
                require((x, y) not in cells and alt == 0, name)
                cells[x, y] = atlas[src, ax, ay]
            layers[name] = cells
        require(bool(layers["Terrain"]), room)
        require(f"number = {n}\n" in scene and f"/{ACTS[n-1]}/parallax.tscn" in scene, room)
        require("ambient_creatures.tres" in scene and 'name="Exit"' in scene, room)
        if n == 2:
            require(set(names) <= set(layers["Terrain"].values()), "Missing playable material")
        if n == 5:
            require(layers["HiddenBone"] == layers["ReflectedBone"] and
                    set(layers["HiddenBone"].values()) == {"Hard Bone"}, "Mirror geometry mismatch")


def translation_table(filename):
    path = resource("assets/data/" + filename)
    require('importer="keep"' in resource(str(path.relative_to(ROOT)) + ".import").read_text(),
            f"Raw CSV required at runtime: {filename}")
    with path.open(encoding="utf-8", newline="") as handle:
        rows = csv.reader(handle, strict=True)
        require(next(rows) == ["keys", *LOCALES], f"Locale order: {filename}")
        table = {}
        for row in rows:
            require(len(row) == 9 and all(value.strip() for value in row), (filename, row))
            key, *values = row
            require(key not in table, f"Duplicate translation: {key}")
            tokens = [sorted(re.findall(r"{(\w+)}", value)) for value in values]
            require(all(t == tokens[0] for t in tokens), f"Placeholder drift: {key}")
            table[key] = dict(zip(LOCALES, values))
    return table


def verify_gold(project, dimensions, legacy):
    translations = translation_table("whale_requiem_translations.csv")
    require(len(translations) == 141 and legacy.keys() <= translations.keys(), "141-key localization coverage")
    require(translations["ui.start"]["en"] == "New Game" and translations["ui.start"]["zh_CN"] == "新游戏",
            "First language toggle")
    extra = translation_table("gold_ui.csv")
    require(not extra.keys() & translations.keys(), "Overlapping catalogs")
    table = {**translations, **extra}
    ui = resource("scripts/interface.gd").read_text()
    require(json.loads(re.search(r"const LOCALES := (\[.*?\])", ui)[1]) == LOCALES, "Runtime locale order")
    for script in (ROOT / "scripts").rglob("*.gd"):
        for key in re.findall(r'"((?:slice|ui|act|mouth|stomach|heart|lung|altar|brain|return|ability|input|assist|run|pad)\.[\w.]+)"', script.read_text()):
            require(key in table, f"Missing UI key in {script.name}: {key}")
    switches = json.loads(re.search(r"const SWITCHES := (\[.*?\])", resource("scripts/addon/assist_options.gd").read_text())[1])
    for key in switches + ["flash_reduction", "hitstop_reduction", "speed"]:
        require("assist." + key in extra, key)
    for name, file in [("WRInput", "input_profile_manager"), ("AccessibilityManager", "accessibility_manager"),
                       ("WRRun", "achievement_and_speedrun")]:
        require(f'{name}="*res://scripts/addon/{file}.gd"' in project, f"Autoload {name}")
    catalog = document("assets/data/steam_achievements_16.json")
    atlas = dimensions[resource(Path("assets/data") / catalog["icon_atlas"])]
    items = catalog["achievements"]
    ids = {item["api_name"] for item in items}
    ledger = resource("scripts/addon/achievement_and_speedrun.gd").read_text()
    expected = {f"WR_ACT_{i:02d}" for i in range(1, 7)} | set(re.findall(r'"(WR_[A-Z]+)"', ledger))
    require(len(items) == 16 and ids == expected, "Achievement catalog and runtime IDs")
    require(len({tuple(item["icon_rect"]) for item in items}) == 16, "Unique icons")
    for item in items:
        require(all(item["name"].get(code) for code in LOCALES) and valid_rect(item["icon_rect"], atlas), item)
        if item["api_name"].startswith("WR_ACT_"):
            require(item["condition"] == "act_end:A" + item["api_name"][-2:], item)
    assist = resource("scripts/addon/accessibility_manager.gd").read_text()
    for cue in ["shrimp_shoot_hard", "shrimp_shoot_soft_muffled", "shrimp_break_rock", "octo_slip_mucus",
                "octo_k17_heavy_yank", "whale_ghost_roar", "hippo_eat_orange", "altar_save_chime"]:
        resource(f"assets/audio/sfx/{cue}.wav")
        require(re.search(rf'"{cue}": \["[^"]+", "[^"]+"\]', assist), f"Missing bilingual sound cue: {cue}")
    export = resource("export_presets.cfg").read_text()
    for setting in ('platform="Linux"', 'architecture="x86_64"', '*.csv', '*.json'):
        require(setting in export, f"Deck export: {setting}")
    require('theme/custom_font="res://assets/fonts/whale_ui_font.tres"' in project, "Bundled UI font")
    font = resource("assets/fonts/whale_ui_font.tres").read_text()
    require("RequiemFallback.ttf" in font and "fallbacks = Array[Font]" in font, "CJK font fallback")
    shader = resource("scripts/addon/colorblind_pattern_overlay.gdshader").read_text()
    require("uniform int material_kind" in shader and "uniform float strength" in shader, "Pattern uniforms")


def verify_platinum():
    library = ROOT.parent / "Godot4_像素着色器与氛围特效库/shaders"
    originals = sorted(library.glob("*.gdshader"))
    copies = sorted((ROOT / "assets/shaders").glob("*.gdshader"))
    require(len(originals) == len(copies) == 8, "Expected eight shader sources and eight copies")
    for i, (src, dst) in enumerate(zip(originals, copies), 1):
        require(src.name.startswith(f"{i:02}_") and src.name == dst.name and
                src.read_bytes() == dst.read_bytes(), f"Shader copy differs: {dst.name}")
    for i, room in enumerate(ROOMS, 1):
        scene = resource(f"scenes/rooms/{room}.tscn").read_text()
        require(f'path="res://assets/shaders/{copies[i-1].name}" id="atmosphere"' in scene, room)
        if i == 6:
            require(re.search(r'\[node name="WhaleGhost"[^\[]+spectral_shader = ExtResource\("atmosphere"\)', scene), room)
        else:
            name = {1:"Caustics", 2:"AcidSurface", 3:"WindStream", 4:"HeartPulse", 5:"Reflection"}[i]
            require('shader = ExtResource("atmosphere")' in scene and
                    re.search(rf'\[node name="{name}"[^\[]+material = SubResource\("Atmosphere"\)', scene), room)
    for file, index in [("player", 7), ("prop", 7), ("coast", 8)]:
        require(str(copies[index-1].relative_to(ROOT)) in resource(f"scripts/{file}.gd").read_text(), file)
    resource("scripts/telemetry_logger.gd")


def verify():
    project = resource("project.godot").read_text()
    for setting in ('run/main_scene="res://scenes/main.tscn"', 'viewport_width=320', 'viewport_height=180',
                    'window_width_override=1280', 'window_height_override=720', 'scale_mode="integer"',
                    'default_texture_filter=0', 'physics_ticks_per_second=60'):
        require(setting in project, setting)
    files = [p for p in ROOT.rglob("*") if p.is_file() and
             not any(part.startswith(".") for part in p.relative_to(ROOT).parts)]
    for path in files:
        require(not path.is_symlink(), f"External link: {path}")
        if path.suffix in {".gd", ".tscn", ".tres", ".gdshader", ".godot", ".json"}:
            inspect_resource_file(path)
        if path.suffix == ".json":
            json.loads(path.read_text(encoding="utf-8"))
    dimensions = {path: read_png(path) for path in files if path.suffix == ".png"}
    verify_art(dimensions)
    verify_audio()
    verify_integrated_art(dimensions)
    verify_tiles()
    copy = document(COPY)
    require(copy["default_locale"] == "en", "Default language")
    main = resource("scripts/main.gd").read_text()
    require(re.findall(r'res://scenes/rooms/(\w+)\.tscn', main) == list(ROOMS), "Route order")
    tracks = sorted(p.stem for p in (ROOT / "assets/audio/bgm").glob("*.wav"))
    require(re.findall(r'"(\d{2}_\w+)"', main) == tracks, "Music order")
    require(len(list((ROOT / "scenes/rooms").glob("*.tscn"))) == 6, "Room count")
    for i in range(1,7):
        for prefix in ("slice.act", "slice.room"):
            require(prefix + str(i) in copy["strings"], (prefix, i))
    for entry in copy["strings"].values():
        require(set(re.findall(r"{(\w+)}", entry["en"])) ==
                set(re.findall(r"{(\w+)}", entry["zh_CN"])), entry)
        require(all(entry.get(lang) for lang in ("en", "zh_CN")), entry)
    verify_gold(project, dimensions, copy["strings"])
    cfg = document("assets/data/physics_calibrated.json")
    require(cfg["tile_px"] == 16 and cfg["simulation_hz"] == 60 and cfg["shrimp"]["hitstop_frames"] == 2, cfg)
    resource("assets/data/02_Godot4_玩家控制器与2x2材质原型.gd")
    resource("tests/verify_vertical_slice.gd")
    verify_platinum()
    print("STATIC_PLATINUM_PASS | 8 byte-identical shaders | six room bindings | local telemetry", flush=True)
    print(f"STATIC_SIX_ACT_PASS | {len(dimensions)} PNG | 52 player + 104 NPC/Boss + 68 VFX frames | 38 verified WAV | "
          "204 atlas cells | 6 rooms + 6 BGM | EN + zh_CN", flush=True)
    print("STATIC_SLICE_PASS", flush=True)
    print("STATIC_GOLD_EDITION_PASS | 141 keys × 8 locales | 16 achievements | 8 bilingual sound cues", flush=True)


def run_engine(binary):
    binary = shutil.which(binary) or str(Path(binary).expanduser().resolve())
    cold = not (ROOT / ".godot/imported").is_dir()
    outputs = ROOT / ".godot/platinum"
    outputs.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="run-", dir=outputs))
    print(f"Validation output: {work}", flush=True)
    log = work / "six-act.jsonl"
    env = dict(os.environ, TMPDIR=str(work), XDG_DATA_HOME=str(work), XDG_CACHE_HOME=str(work),
               XDG_CONFIG_HOME=str(work), PYTHONDONTWRITEBYTECODE="1")
    # macOS also resolves its Library paths relative to the child's home.
    env["HOME"] = str(work)
    env["CFFIXED_USER_HOME"] = str(work)
    base = [binary, "--headless", "--path", str(ROOT), "--log-file", str(work / "godot.log")]
    def launch(args):
        proc = subprocess.run(base + args, cwd=ROOT, env=env, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True, errors="replace", timeout=180)
        # Publish platinum only after process shutdown and the real analyzer.
        print(proc.stdout.replace("GODOT_PLATINUM_PASS", "[engine assertions passed]"), end="")
        if proc.returncode in (-6, 134):
            raise RuntimeError("Godot stopped with SIGABRT. On sandboxed macOS run --godot on the host.")
        require(proc.returncode == 0, f"Godot exited {proc.returncode}: {args}")
        return proc.stdout

    if cold:
        launch(["--import"])
    for args in (["--import"], ["--script", "res://tests/verify_vertical_slice.gd",
                                "--", "--telemetry-path=" + str(log)]):
        output = launch(args)
        require(not re.search(r"(?:SCRIPT ERROR|ERROR):", output), args)
        require(not re.search(r"leaked|resources still in use|orphan.*RID", output, re.I),
                "Godot reported a resource leak")
    markers = {"GODOT_SIX_ACT_PASS", "GODOT_SLICE_PASS", "GODOT_GOLD_EDITION_PASS", "GODOT_PLATINUM_PASS"}
    require(markers <= set(output.splitlines()), "Missing engine pass markers")
    kit = ROOT.parent / "出海宣发与Playtest套件"
    # The official CLI calls telemetry_io.read_log (Draft 7 + ordered session checks)
    # before generating a diagnosis. -B prevents writes in the external kit.
    report = work / "diagnosis.md"
    analyzer = kit / "04_Playtest_Log_and_30Room_Pacing_Analyzer.py"
    command = [sys.executable, "-B", str(analyzer), "--analyze-telemetry", str(log), "--output", str(report)]
    analysis = subprocess.run(command, cwd=work, env=env, capture_output=True, text=True, timeout=60)
    require(analysis.returncode == 0 and report.is_file() and report.stat().st_size, analysis.stderr or "Missing diagnosis")
    rows = [json.loads(line) for line in log.read_text().splitlines()]
    solved = {(row["room"], row["data"]["rule"]) for row in rows if row["event"] == "rule_solved"}
    require({("G04", "K17"), ("G05", "K13"), ("G06", "K17")} <= solved, "Missing resolved rule")
    require({"acid","spike","head","altar","orange"} <=
            {row["data"]["cause"] for row in rows if row["event"] == "health"}, "Missing resolved health")
    require(any(row["event"] == "reset" for row in rows), "Missing manual reset")
    print(f"Validated {len(rows)} engine records: {log}\nAnalyzer report: {report}")
    print("GODOT_PLATINUM_PASS")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot", nargs="?", const="godot", metavar="EXECUTABLE")
    options = cli.parse_args()
    try:
        verify()
        if options.godot:
            run_engine(options.godot)
        else:
            print("Engine check optional: python3 validate_project.py --godot /path/to/Godot")
    except (OSError, csv.Error, ValueError, KeyError, struct.error, zlib.error, wave.Error,
            RuntimeError, subprocess.TimeoutExpired) as exc:
        sys.exit(f"Validation failed: {exc}")

