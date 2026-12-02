#!/usr/bin/env python3
"""Validate the standalone lab; optionally import and exercise it with Godot 4.4.1."""
import argparse
import configparser
import hashlib
import json
import math
import re
import shutil
import struct
import subprocess
import sys
import wave
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ASSETS = ROOT / "assets"
AUDIO = ASSETS / "audio/audio_manifest.json"
BASE = ASSETS / "data/physics_calibrated.json"
SPEC = ASSETS / "data/tuning.json"
CONTROL_KEYS = {
    "movement.walk_speed", "movement.jump_speed", "movement.gravity", "movement.coyote_s",
    "shrimp.hard_tiles", "shrimp.air_tiles", "shrimp.hitstop_frames", "shrimp.reach_tiles",
    "puffer.fall_speed", "puffer.recoil_scale", "water.buoyancy", "octopus.cling_speed",
    "octopus.contact_reach_tiles", "boss.chase_speed", "boss.accel_curve", "wind.speed",
}


def require(value, message):
    if not value:
        raise ValueError(message)


def resolve(owner, path):
    if path.startswith("res://"):
        target = ROOT / path[6:]
    else:
        require("://" not in path and not Path(path).is_absolute(), f"External reference {owner}: {path}")
        target = owner.parent / path
    target = target.resolve()
    require(ROOT in target.parents and target.is_file(), f"Invalid reference {owner.name}: {path}")
    return target


def load_json(path):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, f"Duplicate JSON key {key} in {path}")
            result[key] = value
        return result

    def reject(token):
        raise ValueError(f"Invalid JSON literal {token} in {path}")

    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique, parse_constant=reject)


def validate_project():
    require((ROOT / "tests/verify_tuning_lab.gd").is_file(), "Missing headless acceptance script")
    project = ROOT / "project.godot"
    config = configparser.ConfigParser(interpolation=None)
    # Godot's config_version precedes its first section.
    config.read_string("[format]\n" + project.read_text(encoding="utf-8"))
    require(config["format"]["config_version"] == "5" and '"4.4"' in config["application"]["config/features"], "Godot version")
    require(config["application"]["run/main_scene"] == '"res://scenes/lab.tscn"', "F5 entry scene")
    require(config["autoload"]["audiomanager"] == '"*res://scripts/audio_manager.gd"', "Audio autoload")
    require(config["physics"]["common/physics_ticks_per_second"] == "60", "Physics tick rate")
    display = config["display"]
    require((display["window/size/viewport_width"], display["window/size/viewport_height"]) == ("1280", "720"), "Window size")
    count = 0
    for f in ROOT.rglob("*"):
        if any(part.startswith(".") for part in f.relative_to(ROOT).parts):
            continue
        require(not f.is_symlink(), f"Project uses a symlink: {f}")
        if f.suffix not in {".tscn", ".tres", ".gd", ".godot"}:
            continue
        body = f.read_text(encoding="utf-8")
        paths = set(re.findall(r'"\*?(res://[^"]+)"', body))
        paths.update(re.findall(r'\[ext_resource\b[^\]]*?\bpath="([^"]+)"', body))
        paths.update(re.findall(r'(?:preload|load)\("([^"]+)"\)', body))
        for path in paths:
            resolve(f, path)
            count += 1
        for kind, tag in [("ExtResource", "ext_resource"), ("SubResource", "sub_resource")]:
            used = set(re.findall(kind + r'\("([^"]+)"\)', body))
            defined = set(re.findall(r'\[' + tag + r' [^\]]*?id="([^"]+)"', body))
            require(used <= defined, f"Undefined resource IDs {used-defined} in {f}")
    return count


def png_size(path):
    data = path.read_bytes()
    require(data.startswith(b"\x89PNG\r\n\x1a\n"), f"PNG signature {path}")
    pos, chunks, payload = 8, [], bytearray()
    while pos < len(data):
        length, kind = struct.unpack_from(">I4s", data, pos)
        content = data[pos + 8:pos + 8 + length]
        crc, = struct.unpack_from(">I", data, pos + 8 + length)
        require(zlib.crc32(kind + content) & 0xffffffff == crc, f"PNG checksum {path}")
        if kind == b"IDAT":
            payload.extend(content)
        chunks.append(kind)
        pos += length + 12
    require(chunks[0] == b"IHDR" and chunks[-1] == b"IEND" and zlib.decompress(payload), f"PNG structure {path}")
    return struct.unpack_from(">II", data, 16)


def inside(rect, size):
    x, y, w, h = rect
    return min(x, y) >= 0 and min(w, h) > 0 and x + w <= size[0] and y + h <= size[1]


