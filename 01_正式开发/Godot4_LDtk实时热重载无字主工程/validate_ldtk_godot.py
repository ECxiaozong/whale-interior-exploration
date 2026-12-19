#!/usr/bin/env python3
"""Validate an unpacked project using the Python standard library."""
import argparse
import configparser
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import wave

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent.parent
ASSETS = ROOT / "assets"
ART = REPO / "02_权威美术与音频资产"
# Godot asset directory -> authoritative PNG directory, preserving subdirectories.
PNG_PACKS = {
    "sprites": ART / "美术精灵动画帧包",
    "npc": ART / "NPC与Boss精灵动画帧包",
    "environment": ART / "场景瓦片与视差背景包",
    "vfx": ART / "特效粒子与UI像素资产包/vfx",
    "ui": ART / "特效粒子与UI像素资产包/ui",
}
SAMPLE = ASSETS / "levels/whale_requiem.ldtk"
FULL = REPO / "99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程/whale_requiem.ldtk"
TILED_ROOT = ROOT.parent / "Tiled_鲸魂曲大世界关卡工程"
FORMAL = TILED_ROOT / "正式关卡/正式大世界.world"
TILED = TILED_ROOT / "示例/01_14房精选示范大世界/14房精选示范大世界.world"
LAYERS = {
    "Terrain": "HardBone BrittleRock SoftFlesh Mucus OneWayBone ExitTeeth".split(),
    "Fluids": "Water Acid WindUp WindLeft WindRight MirrorWater".split(),
}
ENTITY_FIELDS = {
    "Spawn": "spawn_id", "ExitDoor": "target_room target_spawn direction", "Crate": "channel",
    "Plate": "channel linked_gate", "Gate": "channel requires_plates", "Salt": "channel",
    "AcidRaft": "channel range_px", "Orange": "orange_id", "Altar": "ability act",
    "Spike": "direction", "HeavyAnchor": "channel is_final", "Spirit": "animal is_mirror_reveal",
    "AbyssalEye": "radius_px", "WhaleGhostTrigger": "speed", "HoldoutGate": "animal",
    "MirrorBridge": "width_tiles", "PurpleCandle": "channel",
}
TILED_ENTITY_FIELDS = {**ENTITY_FIELDS, "AeroBubble": "", "DecorProp": "sprite", "LoosePlug": "", "SpecialOrange": "orange_id variant",
                       "ElectricJelly": "axis range_px speed", "AnglerLure": "stalk_px",
                       "GazeEye": "channel", "LurkingEye": "", "ShyGate": "", "EchoMimic": "",
                       "ToggleSwitch": "channel", "ToggleBlock": "channel phase",
                       "RollingUrchin": "", "Act5Downwind": "", "Act5WindUrchin": "", "DarkPocket": "", "Sunbeam": "", "DesignNote": "",
                      "KeyChest": "channel", "KeyDoor": "channel", "GlassWall": "", "PelicanBoss": "",
                      "ShrimpDropPlatform": "channel drop_px", "GlowSwarm": "",
                      "CounterweightAnchor": "channel", "CounterweightTray": "channel"}
LEVEL_FIELDS = {"act", "bgm_track", "shader_id", "mirror_y"}
TILED_ENTITY_FIELDS.update({
    "Act2Solid": "surface", "Act2AcidPool": "",
    "Act2Control": "channel phase", "Act2Platform": "channel range_px",
    "Act2AcidDrop": "channel", "Act2PhaseLever": "channel",
    "Act2PhaseBlock": "channel phase",
    "Act3FogBreath": "", "Act3PufferShrine": "", "Act3LungFan": "",
    "Act3WindJelly": "", "Act3SlowGate": "", "Act3Seesaw": "",
    "Act4Monolith": "stem_id", "Act4ChordNode": "channel role",
    "Act4EchoRelay": "channel role", "Act4OrganValve": "channel valve_index",
    "Act4PumpPad": "launch_dx launch_dy launch_tiles beat_stride beat_offset",
    "Act4PulseBell": "channel note_index order_index beat_stride beat_offset boost_dx boost_dy boost_tiles",
    "Act3MirrorV14": "", "Act3JellyBoss": "", "Act4Pulse": "channel score",
})

MARKERS = ("WORDLESS_HUD_PASS", "LDTK_HOT_RELOAD_PASS", "LDTK_EXTERNAL_HOT_RELOAD_PASS",
           "TILED_HOT_RELOAD_PASS", "TILED_TILE_OBJECT_COORDS_PASS",
           "SEAMLESS_DOORWAY_WALK_PASS", "VERTICAL_SHAFT_PASS", "GODOT_LDTK_WORDLESS_PASS")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except ValueError as exc:
        raise ValueError(f"{path}: {exc}") from exc


