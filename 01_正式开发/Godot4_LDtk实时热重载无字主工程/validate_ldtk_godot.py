#!/usr/bin/env python3
"""Validate an unpacked project using the Python standard library."""
import argparse
import configparser
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import wave

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent.parent
ASSETS = ROOT / "assets"
SAMPLE = ASSETS / "levels/whale_requiem.ldtk"
FULL = REPO / "99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程/whale_requiem.ldtk"
TILED = ROOT.parent / "Tiled_鲸魂曲大世界关卡工程/示例/01_30房大世界参考/30房大世界参考.world"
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
TILED_ENTITY_FIELDS = {**ENTITY_FIELDS, "DecorProp": "sprite"}
LEVEL_FIELDS = {"act", "bgm_track", "shader_id", "mirror_y"}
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
    cfg.read_string(raw[raw.index("[application]"):raw.index("[input]")])
    settings = {
        "application": {"config/features": 'PackedStringArray("4.4", "GL Compatibility")',
                        "run/main_scene": '"res://scenes/main.tscn"'},
        "display": {f"window/{k}": v for k, v in {
            "size/viewport_width": "640", "size/viewport_height": "360",
            "size/window_width_override": "1280", "size/window_height_override": "720",
            "stretch/mode": '"canvas_items"', "stretch/aspect": '"keep"', "stretch/scale_mode": '"integer"'
        }.items()},
        "physics": {"common/physics_ticks_per_second": "60"},
        "rendering": {"textures/canvas_textures/default_texture_filter": "0"},
    }
    for section, values in settings.items():
        for key, value in values.items():
            require(cfg[section].get(key) == value, f"{section}/{key}")
    actions = dict(re.findall(r"^(\w+)=\{([^}]+)\}", raw.split("[input]")[1], re.M))
    keys = {"wr_left": [65, 4194319], "wr_right": [68, 4194321], "wr_up": [87, 4194320],
            "wr_down": [83, 4194322], "wr_jump": [32, 90], "wr_shoot": [74, 88],
            "wr_inflate": [75, 67], "wr_cling": [76, 86], "wr_reset": [82], "patterns": [67],
            "room_jump": [4194332], "reload_room": [4194333], "pause_game": [4194305]}
    for action, codes in keys.items():
        actual = set(map(int, re.findall(r'"physical_keycode":(\d+)', actions[action])))
        require(set(codes) <= actual, action)
    for action, button in {"wr_left": 13, "wr_right": 14, "wr_up": 11, "wr_down": 12,
                           "wr_jump": 0, "wr_inflate": 9, "wr_cling": 10, "pause_game": 6}.items():
        require(f'"button_index":{button})' in actions[action], action + " gamepad")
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
        master = original / name
        if path.suffix == ".gdshader":
            master = (original / "scripts/addon" if path.name.startswith("colorblind_") else shader_lib) / path.name
        if path.name == "physics_calibrated.json":
            master = REPO / "99_历史归档与废弃原型/技术验证_Godot与数值标定" / path.name
        # Newly distributed art can exist in its source pack before the prototype registers a copy.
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
        if path.suffix in {".png", ".tres", ".gdshader"}:
            require(str(path.relative_to(ROOT)) in hashes, f"untracked art: {path}")
    for folder in ("sprites", "npc", "vfx", "environment"):
        for src in (original / "assets" / folder).rglob("*"):
            if src.suffix in {".png", ".tres"}:
                require(str(src.relative_to(original)) in hashes, f"missing source asset: {src}")
    shaders = sorted((ASSETS / "shaders").glob("[0-9][0-9]_*.gdshader"))
    require([p.name[:2] for p in shaders] == [f"{i:02}" for i in range(1, 9)], "eight room shaders")
    for shader in shaders[5:7]:
        require(not re.search(r'\b\w+\s*\(\s*sampler2D\b', shader.read_text()), shader.name)
    audio = ASSETS / "audio"
    clips = read(audio / "audio_manifest.json")["assets"]
    names = {c["path"] for c in clips}
    require(len(names) == len(clips) == 38 and names == {str(p.relative_to(audio)) for p in audio.rglob("*.wav")}, "38 WAV files")
    for clip in clips:
        path = audio / clip["path"]
        require(digest(path) == clip["sha256"], path.name)
        with wave.open(str(path), "rb") as stream:
            require((stream.getnframes(), stream.getframerate(), stream.getnchannels()) ==
                    (clip["frames"], clip["sample_rate_hz"], clip["channels"]), path.name)
    require(read(ASSETS / "data/physics_calibrated.json")["simulation_hz"] == 60, "calibration")
    print(f"Assets verified: {len(shaders)} room shaders, 38 WAVs, {len(list(ASSETS.rglob('*.png')))} PNGs")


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
                (f["act"] == 0 if rid == "SEA" else 1 <= f["act"] <= 6), f"{rid} metadata")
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