def validate_art(docs):
    textures = {f: png_size(f) for f in ASSETS.rglob("*.png")}
    for f in ASSETS.rglob("*.tres"):
        body = f.read_text()
        regions = re.findall(r'^region = Rect2i?\(([^)]+)\)', body, re.M)
        if regions:
            texture = resolve(f, re.search(r'type="Texture2D" path="([^"]+)"', body)[1])
            require(all(inside(list(map(float, r.split(","))), textures[texture]) for r in regions), f"Atlas region {f}")
    folder = ASSETS / "npc/whale_ghost_boss"
    for part in ("head", "body"):
        f = folder / f"whale_ghost_{part}.json"
        spec = docs[f]
        dims = textures[resolve(f, spec["image"])]
        require(tuple(spec["size"]) == dims, f"Boss {part} texture size")
        for name, anim in spec["animations"].items():
            for frame in anim["frames"]:
                require(inside(frame["rect"], dims), f"Boss frame {name}")
                if part == "head":
                    require(inside(frame["hurtbox_rect"], spec["cell_size"]), f"Boss hurtbox {name}")
                for event in frame.get("events", []):
                    if "file" in event:
                        resolve(f, event["file"])
    atlas = (ASSETS / "environment/tilesets/wall_2x2_tileset.tres").read_text()
    for x, y, material, layer, flags in [
        (0, 0, "Hard Bone", 0, (True, True)), (10, 0, "Soft Flesh", 1, (False, True)),
        (0, 5, "Slick Hard", 2, (True, False)), (10, 5, "Mucus Soft", 3, (False, False)),
    ]:
        for i in range(3):
            for j in range(2):
                cell = f"{x+i}:{y+j}/0/"
                require(cell + f'custom_data_2 = "{material}"' in atlas, f"Tile {material}")
                require(cell + f"physics_layer_{layer}/polygon_0/points" in atlas, f"Tile collision {material}")
                actual = tuple(cell + f"custom_data_{k} = true" in atlas for k in (0, 1))
                require(actual == flags, f"Tile permissions {material} {i}/{j}")
    return len(textures)


def validate_audio(catalog):
    resolve(AUDIO, catalog["integration_guide"])
    entries = catalog["assets"]
    paths = {resolve(AUDIO, entry["path"]) for entry in entries}
    require(len(paths) == len(entries) == 38 and paths == set(ASSETS.rglob("*.wav")), "Audio manifest coverage")
    for entry in entries:
        f = resolve(AUDIO, entry["path"])
        require(hashlib.sha256(f.read_bytes()).hexdigest() == entry["sha256"], f"Audio digest {f}")
        with wave.open(str(f)) as wav:
            require((wav.getframerate(), wav.getsampwidth(), wav.getnchannels(), wav.getnframes()) ==
                    (entry["sample_rate_hz"], 2, entry["channels"], entry["frames"]), f"PCM format {f}")
        loop = entry["loop"]
        if loop:
            require(0 <= loop["start_frame"] < loop["end_frame_exclusive"] <= entry["frames"], f"Loop {f}")
    require(sum(f.parent.name == "bgm" for f in paths) == 6, "BGM count")
    ids = {f.stem for f in paths}
    for script in (ROOT / "scripts").glob("*.gd"):
        cues = re.findall(r'\bsound\("([^"]+)"\)', script.read_text())
        require(set(cues) <= ids, f"Unknown audio cues in {script}")
    return len(paths)


def validate_settings(base, spec):
    require(base["tile_px"] == 16 and base["simulation_hz"] == 60 and base["units"] == "tiles-seconds", "Calibration units")
    require(set(spec["controls"]) == CONTROL_KEYS, "Parameter coverage")
    require(set(spec["presets"]) == {"Calibrated Baseline", "Snappy Celeste-like", "Heavy Deep-Sea"}, "Presets")
    require(spec["presets"]["Calibrated Baseline"] == {}, "Baseline overrides")
    require(spec["controls"]["shrimp.hitstop_frames"] == [0, 6, 1], "Hitstop domain")
    for key, limits in spec["controls"].items():
        lo, hi, step = limits
        group, field = key.split(".")
        value = spec["defaults"].get(key, base.get(group, {}).get(field))
        require(value is not None and lo <= value <= hi and 0 < step <= hi-lo, f"Slider bounds {key}")
        for preset in spec["presets"].values():
            require(set(preset) <= CONTROL_KEYS, "Unknown preset key")
            n = (preset.get(key, value)-lo)/step
            require(lo <= preset.get(key, value) <= hi and math.isclose(n, round(n), abs_tol=1e-7), f"Off-grid {key}")


def run_godot(binary):
    exe = shutil.which(binary) or str(Path(binary).expanduser().resolve())
    version = subprocess.check_output([exe, "--version"], text=True, timeout=15).strip()
    require(re.match(r"4\.4\.1(?:\.|$)", version), f"Expected 4.4.1, found {version}")
    for args in (["--import"], ["--script", "res://tests/verify_tuning_lab.gd"]):
        result = subprocess.run([exe, "--headless", "--audio-driver", "Dummy", "--path", str(ROOT), *args],
                                cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                errors="replace", timeout=180)
        print(result.stdout, end="")
        require(result.returncode not in (-6, 134), "Godot SIGABRT; run --godot on the host.")
        require(result.returncode == 0, f"Godot exit {result.returncode}")
        require(not re.search(r'(?:SCRIPT ERROR|ERROR):|ObjectDB instances leaked|resources still in use|RID allocations?.*leaked',
                              result.stdout, re.I), "Godot reported errors or leaks")
        if "--script" in args:
            require("GODOT_TUNING_LAB_PASS" in result.stdout.splitlines(), "Missing runtime PASS marker")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", nargs="?", const="godot", metavar="EXECUTABLE")
    args = parser.parse_args()
    refs = validate_project()
    docs = {f: load_json(f) for f in ASSETS.rglob("*.json")}
    textures = validate_art(docs)
    clips = validate_audio(docs[AUDIO])
    validate_settings(docs[BASE], docs[SPEC])
    print(f"STATIC_TUNING_LAB_PASS  refs={refs}  PNG={textures}  WAV={clips}  JSON={len(docs)}  controls={len(CONTROL_KEYS)}  presets=3", flush=True)
    if args.godot:
        run_godot(args.godot)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, IndexError, struct.error, wave.Error, zlib.error, subprocess.SubprocessError) as exc:
        sys.exit(f"Validation failed: {exc}")