def check_project():
    cfg = configparser.ConfigParser(interpolation=None, strict=True)
    raw = (ROOT / "project.godot").read_text()
    parts = re.split(r"(?m)^\[([\w./-]+)\][ \t]*$", raw)
    sections = dict(zip(parts[1::2], parts[2::2]))
    settings = {
        "application": {"config/features": 'PackedStringArray("4.4", "GL Compatibility")',
                        "run/main_scene": '"res://scenes/main.tscn"'},
        "display": {f"window/{k}": v for k, v in {
            "size/viewport_width": "640", "size/viewport_height": "360",
            "size/window_width_override": "1280", "size/window_height_override": "720",
            "stretch/mode": '"canvas_items"', "stretch/aspect": '"keep"', "stretch/scale_mode": '"fractional"'
        }.items()},
        "physics": {"common/physics_ticks_per_second": "60"},
        "rendering": {"textures/canvas_textures/default_texture_filter": "0"},
    }
    # Godot 4.4.1 may omit built-in defaults and write [rendering] after [input].
    # The multi-line input events use Godot's Variant syntax, not INI syntax.
    cfg.read_string("\n".join(f"[{section}]\n{sections[section]}" for section in settings if section in sections))
    defaults = {
        ("display", "window/stretch/aspect"): '"keep"',
        ("display", "window/stretch/scale_mode"): '"fractional"',
        ("physics", "common/physics_ticks_per_second"): "60",
    }
    for section, values in settings.items():
        for key, value in values.items():
            actual = cfg.get(section, key, fallback=defaults.get((section, key)))
            require(actual == value, f"{section}/{key}: expected {value}, got {actual}")
    actions = dict(re.findall(r"^(\w+)=\{([^}]+)\}", sections["input"], re.M))
    keys = {"wr_left": [65, 4194319], "wr_right": [68, 4194321], "wr_up": [87, 4194320],
            "wr_down": [83, 4194322], "wr_jump": [32, 90], "wr_shoot": [74, 88],
            "wr_inflate": [70, 75, 67], "wr_cling": [4194325, 76, 86], "patterns": [4194334],
            "room_jump": [4194332], "reload_room": [4194333], "pause_game": [4194305]}
    require("wr_reset" not in actions, "不向玩家提供单键重置房间")
    for action, codes in keys.items():
        actual = set(map(int, re.findall(r'"physical_keycode":(\d+)', actions[action])))
        require(set(codes) <= actual, action)
    for action, button in {"wr_left": 13, "wr_right": 14, "wr_up": 11, "wr_down": 12,
                           "wr_jump": 0, "wr_inflate": 9, "wr_cling": 10, "pause_game": 6}.items():
        buttons = re.findall(r'Object\(InputEventJoypadButton,[^)]*?"button_index":(\d+)', actions[action])
        require(str(button) in buttons, action + " gamepad")
    require('"axis":5,"axis_value":1.0' in actions["wr_shoot"], "RT")
    for path in [ROOT / "project.godot", *ROOT.glob("**/*.gd"), *ROOT.glob("**/*.tscn"),
                 *ROOT.glob("**/*.gdshader"), *ROOT.glob("**/*.tres")]:
        if ".godot" in path.relative_to(ROOT).parts:
            continue
        source = path.read_text()
        for ref in re.findall(r"""res://([^"'\s)]*)""", source):
            if ref.startswith(".godot/ldtk_probe_"):
                continue  # Runtime-created writable test file.
            require((ROOT / ref).exists(), f"{path.name}: missing {ref}")
        if path.suffix in {".gd", ".tscn"} and "tests" not in path.parts:
            require(not re.search(r'\b(?:RichTextLabel|Label)\b', source), f"text node in {path}")
    for name in ("双击直接试玩_鲸魂曲无字版.command", "双击用Godot打开编辑.command"):
        require(os.access(ROOT / name, os.X_OK), f"not executable: {name}")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check_assets():
    original = REPO / "99_历史归档与废弃原型/Godot4_鲸魂曲原型工程"
    shader_lib = REPO / "02_权威美术与音频资产/Godot4_像素着色器与氛围特效库/shaders"
    hashes = read(ASSETS / "source_sha256.json")
    for name, expected in hashes.items():
        path = ROOT / name
        require(digest(path) == expected, f"damaged asset: {name}")
        if path.suffix.lower() in {".png", ".jpg", ".ttf"} or name == "assets/ui/OFL.txt":
            relative = path.relative_to(ASSETS)
            pack = PNG_PACKS.get(relative.parts[0])
            require(pack is not None and ".." not in relative.parts, f"unknown PNG source: {name}")
            master = pack.joinpath(*relative.parts[1:])
            require(master.resolve() == master and master.is_file(), f"missing or linked PNG source: {master}")
            require(digest(master) == expected, f"authoritative copy differs: {master}")
            continue
        master = original / name
        if path.suffix == ".gdshader":
            master = (original / "scripts/addon" if path.name.startswith("colorblind_") else shader_lib) / path.name
        if path.name == "physics_calibrated.json":
            master = REPO / "99_历史归档与废弃原型/技术验证_Godot与数值标定" / path.name
        if Path(name).is_relative_to("assets/audio"):
            audio_master = REPO / "02_权威美术与音频资产/音频与原声带包" / Path(name).relative_to("assets/audio")
            if audio_master.is_file():
                master = audio_master
        if not master.exists():
            for area, pack in (("assets/sprites", "02_权威美术与音频资产/美术精灵动画帧包"),
                               ("assets/environment", "02_权威美术与音频资产/场景瓦片与视差背景包"),
                               ("assets/audio", "02_权威美术与音频资产/音频与原声带包")):
                if Path(name).is_relative_to(area):
                    candidate = REPO / pack / Path(name).relative_to(area)
                    if candidate.is_file():
                        master = candidate
                    break
        if master.parent.exists():
            require(master.is_file() and digest(master) == expected, f"authoritative copy differs: {master}")
    for path in ASSETS.rglob("*"):
        require(not path.is_symlink(), f"symlink in assets: {path}")
        if path.suffix.lower() in {".png", ".jpg", ".ttf", ".tres", ".gdshader"}:
            require(path.relative_to(ROOT).as_posix() in hashes, f"untracked art: {path}")
    for folder in ("sprites", "npc", "vfx", "environment"):
        for src in (original / "assets" / folder).rglob("*"):
            if src.suffix in {".png", ".tres"}:
                require(src.relative_to(original).as_posix() in hashes, f"missing source asset: {src}")
    shaders = sorted((ASSETS / "shaders").glob("[0-9][0-9]_*.gdshader"))
    require([p.name[:2] for p in shaders] == [f"{i:02}" for i in range(1, 9)], "eight room shaders")
    for shader in shaders[5:7]:
        require(not re.search(r'\b\w+\s*\(\s*sampler2D\b', shader.read_text()), shader.name)
    audio = ASSETS / "audio"
    clips = read(audio / "audio_manifest.json")["assets"]
    names = {c["path"] for c in clips}
    bank = "heart/clam.wav"
    require(len(names) == len(clips) == 61 and bank not in names and
            names | {bank} == {p.relative_to(audio).as_posix() for p in audio.rglob("*.wav")}, "61 clips plus clam bank")
    with wave.open(str(audio / bank), "rb") as stream:
        require((stream.getnframes(), stream.getframerate(), stream.getnchannels(), stream.getsampwidth()) ==
                (99 * 22050, 22050, 2, 2), "clam PCM slots")
    require("compress/mode=0" in (audio / (bank + ".import")).read_text(), "clam bank must stay PCM")
    for clip in clips:
        path = audio / clip["path"]
        require(digest(path) == clip["sha256"], path.name)
        with wave.open(str(path), "rb") as stream:
            require((stream.getnframes(), stream.getframerate(), stream.getnchannels()) ==
                    (clip["frames"], clip["sample_rate_hz"], clip["channels"]), path.name)
    require(read(ASSETS / "data/physics_calibrated.json")["simulation_hz"] == 60, "calibration")
    print(f"Assets verified: {len(shaders)} room shaders, 61 clips + clam bank, {len(list(ASSETS.rglob('*.png')))} PNGs")