def check_tiled_world(path, required_rooms=()):
    world = read(path)
    entries = world["maps"]
    require(isinstance(entries, list) and entries, f"{path}: missing maps")
    by_name = {"地形墙体": "Terrain", "流体与风道": "Fluids", "机关与实体": "Entities"}
    entity_classes = {
        "出生点": "Spawn", "出口": "ExitDoor", "骨箱": "Crate", "压力板": "Plate", "闸门": "Gate",
        "盐块": "Salt", "酸液浮台": "AcidRaft", "橘子": "Orange", "祭坛": "Altar", "尖刺": "Spike",
        "重锚": "HeavyAnchor", "动物灵": "Spirit", "深渊巨眼": "AbyssalEye", "鲸魂触发": "WhaleGhostTrigger",
        "断后门": "HoldoutGate", "镜中桥": "MirrorBridge", "紫烛": "PurpleCandle",
    }
    materials, spawns, exits = {}, {}, []
    for entry in entries:
        rel = Path(entry["fileName"])
        require(not rel.is_absolute() and rel.suffix == ".tmj", f"{path}: {rel}")
        room_path = path.parent / rel
        room = read(room_path)
        props = tiled_properties(room)
        rid = props["id"]
        require(isinstance(rid, str) and rid and rid not in spawns, f"{rel}: duplicate or missing id")
        if required_rooms:
            require(rel.name == f"{rid}.tmj", f"{rid}: room filename")
        require(LEVEL_FIELDS <= props.keys() and isinstance(props["bgm_track"], str) and
                type(props["mirror_y"]) is int and type(props["shader_id"]) is int and 1 <= props["shader_id"] <= 8 and
                type(props["act"]) is int and 0 <= props["act"] <= 6, f"{rel}: room properties")
        w, h = room["width"], room["height"]
        require(all(type(value) is int for value in (w, h, entry["x"], entry["y"])) and w > 0 and h > 0 and
                room["tilewidth"] == room["tileheight"] == 16 and
                (entry["width"], entry["height"]) == (w * 16, h * 16), f"{rel}: room dimensions")
        gids = {"Terrain": {0}, "Fluids": {0}}
        for ref in room["tilesets"]:
            first = ref["firstgid"]
            require(type(first) is int and first > 0 and not Path(ref["source"]).is_absolute(), f"{rel}: tileset")
            source = (room_path.parent / ref["source"]).resolve()
            if source not in materials:
                kinds = {"Terrain": set(), "Fluids": set()}
                # Atlases can omit tiles entirely. Image collections can have sparse IDs.
                tiles = read(source).get("tiles", [])
                require(isinstance(tiles, list), f"{source}: tiles")
                for tile in tiles:
                    require(type(tile["id"]) is int and tile["id"] >= 0, f"{source}: tile id")
                    props = tiled_properties(tile)
                    for layer, key in (("Terrain", "terrain_kind"), ("Fluids", "fluid_kind")):
                        if key in props:
                            require(type(props[key]) is int and 1 <= props[key] <= 6, f"{source}: {key}")
                            kinds[layer].add(tile["id"])
                materials[source] = kinds
            for layer in gids:
                gids[layer].update(first + i for i in materials[source][layer])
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
                        all(type(g) is int and 0 <= g <= 0xffffffff and (g & 0x1fffffff) in gids[name] for g in cells),
                        f"{rel}: {name} dimensions or unmapped GID")
                continue
            require(layer["type"] == "objectgroup", f"{rel}: Entities")
            for obj in layer["objects"]:
                kind = obj.get("type") or obj.get("class")
                kind = entity_classes.get(kind, kind)
                oid = obj["id"]
                if "gid" in obj:
                    gid = obj["gid"]
                    require(type(gid) in (int, float) and 0 <= gid <= 0xffffffff and gid == int(gid),
                            f"{rel}: object {oid} GID")
                require(type(oid) is int and oid not in objects and kind in TILED_ENTITY_FIELDS and
                        all(type(obj[k]) in (int, float) for k in ("x", "y")) and
                        all(type(obj[k]) in (int, float) and obj[k] > 0 and obj[k] == int(obj[k])
                            for k in ("width", "height")), f"{rel}: invalid entity {oid}")
                objects[oid] = kind
                fields = tiled_properties(obj)
                if kind == "Plate":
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
        require(names == {"Terrain", "Fluids", "Entities"} and spawns[rid], f"{rel}: layers/spawn")
        require(all(objects.get(link) == "Gate" for link in links), f"{rel}: broken Plate link")
    require(all(spawn in spawns.get(target, ()) for target, spawn in exits), f"{path}: broken ExitDoor")
    if required_rooms:
        require(set(spawns) == set(required_rooms), f"{path}: expected R01–R30 and SEA")
    print(f"Tiled verified: {len(spawns)} rooms, {len(materials)} tilesets — {path}")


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
        check_tiled_world(TILED, rooms)
    require(source.is_file(), f"world file missing: {source}")
    if source not in (SAMPLE, FULL, TILED):
        if source.suffix.lower() == ".world":
            check_tiled_world(source)
        else:
            check_world(source)
    print("STATIC_LDTK_GODOT_PASS", flush=True)
    if args.godot:
        godot_probe(args.godot.expanduser().resolve(), source)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError, IndexError, OSError, StopIteration, subprocess.TimeoutExpired, wave.Error) as exc:
        sys.exit(f"FAIL — {exc}")
