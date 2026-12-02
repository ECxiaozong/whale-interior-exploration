"""Godot export with semantic tiles, pixel geometry, assets and loader."""
from pathlib import Path

from wf_assets import export_assets, load_assets
from wf_project import ROOT, SIZE, edge_links, entity_size, layout_rooms, props, read_json, room_tile, write_json
from wf_tiles import ATLAS_COLS, TILE_SLOTS, atlas_chip

DOCUMENTS = ("WhaleLevelLoader.gd", "README_Godot4接入.md")


def world_data(project):
    rooms = []
    world = layout_rooms(project["rooms"])
    for room in world:
        tile = room_tile(world, room)
        terrain = room["terrain"]
        ids = [
            [atlas_chip(terrain, x, y, char, tile) if char != "." else -1 for x, char in enumerate(line)]
            for y, line in enumerate(terrain)
        ]
        entities = []
        for entity in room["entities"]:
            w, h = entity_size(entity)
            grid = {"x": entity["x"], "y": entity["y"], "w": w, "h": h}
            entities.append({
                **entity, **grid, "props": props(entity), "grid": grid,
                "pixel": {key: value * SIZE for key, value in grid.items()},
            })
        rooms.append({
            **room, "tileSize": SIZE, "atlasColumns": ATLAS_COLS,
            "worldPixelX": room["worldX"] * SIZE, "worldPixelY": room["worldY"] * SIZE,
            "autotile_ids": ids, "entities": entities,
        })
    return {
        "format": "whaleforge-godot", "version": 1, "name": project.get("name", ""), "tileSize": SIZE,
        "atlasColumns": ATLAS_COLS, "terrainSlots": TILE_SLOTS,
        "physics": read_json(ROOT / "js" / "physics.json"), "rooms": rooms, "edgeLinks": edge_links(world),
    }


def export_godot(project, out, overrides=None):
    out = Path(out)
    manifest, overrides = load_assets(overrides)
    export_assets(out / "assets", manifest, overrides)
    write_json(out / "whale_world.godot.json", world_data(project))
    for name in DOCUMENTS:
        (out / name).write_bytes((ROOT / "tools" / name).read_bytes())
    return {
        "out": str(out), "rooms": len(project["rooms"]), "slots": len(manifest["slots"]),
        "files": ["whale_world.godot.json", *DOCUMENTS, "assets/"],
    }