# Validation vocabulary used by the official LDtk 1.5.3 Draft 7 schema.
JSON_TYPES = {"array": (list,), "object": (dict,), "string": (str,), "null": (type(None),),
              "integer": (int,), "number": (int, float), "boolean": (bool,)}


def schema_check(value, node, schema, location):
    if "$ref" in node:
        target = schema
        for part in node["$ref"].split("/")[1:]:
            target = target[part]
        return schema_check(value, target, schema, location)
    if "oneOf" in node:
        matches = 0
        for variant in node["oneOf"]:
            try:
                schema_check(value, variant, schema, location)
                matches += 1
            except ValueError:
                pass
        require(matches == 1, f"{location}: oneOf")
    if "type" in node:
        kinds = node["type"]
        kinds = [kinds] if isinstance(kinds, str) else kinds
        require(any(type(value) in JSON_TYPES[k] for k in kinds), f"{location}: expected {kinds}")
    if "enum" in node:
        require(value in node["enum"], f"{location}: invalid enum")
    if isinstance(value, dict):
        props = node.get("properties", {})
        missing = set(node.get("required", [])) - value.keys()
        require(not missing, f"{location}: missing {missing}")
        if node.get("additionalProperties") is False:
            require(value.keys() <= props.keys(), f"{location}: unknown property")
        for key in value.keys() & props.keys():
            schema_check(value[key], props[key], schema, f"{location}.{key}")
    if isinstance(value, list) and "items" in node:
        for i, item in enumerate(value):
            schema_check(item, node["items"], schema, f"{location}[{i}]")


def check_visual_theme(settings, location):
    tier = settings.get("aero_tier", 1)
    require(type(settings.get("visual_theme", "")) is str and
            settings.get("visual_theme", "") in ("", "frutiger_aero", "pearl_inlay") and
            type(tier) is int and 1 <= tier <= 3, f"{location}: invalid visual theme or tier")


def check_mirror_entity(kind, fields, room):
    if kind == "ToggleSwitch":
        require(fields.get("lever_mode", "") in ("", "toggle", "unlock", "mirror_flip", "ceiling_plate"),
                f"{room}: invalid lever_mode")
    if kind == "MirrorBridge":
        for key, default in {"move_dx": 0.0, "move_dy": 0.0, "move_speed": 40.0}.items():
            value = fields.get(key, default)
            require(type(value) in (int, float) and math.isfinite(value) and
                    (key != "move_speed" or value > 0), f"{room}: invalid {key}")


def check_aero_bubble(fields, location):
    values = (fields.get("respawn_seconds", 2.2), fields.get("bounce_boost", 1.22))
    require(all(type(value) in (int, float) and math.isfinite(value) and value > 0
                for value in values), f"{location}: invalid AeroBubble fields")


