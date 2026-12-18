"""Stage the five-act runtime from Tiled without editing the shared world."""
import json
import shutil
import sys
from pathlib import Path


def stage(tiled: Path, project: Path):
    # Godot 4.4 requires the mobile texture importer for universal macOS builds.
    with (project / "project.godot").open("a", encoding="utf-8") as settings:
        settings.write("\n[rendering]\ntextures/vram_compression/import_etc2_astc=true\n")
    tiled = tiled.resolve()
    world = tiled / "正式关卡/正式大世界.world"
    target = project / "campaign"
    index = json.loads(world.read_text(encoding="utf-8"))
    release = []
    staged = set()

    def copy(path):
        path = path.resolve()
        dest = target / path.relative_to(tiled)
        if path in staged:
            return
        staged.add(path)
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, dest)
        if path.suffix == ".png":
            # Scenery uses Image.load_from_file, not an imported texture.
            Path(str(dest) + ".import").write_text('[remap]\n\nimporter="keep"\n', encoding="utf-8")
        if path.suffix == ".tj":
            template = json.loads(path.read_text(encoding="utf-8"))
            if "tileset" in template:
                copy(path.parent / template["tileset"]["source"])

    for entry in index["maps"]:
        path = world.parent / entry["fileName"]
        room = json.loads(path.read_text(encoding="utf-8"))
        fields = {prop["name"]: prop["value"] for prop in room["properties"]}
        # A5_01 is an isolated prototype. Keep the connected whale-back prologue.
        if fields["act"] > 5 or fields["id"] == "A5_01":
            continue
        release.append(entry)
        copy(path)
        for ref in room["tilesets"]:
            copy(path.parent / ref["source"])
        for layer in room["layers"]:
            for obj in layer.get("objects", []):
                if "template" in obj:
                    copy(path.parent / obj["template"])
        if fields.get("custom_wall_sheet"):
            copy(path.parent / fields["custom_wall_sheet"])
    if not release:
        raise ValueError("Empty campaign")
    for path in (tiled / "tilesets").rglob("*"):
        if path.suffix in {".pcm", ".png"}:
            copy(path)
    index["maps"] = release
    dest = target / world.relative_to(tiled)
    dest.write_text(json.dumps(index, ensure_ascii=False), encoding="utf-8")
    print(f"Staged {len(release)} rooms and {len(staged) - len(release)} dependencies")


if __name__ == "__main__":
    stage(Path(sys.argv[1]), Path(sys.argv[2]))
