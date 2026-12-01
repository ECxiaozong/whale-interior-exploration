#!/usr/bin/env python3
"""Validate the starter project, the room loop, and the single asset library."""
import json
import sys
from pathlib import Path

from PIL import Image

from build_assets import SLOTS
from wf_assets import ASSETS, load_assets
from wf_project import ROOT, inspect_project, read_json
from wf_tiles import ATLAS_COLS

physics_module = "\n".join(
    line for line in (ROOT / "js" / "physics.js").read_text(encoding="utf-8").splitlines()
    if not line.startswith("//")
).strip()
assert physics_module.startswith("export default ") and physics_module.endswith(";")
assert json.loads(physics_module.removeprefix("export default ").removesuffix(";")) == read_json(
    ROOT / "js" / "physics.json"
), "physics.js 与 physics.json 的配置不同"

sample = ROOT / "samples" / "whale-starter.whaleforge.json"
path = Path(sys.argv[1]) if len(sys.argv) > 1 else sample
project = read_json(path)
report = inspect_project(project)
assert report["valid"], report["errors"]
if path.resolve() == sample:
    rooms = project["rooms"]
    assert [room["id"] for room in rooms] == [
        "room_01_mouth", "room_02_cliff", "room_03_switches", "room_04_wind", "room_05_brain"
    ]
    expected_links = {frozenset((room["id"], target["id"]))
                      for room, target in zip(rooms, rooms[1:] + rooms[:1])}
    links = report["edgeLinks"]
    assert len(links) == len(expected_links)
    assert {frozenset((link["from"], link["to"])) for link in links} == expected_links
    assert all(link["end"] - link["start"] == 3 for link in links)
    return_exit = next(e for e in rooms[-1]["entities"] if e["type"] == "exit")
    return_spawn = next(e for e in rooms[0]["entities"] if e["id"] == return_exit["props"]["toSpawnId"])
    assert return_spawn["y"] == 5
assert not report["unreachableRooms"], report["unreachableRooms"]
assert not (ROOT / "packs").exists(), "旧素材包目录仍在"
manifest, _ = load_assets()
assert manifest["tileSize"] == 16 and manifest["atlas"] == "tileset.png"
assert set(manifest["slots"]) == {entry[0] for entry in SLOTS}
assert {path.name for path in (ASSETS / "sprites").glob("*.png")} == {
    key + ".png" for key in manifest["slots"]
}
with Image.open(ASSETS / manifest["atlas"], formats=["PNG"]) as atlas:
    assert atlas.size == (16 * ATLAS_COLS, 384), atlas.size
    atlas.verify()
for key, item in manifest["slots"].items():
    assert item["path"] == f"sprites/{key}.png"
    assert item["source"] in ("ooo", "ai", "art")
    assert item["label"] and item["category"]
    with Image.open(ASSETS / item["path"], formats=["PNG"]) as sprite:
        if item["source"] == "ooo" and "studyCrop" in item:
            x, y, w, h = item["studyCrop"]
            assert x >= 0 and y >= 0 and x + w <= sprite.width and y + h <= sprite.height, key
        sprite.verify()
print(f'OK: {len(report["rooms"])} rooms, connected edge links and exits, valid terrain, synced physics, atlas and {len(SLOTS)} PNG slots')