def check_world(path, required_rooms=()):
    doc = read(path)
    schema_path = path.parent / "schema/JSON_SCHEMA.json"
    if path == SAMPLE and not schema_path.is_file():
        schema_path = FULL.parent / "schema/JSON_SCHEMA.json"
    schema = read(schema_path) if schema_path.is_file() else None
    if schema is not None:
        schema_check(doc, {"$ref": "#/LdtkJsonRoot"}, schema, str(path))
    require(isinstance(doc, dict) and type(doc.get("externalLevels", False)) is bool, str(path))
    require(doc["jsonVersion"] == "1.5.3" and doc["levels"], str(path))
    defs = doc["defs"]
    layers = {d["identifier"]: d for d in defs["layers"]}
    entities = {e["identifier"]: e for e in defs["entities"]}
    require(set(ENTITY_FIELDS) <= entities.keys(), "entity definitions")
    for kind, specification in ENTITY_FIELDS.items():
        require(set(specification.split()) <= {f["identifier"] for f in entities[kind]["fieldDefs"]}, kind)
    for name, materials in LAYERS.items():
        layer = layers[name]
        require(layer["gridSize"] == 16 and layer["type"] == "IntGrid", name)
        require({v["value"]: v["identifier"] for v in layer["intGridValues"]} ==
                dict(enumerate(materials, 1)), name + " material IDs")
    require({f["identifier"] for f in defs["levelFields"]} >= LEVEL_FIELDS, "level fields")
    for level in doc["levels"]:
        require(isinstance(level, dict), f"{path}: invalid level")
        rel = level.get("externalRelPath")
        if rel:
            require(isinstance(rel, str) and not Path(rel).is_absolute(), f"{path}: externalRelPath")
            external = read(path.parent / rel)
            # LDtk 1.5.3 can prepend its project header to a separately saved level.
            if isinstance(external, dict) and "__header__" in external:
                header = external.pop("__header__")
                require(isinstance(header, dict) and header.get("app") == "LDtk" and
                        header.get("appVersion") == doc["jsonVersion"], f"{rel}: invalid LDtk header")
            if schema is not None:
                schema_check(external, {"$ref": "#/otherTypes/Level"}, schema, rel)
            require(isinstance(external, dict) and isinstance(external.get("layerInstances"), list),
                    f"{rel}: missing layerInstances")
            if level.get("layerInstances") is None:
                level.update((key, external[key]) for key in ("layerInstances", "pxWid", "pxHei", "fieldInstances")
                             if key in external)
        require(isinstance(level.get("layerInstances"), list), f"{level.get('identifier')}: missing layers")
    by_id = {l["identifier"]: l for l in doc["levels"]}
    require(len(by_id) == len(doc["levels"]) and set(required_rooms) <= by_id.keys(), "room index")
    spawns, exits, refs, iids, entity_ids = {}, [], [], set(), {}
    for rid, level in by_id.items():
        spawns[rid] = set()
        f = {i["__identifier"]: i["__value"] for i in level["fieldInstances"]}
        require(LEVEL_FIELDS <= f.keys() and 1 <= f["shader_id"] <= 8 and
                type(f["act"]) is int and 0 <= f["act"] <= 6, f"{rid} metadata")
        check_visual_theme(f, rid)
        for flag in ("brain_mirror", "oasis", "heart_core"):
            require(type(f.get(flag, False)) is bool, f"{rid}: invalid {flag}")
        require(isinstance(f["bgm_track"], str) and type(f["mirror_y"]) is int, rid)
        for key in ("pxWid", "pxHei", "worldX", "worldY"):
            require(type(level[key]) is int, rid + "/" + key)
        require(level["pxWid"] > 0 and level["pxHei"] > 0, rid + " dimensions")
        names = set()
        for item in [level, *level["layerInstances"]]:
            require(item["iid"] and item["iid"] not in iids, rid + " duplicate iid")
            iids.add(item["iid"])
        for layer in level["layerInstances"]:
            name = layer["__identifier"]
            require(name not in names and layer["__gridSize"] == 16, rid + "/" + name)
            names.add(name)
            if name in LAYERS:
                cells = layer["intGridCsv"]
                require(layer["__type"] == "IntGrid" and len(cells) == layer["__cWid"] * layer["__cHei"]
                        and all(type(v) is int and 0 <= v <= 6 for v in cells), rid + "/" + name)
            elif name == "Entities":
                require(layer["__type"] == "Entities", rid + "/Entities")
                for e in layer["entityInstances"]:
                    kind = e["__identifier"]
                    require(kind in entities and e["iid"] not in iids, rid + "/" + kind)
                    iids.add(e["iid"])
                    entity_ids[e["iid"]] = (kind, level["iid"], layer["iid"])
                    require(e["defUid"] == entities[kind]["uid"] and len(e["px"]) == 2 and
                            all(type(n) is int for n in e["px"]), kind)
                    fields = {f["__identifier"]: f["__value"] for f in e["fieldInstances"]}
                    check_mirror_entity(kind, fields, rid)
                    if kind == "AeroBubble":
                        check_aero_bubble(fields, rid)
                    else:
                        require(set(ENTITY_FIELDS[kind].split()) <= fields.keys(), kind)
                    for field in e["fieldInstances"]:
                        spec = next(f for f in entities[kind]["fieldDefs"] if f["uid"] == field["defUid"])
                        require(field["__identifier"] == spec["identifier"] and field["__type"] == spec["__type"], kind)
                    if kind == "Spawn":
                        spawns[rid].add(fields["spawn_id"])
                    elif kind == "ExitDoor":
                        exits.append((fields["target_room"], fields["target_spawn"]))
                    elif kind == "Plate" and fields["linked_gate"]:
                        refs.append(fields["linked_gate"])
        require({"Terrain", "Fluids", "Entities"} <= names and spawns[rid], rid + " layers/spawn")
    for rid, spawn in exits:
        require(rid in spawns and spawn in spawns[rid], f"broken door to {rid}/{spawn}")
    for ref in refs:
        require(entity_ids.get(ref["entityIid"]) == ("Gate", ref["levelIid"], ref["layerIid"]), "broken plate link")
    print(f"LDtk 1.5.3 verified: {len(by_id)} rooms, {len(entity_ids)} entities — {path}")


def tiled_properties(obj):
    items = obj.get("properties", [])
    require(isinstance(items, list), "Tiled properties must be an array")
    values = {p["name"]: p["value"] for p in items}
    require(len(values) == len(items), "duplicate Tiled property")
    return values


def relative_source(owner, source):
    require(isinstance(source, str) and source and not Path(source).is_absolute(),
            f"{owner}: invalid relative path {source!r}")
    return (owner.parent / source).resolve()


def cached_json(cache, path):
    if path not in cache:
        doc = read(path)
        require(isinstance(doc, dict) and doc, f"{path}: expected a JSON object")
        cache[path] = doc
    return cache[path]


def tiled_object(instance, room_path, map_sets, cache):
    base, binding = {}, None
    ref = instance.get("template", "")
    if ref != "":
        path = relative_source(room_path, ref)
        template = cached_json(cache, path)
        base = template.get("object")
        require(isinstance(base, dict), f"{path}: missing template object")
        if "tileset" in template:
            tileset = template["tileset"]
            first = tileset["firstgid"]
            require(type(first) is int and first > 0, f"{path}: tileset firstgid")
            binding = first, cached_json(cache, relative_source(path, tileset["source"]))

    obj = {**base, **instance}
    if instance.get("class") and not instance.get("type"):
        obj["type"] = instance["class"]
    fields = {**tiled_properties(base), **tiled_properties(instance)}
    if "gid" in obj:
        gid = obj["gid"]
        require(type(gid) in (int, float) and 0 <= gid <= 0xffffffff and gid == int(gid),
                f"{room_path}: object {instance['id']} GID")
        gid = int(gid) & 0x0fffffff
        if gid and ("width" not in obj or "height" not in obj or not (obj.get("type") or obj.get("class"))):
            if "gid" in instance:
                first = max((first for first in map_sets if first <= gid), default=None)
                binding = (first, map_sets[first]) if first is not None else None
            require(binding is not None, f"{room_path}: missing tileset for object {instance['id']}")
            first, tileset = binding
            local_id = gid - first
            tile = next((t for t in tileset.get("tiles", []) if t["id"] == local_id), None)
            require(tile is not None or ("image" in tileset and 0 <= local_id < tileset.get("tilecount", 0)),
                    f"{room_path}: undefined tile {local_id}")
            tile = tile or {}
            obj.setdefault("width", tile.get("imagewidth", tileset.get("tilewidth")))
            obj.setdefault("height", tile.get("imageheight", tileset.get("tileheight")))
            if not (obj.get("type") or obj.get("class")):
                obj["class"] = tile.get("type") or tile.get("class")
    return obj, fields


def check_act4_instrument(kind, fields, where):
    def positive(key, default):
        value = fields.get(key, default)
        return type(value) in (int, float) and math.isfinite(value) and value > 0

    if kind == "Act4Monolith":
        require(fields.get("stem_id") in ("bass", "perc", "harp", "lead")
                and isinstance(fields.get("channel", ""), str), f"{where}: invalid stem_id or channel")
        return
    channel = fields.get("channel")
    require(isinstance(channel, str) and channel.strip(), f"{where}: missing channel")
    if kind == "Act4ChordNode":
        require(fields.get("role") in ("pedal", "harp", "chime")
                and type(fields.get("puffer_only", False)) is bool and positive("hold_seconds", 6.0),
                f"{where}: invalid chord role, puffer_only or hold_seconds")
    elif kind == "Act4EchoRelay":
        sync = fields.get("sync_beat", 1.0)
        require(fields.get("role") in ("gong", "receiver", "sync_bell")
                and type(sync) in (int, float) and math.isfinite(sync) and sync >= 0
                and positive("flight_beats", 2.0) and positive("window_beats", .45),
                f"{where}: invalid relay role or timing")
    elif kind == "Act4OrganValve":
        index = fields.get("valve_index")
        require(type(index) is int and 0 <= index <= 3, f"{where}: invalid valve_index")


def check_tiled_world(path, required_rooms=()):
    world = read(path)
    entries = world["maps"]
    require(isinstance(entries, list) and entries, f"{path}: missing maps")
    by_name = {"地形墙体": "Terrain", "流体与风道": "Fluids", "机关与实体": "Entities", "伪装假墙": "FakeWall", "中景背景墙": "Midground", "前景修饰": "Trim"}
    entity_classes = {
        "出生点": "Spawn", "出口": "ExitDoor", "骨箱": "Crate", "压力板": "Plate", "闸门": "Gate",
        "盐块": "Salt", "酸液浮台": "AcidRaft", "橘子": "Orange", "奇异橘子": "SpecialOrange", "祭坛": "Altar", "尖刺": "Spike",
        "重锚": "HeavyAnchor", "动物灵": "Spirit", "深渊巨眼": "AbyssalEye", "鲸魂触发": "WhaleGhostTrigger",
        "断后门": "HoldoutGate", "镜中桥": "MirrorBridge", "紫烛": "PurpleCandle",
        "装饰与补充物": "DecorProp", "弹性骨栓": "LoosePlug",
        "晶泡跳台": "AeroBubble", "发光水母": "ElectricJelly", "垂吊鮟鱇灯": "AnglerLure",
        "猩红潜伏眼": "LurkingEye", "凝视深渊眼": "GazeEye", "离屏害羞门": "ShyGate", "镜像替身灵": "EchoMimic",
        "交响乐器碑": "Act4Monolith", "和弦共鸣器": "Act4ChordNode",
        "回声延时器": "Act4EchoRelay", "管风琴音阀": "Act4OrganValve",
        "搏动心肌": "Act4PumpPad", "飞奏骨钟": "Act4PulseBell",
        "搏心乐师": "Act4Pulse", "交替开关": "ToggleSwitch", "鲸脑翻面拉杆": "ToggleSwitch", "交替方块": "ToggleBlock", "红蓝块": "ToggleBlock",
        "鱼骨刺": "Spike", "装饰物": "DecorProp", "胃酸滴": "Act2AcidDrop", "移动平台": "Act2Platform",
        "向下风（第五幕专用）": "Act5Downwind", "滚动海胆": "RollingUrchin", "海胆（05适用）": "Act5WindUrchin", "海胆(05适用)": "Act5WindUrchin", "暗线黑幕区": "DarkPocket", "丁达尔光柱": "Sunbeam",
        "设计备注": "DesignNote", "设计便签": "DesignNote", "备注占位": "DesignNote",
        "钥匙宝箱": "KeyChest", "宝箱": "KeyChest", "钥匙锁门": "KeyDoor", "钥匙门": "KeyDoor", "虾炮吊台": "ShrimpDropPlatform", "荧光飞虫群": "GlowSwarm",
        "配重锚": "CounterweightAnchor", "配重托盘": "CounterweightTray",
    }
    materials, spawns, exits = {}, {}, []
    pickups = {}
    cache = {}
    for entry in entries:
        rel = Path(entry["fileName"])
        require(not rel.is_absolute() and rel.suffix == ".tmj", f"{path}: {rel}")
        room_path = path.parent / rel
        room = read(room_path)
        props = tiled_properties(room)
        require(type(props.get("defer_cross_act", False)) is bool, f"{rel}: invalid defer_cross_act")
        rid = props["id"]
        require(isinstance(rid, str) and rid and rid not in spawns, f"{rel}: duplicate or missing id")
        if required_rooms:
            require(rel.name == f"{rid}.tmj", f"{rid}: room filename")
        require(LEVEL_FIELDS <= props.keys() and isinstance(props["bgm_track"], str) and
                type(props["mirror_y"]) is int and type(props["shader_id"]) is int and 1 <= props["shader_id"] <= 8 and
                type(props["act"]) is int and 0 <= props["act"] <= 6, f"{rel}: room properties")
        check_visual_theme(props, rel)
        for flag in ("brain_mirror", "oasis", "heart_core"):
            require(type(props.get(flag, False)) is bool, f"{rel}: invalid {flag}")
        w, h = room["width"], room["height"]
        require(all(type(value) is int for value in (w, h, entry["x"], entry["y"])) and w > 0 and h > 0 and
                room["tilewidth"] == room["tileheight"] == 16 and
                (entry["width"], entry["height"]) == (w * 16, h * 16), f"{rel}: room dimensions")
        gids = {"Terrain": {0}, "Fluids": {0}, "Arch": {0}}
        map_sets = {}
        for ref in room["tilesets"]:
            first = ref["firstgid"]
            require(type(first) is int and first > 0, f"{rel}: tileset firstgid")
            source = relative_source(room_path, ref["source"])
            map_sets[first] = cached_json(cache, source)
            if source not in materials:
                kinds = {"Terrain": set(), "Fluids": set(), "Arch": set()}
                # Atlases can omit tiles entirely. Image collections can have sparse IDs.
                tiles = map_sets[first].get("tiles", [])
                require(isinstance(tiles, list), f"{source}: tiles")
                for tile in tiles:
                    require(type(tile["id"]) is int and tile["id"] >= 0, f"{source}: tile id")
                    props = tiled_properties(tile)
                    if "drop_through" in props:
                        require(type(props["drop_through"]) is bool and props.get("terrain_kind") == 5,
                                f"{source}: drop_through 仅用于上沿骨台且须为布尔值")
                    if "arch_tile" in props:
                        require(type(props["arch_tile"]) is int and 0 <= props["arch_tile"] < 800, f"{source}: arch_tile")
                        kinds["Arch"].add(tile["id"])
                    for layer, key, maximum in (("Terrain", "terrain_kind", 8), ("Fluids", "fluid_kind", 6)):
                        if key in props:
                            require(type(props[key]) is int and 1 <= props[key] <= maximum, f"{source}: {key}")
                            kinds[layer].add(tile["id"])
                materials[source] = kinds
            for layer in gids:
                gids[layer].update(first + i for i in materials[source][layer])
        gids["FakeWall"] = gids["Terrain"]
        gids["Midground"] = gids["Arch"]
        gids["Trim"] = gids["Arch"]
        names, objects, links = set(), {}, []
        spawns[rid] = set()
        for layer in room["layers"]:
            name = layer.get("class")
            if name not in gids and name != "Entities":
                name = by_name.get(layer.get("name"))
            if name is None:
                continue
            require(name not in names, f"{rel}: duplicate {name}")
            names.add(name)
            if name in gids:
                cells = layer["data"]
                require(layer["type"] == "tilelayer" and isinstance(cells, list) and len(cells) == w*h and
                        all(type(g) is int and 0 <= g <= 0xffffffff and (g & 0x0fffffff) in gids[name] for g in cells),
                        f"{rel}: {name} dimensions or unmapped GID")
                continue
            require(layer["type"] == "objectgroup", f"{rel}: Entities")
            for instance in layer["objects"]:
                obj, fields = tiled_object(instance, room_path, map_sets, cache)
                kind = obj.get("type") or obj.get("class")
                kind = entity_classes.get(kind, kind)
                oid = instance["id"]
                require(type(oid) is int and oid not in objects and kind in TILED_ENTITY_FIELDS and
                        all(type(obj.get(k)) in (int, float) for k in ("x", "y")) and
                        all(type(obj.get(k)) in (int, float) and math.isfinite(obj[k]) and obj[k] > 0
                            for k in ("width", "height")), f"{rel}: invalid entity {oid}")
                if kind in ("Act4Monolith", "Act4ChordNode", "Act4EchoRelay", "Act4OrganValve"):
                    check_act4_instrument(kind, fields, f"{rid} #{oid} {kind}")
                if kind in ("Act4PumpPad", "Act4PulseBell"):
                    pad = kind == "Act4PumpPad"
                    defaults = (dict(launch_dx=0., launch_dy=-1., launch_tiles=9.5) if pad else
                                dict(channel="", note_index=0, order_index=0, boost_dx=1., boost_dy=-.65, boost_tiles=5.8))
                    fields = dict(beat_stride=2, beat_offset=0.) | defaults | fields
                    prefix = "launch_" if pad else "boost_"
                    dx, dy, strength = (fields[prefix + key] for key in ("dx", "dy", "tiles"))
                    require(type(fields["beat_stride"]) is int and fields["beat_stride"] > 0 and
                            all(type(v) in (int, float) and math.isfinite(v) for v in (dx, dy, strength, fields["beat_offset"]))
                            and (dx or dy) and strength > 0, f"{rid} #{oid} 节拍、方向或力度无效")
                    if pad:
                        require(4 <= strength <= 18, f"{rid} #{oid} 心肌力度超界")
                    else:
                        require(isinstance(fields["channel"], str) and all(type(fields[k]) is int and 0 <= fields[k] <= end
                                for k, end in (("note_index", 2), ("order_index", 7))), f"{rid} #{oid} 骨钟频道、音高或次序无效")
                if kind == "Act5Downwind":
                    require(tiled_properties(room)["act"] == 5, f"{rel}: 向下风仅限第五幕")
                objects[oid] = kind
                if kind == "DecorProp" and fields.get("sprite") == "echo_conch":
                    echo = fields.get("echo_variant", 0)
                    require(type(echo) is int and echo >= 0, f"{rid} #{oid} 回声螺编号须为非负整数")
                if kind in ("Orange", "SpecialOrange"):
                    identity = fields.get("orange_id")
                    if kind == "Orange" and identity == "orange_1":
                        identity = f"{rid}_orange_{oid}"
                    require(isinstance(identity, str) and identity.strip(), f"{rid} #{oid} 缺少橘子标识")
                    keys = [(kind, identity)]
                    if kind == "SpecialOrange":
                        variant = fields.get("variant")
                        require(type(variant) is int and variant > 0, f"{rid} #{oid} 奇异橘子编号须为正整数")
                        keys.append((kind, str(variant)))
                    for key in set(keys):
                        require(key not in pickups, f"{rid} #{oid} 与 {pickups.get(key)} 重复使用 {key}")
                        pickups[key] = f"{rid} #{oid}"
                if kind == "Gate":
                    mode = fields.get("gate_mode", "沿用旧配置")
                    duration = fields.get("gate_seconds", 2.0)
                    count = fields.get("requires_plates")
                    where = f"{rel}: Gate #{oid}"
                    require(mode in ("沿用旧配置", "持续门", "限时门", "解谜门", "永久捷径门"), f"{where} gate_mode 无效")
                    require(type(duration) in (int, float) and math.isfinite(duration) and duration > 0,
                            f"{where} gate_seconds 必须为正数")
                    if mode != "沿用旧配置":
                        require(type(count) in (int, float) and math.isfinite(count) and count >= 0 and count == int(count)
                                and str(fields.get("channel", "")).strip(), f"{where} 需要频道和非负整数板数")
                        require(mode not in ("持续门", "限时门") or (count > 0 and not fields.get("requires_badge")),
                                f"{where} 持续门和限时门需要压板，不能绑定徽章")
                        if "unlock_key" in fields:
                            require(isinstance(fields["unlock_key"], str) and fields["unlock_key"].strip(),
                                    f"{where} unlock_key 不能为空")
                if kind == "ToggleSwitch":
                    shot_only = fields.get("shot_only", False)
                    require(type(shot_only) is bool and (not shot_only or fields.get("lever_mode", "") == ""),
                            f"{rel}: shot_only must be a boolean on a non-lever switch")
                if kind == "Act2Platform" and "crumble_warning_seconds" in fields:
                    delay = fields.get("crumble_delay")
                    warning = fields["crumble_warning_seconds"]
                    require(all(type(v) in (int, float) and math.isfinite(v) for v in (delay, warning))
                            and 0 <= warning < delay, f"{rel} #{oid} 末段警告秒数应非负并短于承重时间")
                if kind == "ShrimpDropPlatform":
                    distance = fields.get("drop_px")
                    channel = fields.get("channel")
                    require(type(distance) in (int, float) and math.isfinite(distance) and 0 < distance <= 384
                            and type(channel) in (str, int) and bool(str(channel).strip()), f"{rel}: invalid shrimp drop platform")
                if kind == "AeroBubble":
                    check_aero_bubble(fields, rel)
                if kind == "EchoMimic":
                    require(type(fields.get("shy_occlusion", False)) is bool, f"{rel}: invalid shy_occlusion")
                if kind == "Crate":
                    require(fields.get("surface", "hard_rough") in ("hard_rough", "soft_rough", "soft_smooth"),
                            f"{rel}: invalid crate surface")
                check_mirror_entity(kind, fields, rel)
                if kind == "DarkPocket":
                    strength = fields.get("reveal_strength", 1.0)
                    require(type(strength) in (int, float) and 0 <= strength <= 1, f"{rel}: invalid reveal_strength")
                if kind == "Plate":
                    require(type(fields.get("accepts_echo", False)) is bool, f"{rel}: invalid accepts_echo")
                    require(type(fields.get("show_link", False)) is bool, f"{rel}: invalid show_link")
                    link = fields.pop("linked_gate_id")
                    require(type(link) is int, f"{rel}: linked_gate_id")
                    if link:
                        links.append(link)
                    fields["linked_gate"] = link
                require(set(TILED_ENTITY_FIELDS[kind].split()) <= fields.keys(), f"{rel}: {kind} properties")
                if kind == "Spawn":
                    spawns[rid].add(fields["spawn_id"])
                elif kind == "ExitDoor":
                    exits.append((fields["target_room"], fields["target_spawn"]))
        require({"Terrain", "Fluids", "Entities"} <= names and spawns[rid], f"{rel}: layers/spawn")
        require(all(objects.get(link) == "Gate" for link in links), f"{rel}: broken Plate link")
    require(all(spawn in spawns.get(target, ()) for target, spawn in exits), f"{path}: broken ExitDoor")
    if required_rooms:
        require(set(spawns) == set(required_rooms), f"{path}: expected R01–R30 and SEA")
    print(f"Tiled verified: {len(spawns)} rooms, {len(materials)} tilesets — {path}")


def template_ref_probe(run, godot_args):
    with tempfile.TemporaryDirectory(prefix="whale-tiled-") as tmp:
        root = Path(tmp).resolve()
        ref = "../../常用预设模板/01_通用出生与存档/回血红橘子.tj"
        room_path = root / "正式关卡/口腔/probe.tmj"
        room_path.parent.mkdir(parents=True)
        template = (room_path.parent / ref).resolve()
        template.parent.mkdir(parents=True)
        source = TILED_ROOT / template.relative_to(root)
        if not source.is_file():
            source = TILED_ROOT / "常用预设模板/02_四向鱼骨刺与补给/回血红橘子.tj"
        shutil.copyfile(source, template)
        tile_source = read(template)["tileset"]["source"]
        for asset in [TILED_ROOT / "tilesets/墙面2x2材质.tsj", relative_source(source, tile_source)]:
            dest = root / asset.relative_to(TILED_ROOT)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(asset, dest)

        def save(path, doc):
            path.write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")

        def props(**values):
            return [{"name": k, "type": "int" if type(v) is int else "string", "value": v}
                    for k, v in values.items()]

        objects = [
            {"id": 1, "type": "Spawn", "properties": props(spawn_id="start")},
            {"id": 2, "template": ref},
            {"id": 3, "template": ref, "width": 12, "properties": props(orange_id="override")},
            {"id": 4, "type": "", "class": "装饰与补充物", "properties": props(sprite="decor")},
            {"id": 5, "type": "LoosePlug", "properties": props(channel="plug")},
            {"id": 6, "type": "ToggleSwitch", "properties": props(channel="maze_c", lever_mode="ceiling_plate")},
        ]
        for obj in objects:
            obj.update(x=16, y=48)
            if "template" not in obj:
                obj.update(width=16, height=16)
        layers = [{"name": name, "type": "tilelayer", "data": [gid] + [0] * 7}
                  for name, gid in (("地形墙体", 0), ("流体与风道", 0), ("伪装假墙", 1))]
        layers.append({"name": "机关与实体", "type": "objectgroup", "objects": objects})
        save(room_path, {"width": 2, "height": 4, "tilewidth": 16, "tileheight": 16, "layers": layers,
                         "properties": props(id="probe", act=1, shader_id=1, bgm_track="act1_mouth", mirror_y=-1),
                         "tilesets": [{"firstgid": 1, "source": "../../tilesets/墙面2x2材质.tsj"}]})
        world = root / "正式关卡/probe.world"
        save(world, {"maps": [{"fileName": "口腔/probe.tmj", "x": 0, "y": 0, "width": 32, "height": 64}]})
        check_tiled_world(world)

        # A template-only save switches to a sparse image collection absent from the map.
        edited = read(template)
        edited["tileset"] = {"firstgid": 5, "source": "图集.tsj"}
        obj = edited["object"]
        del obj["width"], obj["height"]
        obj.update(type="", gid=0x80000000 | 14)
        obj["properties"] += props(revision="edited")
        tile = {"id": 9, "image": "probe.png", "imagewidth": 16, "imageheight": 48}
        tsj = template.with_name("图集.tsj")
        atlas = {"columns": 0, "tilewidth": 32, "tileheight": 64, "tiles": [tile]}
        save(tsj, atlas)
        save(template, edited)
        check_tiled_world(world)
        save(root / "edited.tj", edited)
        shutil.copyfile(source, template)
        tile["imageheight"] = 32
        save(root / "edited.tsj", atlas)

        # Exercise the production watcher, including its two-stable-polls commit rule.
        driver = root / "probe.gd"
        driver.write_text('''extends SceneTree
var watcher := preload("res://scripts/ldtk_hot_reloader.gd").new()
var snapshots := []

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	watcher.world_ready.connect(func(rooms): snapshots.append(rooms["probe"].layerInstances))
	watcher.watch(args[0])
	for i in [1, 3]:
		if DirAccess.copy_absolute(args[i], args[i + 1]) != OK:
			watcher.free()
			quit(1)
			return
		watcher.refresh(false)
		watcher.refresh(false)
	var file := FileAccess.open(args[5], FileAccess.WRITE)
	file.store_string(JSON.stringify(snapshots))
	file.close()
	watcher.free()
	quit()
''', encoding="utf-8")
        result = root / "result.json"
        run([*godot_args, "--script", str(driver), "--", *map(str, (
            world, root / "edited.tj", template, root / "edited.tsj", tsj, result))], 20)
        snapshots = read(result)
        require(len(snapshots) == 3, "expected initial load, template-only and tileset-only reloads")
        for layers, height in zip(snapshots, (16, 48, 32)):
            by_name = {layer["__identifier"]: layer for layer in layers}
            require(by_name["FakeWall"]["intGridCsv"] == [1] + [0] * 7, "fake wall material")
            entities = by_name["Entities"]["entityInstances"]
            require([e["__identifier"] for e in entities] == ["Spawn", "Orange", "Orange", "DecorProp", "LoosePlug", "ToggleSwitch"],
                    "template probe entity kinds")
            fields = [{f["__identifier"]: f["__value"] for f in e["fieldInstances"]} for e in entities]
            require(fields[3:5] == [{"sprite": "decor"}, {"channel": "plug"}], "decor/plug properties")
            require(fields[5] == {"channel": "maze_c", "lever_mode": "ceiling_plate"}, "ceiling plate properties")
            for e, f, width, orange_id in zip(entities[1:3], fields[1:3], (16, 12), ("probe_orange_2", "override")):
                expected = {"orange_id": orange_id}
                if height != 16:
                    expected["revision"] = "edited"
                require(f == expected and [e["width"], e["height"]] == [width, height] and
                        e["px"] == [16 + width / 2, 48 - height / 2], "template properties, size or tile anchor")
    print("TILED_TEMPLATE_REF_PASS", flush=True)


def godot_probe(binary, source):
    def run(args, timeout):
        result = subprocess.run([str(binary), *args], cwd=ROOT, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, errors="replace", timeout=timeout)
        print(result.stdout, end="")
        require(result.returncode == 0, f"Godot exited {result.returncode}: {' '.join(args)}")
        issues = re.findall(r"(?im)^.*(?:\bERROR\b|leaked|resources still in use|RID allocations.*remain).*$", result.stdout)
        require(not issues, "\n".join(issues))
        return result.stdout

    version = run(["--headless", "--version"], 20)
    require(re.search(r"^4\.4\.1\b", version, re.M), "requires Godot 4.4.1")
    base = ["--headless", "--audio-driver", "Dummy", "--path", str(ROOT)]
    cache = ROOT / ".godot/imported"
    if not cache.is_dir() or not any(cache.glob("*.ctex")):
        run([*base, "--import"], 240)
    template_ref_probe(run, base)
    output = run([*base, "--script", "res://tests/verify_ldtk_runtime.gd", "--",
                  "--world-path=" + str(source)], 120)
    for marker in MARKERS:
        require(marker in output.splitlines(), "missing runtime marker " + marker)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path)
    parser.add_argument("--world-path", "--ldtk-path", dest="world_path", type=Path)
    args = parser.parse_args()
    source = (args.world_path or next((p for p in (TILED, FULL) if p.exists()), SAMPLE)).expanduser().resolve()
    check_project()
    check_assets()
    check_world(SAMPLE, [*(f"R{i:02}" for i in range(1, 7)), "SEA"])
    rooms = [*(f"R{i:02}" for i in range(1, 31)), "SEA"]
    if source in (FULL, TILED) and FULL.is_file():
        check_world(FULL, rooms)
    if TILED.exists():
        check_tiled_world(TILED, required_rooms=False)
    check_tiled_world(FORMAL, required_rooms=False)
    require(source.is_file(), f"world file missing: {source}")
    if source not in (SAMPLE, FULL, TILED, FORMAL):
        if source.suffix.lower() == ".world":
            check_tiled_world(source)
        else:
            check_world(source)
    pt_checker = ROOT / "validate_playthrough_tests.py"
    if pt_checker.is_file():
        for gd in sorted((ROOT / "scripts").glob("test_*.gd")):
            if "## @playthrough_test" in gd.read_text(encoding="utf-8"):
                proc = subprocess.run([sys.executable, str(pt_checker), "--require-tag", str(gd)],
                                      capture_output=True, text=True)
                require(proc.returncode == 0, f"关卡实走测试反瞬移检查未通过:\n{proc.stdout}{proc.stderr}")
    print("STATIC_LDTK_GODOT_PASS", flush=True)
    if args.godot:
        godot_probe(args.godot.expanduser().resolve(), source)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError, IndexError, OSError, StopIteration, subprocess.TimeoutExpired, wave.Error) as exc:
        sys.exit(f"FAIL — {exc}")
