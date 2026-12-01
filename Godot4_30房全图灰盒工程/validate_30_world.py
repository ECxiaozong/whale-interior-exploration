#!/usr/bin/env python3
"""Validate the shipped scenes, atlas records, graph, resource closure and clean rebuild."""
import argparse
import base64
from collections import Counter, deque
import hashlib
import json
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory

sys.dont_write_bytecode = True
from tools.compile_30_rooms import AUTHORING, ROOT, SNAPSHOT, TILES, compile_world

IDS = [f"R{i:02}" for i in range(1, 31)]
MATERIALS = {"#": "Hard Bone", ":": "Soft Flesh", "=": "Slick Hard", "%": "Mucus Soft"}
GIFTS = [None, "虾", "河豚", "章鱼", "K17"]


def require(ok, detail):
    if not ok:
        raise ValueError(str(detail))


def read_json(path):
    return json.loads((ROOT/path).read_text(encoding="utf-8"))


def scene_nodes(path):
    nodes = {}
    declarations = re.split(r'^\[node ', path.read_text(), flags=re.M)
    for block in declarations[1:]:
        header, body = block.split("]\n", 1)
        attrs = dict(re.findall(r'(\w+)="([^"]*)"', header))
        props = dict(re.findall(r'^([^\n=]+?) = (.+)$', body, re.M))
        node_path = (attrs.get("parent", "")+"/"+attrs["name"]).lstrip("./")
        require(node_path not in nodes, f"{path.name}: duplicate {node_path}")
        nodes[node_path] = (attrs, props)
    return nodes


def xy(value):
    return tuple(map(float, re.fullmatch(r"Vector2i?\(([^,]+), ([^)]+)\)", value).groups()))


def atlas_catalog():
    text = (ROOT/TILES).read_text()
    source_ids = {k: int(v) for v, k in re.findall(r'sources/(\d+) = SubResource\("(\w+)"\)', text)}
    atlas = {}
    for name, entries in re.findall(r'\[sub_resource type="TileSetAtlasSource" id="([^"]+)"\]\n(.*?)(?=\n\[)', text, re.S):
        for ax, ay, alt in re.findall(r'^(\d+):(\d+)/(\d+) = 0$', entries, re.M):
            prefix = f"{ax}:{ay}/{alt}/"
            mat = re.search(r'^'+prefix+r'custom_data_2 = "(.+)"', entries, re.M)[1]
            solid = bool(re.search(r'^'+prefix+r'physics_layer_\d+/polygon_0/points =', entries, re.M))
            atlas[source_ids[name], int(ax), int(ay), int(alt)] = mat, solid
    require(set(MATERIALS.values()) <= {v[0] for v in atlas.values()}, "Tileset lacks a material")
    return atlas


def read_layers(nodes, size, atlas, rid):
    result = {}
    for name, (attrs, props) in nodes.items():
        if attrs.get("type") != "TileMapLayer":
            continue
        data = re.fullmatch(r'PackedByteArray\("([^"]+)"\)', props['tile_map_data'])
        require(data, (rid, name, "missing native tile data"))
        raw = base64.b64decode(data[1], validate=True)
        require(raw[:2] == bytes(2) and len(raw) % 12 == 2, (rid, "map encoding"))
        cells = {}
        for x, y, source, ax, ay, alt in struct.iter_unpack("<hhHHHH", raw[2:]):
            tile = source, ax, ay, alt
            require(0 <= x < size[0] and 0 <= y < size[1], (rid, name, x, y, "out of bounds"))
            require(tile in atlas and (x, y) not in cells, (rid, name, x, y, tile))
            mat, solid = atlas[tile]
            require(name != "Terrain" or solid, (rid, x, y, "missing collision"))
            cells[x, y] = mat
        require(cells and (props["collision_enabled"] == "true") == (name == "Terrain"), (rid, name))
        result[name] = cells
    require({"Terrain","SideSection"} <= result.keys(), (rid, "missing tile layer"))
    return result


def check_links():
    count = 0
    for directory in ("scripts", "tests", "scenes", "assets"):
        for path in (ROOT/directory).rglob("*"):
            require(not path.is_symlink(), f"External or symbolic resource: {path}")
            if path.suffix not in (".gd", ".tres", ".tscn", ".json"):
                continue
            count += check_file_links(path)
    return count + check_file_links(ROOT/"project.godot")


def check_file_links(path):
    text = path.read_text()
    refs = re.findall(r'res://([^"\s]+)"', text)
    for ref in refs:
        target = (ROOT/ref).resolve()
        require(ROOT in target.parents and target.exists(), (path.relative_to(ROOT), ref))
    # Check sub-resources as well: a correctly named file can still have a broken scene.
    if path.suffix in (".tscn", ".tres"):
        for kind, tag in (("ExtResource", "ext_resource"), ("SubResource", "sub_resource")):
            used = re.findall(kind+r'\("([^"]+)"\)', text)
            defined = re.findall(r'\['+tag+r' [^\n]*id="([^"]+)"', text)
            require(set(used) <= set(defined) and len(defined) == len(set(defined)), path)
    return len(refs)


def check_audio(bp):
    clips = read_json("assets/audio/clips.json")
    for name, clip in clips.items():
        file = ROOT/"assets/audio"/clip["file"]
        require(file.is_file() and file.stat().st_size > 44 and file.stem == name, name)
    required = {Path(r["bgm"]).stem for r in bp["rooms"]}
    require(len(required) == 6 and len(list((ROOT/"assets/audio/bgm").glob("*.mp3"))) == 6, "six BGM")
    required.add(Path(bp["chase_bgm"]).stem)
    required.update(Path(s["id"]).stem for r in bp["rooms"] for s in r["sfx"])
    require(required <= clips.keys(), required - clips.keys())
    return len(clips)


def verify_scene(r, nodes, atlas, incoming):
    rid, (w, h) = r["id"], r["size"]
    root = nodes[rid][1]
    require(json.loads(root["room_id"]) == rid and xy(root["room_size"]) == (w,h), rid)
    camera = nodes["Player/Camera"][1]
    require([int(camera["limit_"+side]) for side in ("left","top","right","bottom")]
            == [0,0,w*16,h*16], (rid, "camera limits"))
    layers = read_layers(nodes, (w,h), atlas, rid)
    terrain = layers["Terrain"]
    require(all(terrain.get((x,h-1)) == MATERIALS[r["material"]] for x in range(w)), (rid,"floor"))
    require(len(r["questions"]) == 7 and all(r["questions"].values()), (rid, "questions"))

    doors = []
    entrances = set()
    for name, (attrs, props) in nodes.items():
        if name.startswith("Doors/") and attrs.get("type") == "Area2D":
            edge = json.loads(props["edge"])
            require(name == "Doors/Door_"+edge["to"] and name+"/Shape" in nodes, (rid, name))
            require(props["collision_mask"] == "16", (rid, name, "trigger mask"))
            doors.append(edge)
        if attrs.get("type") == "Marker2D" and name.startswith("Entries/"):
            x,y = xy(props["position"])
            require(0<x<w*16 and 0<y<h*16, (rid,name))
            # Check both feet fit above solid support and outside door sensors.
            for dx in (-7.9,7.9):
                col = int((x+dx)//16)
                require((col,int((y+2)//16)) in terrain, (rid,name,"no support"))
                require((col,int((y-15)//16)) not in terrain, (rid,name,"buried spawn"))
            if name != "Entries/Start":
                peer = name.removeprefix("Entries/From_")
                entrances.add((peer,json.loads(props["metadata/phase"]),json.loads(props["metadata/route"])))
    require(doors == r["exits"], (rid, "directed edge/phase/requirements/sequence mismatch"))
    expected = {(e["from"], e["phase"], e["route"]) for e in r["entrances"]}
    require(incoming[rid] == expected == entrances, (rid, "paired arrivals mismatch"))
    require(int("Stations/Orange" in nodes)==r["economy"]["oranges"],(rid,"orange"))
    require(("Stations/Gift" in nodes)==(r["grant"] in GIFTS[1:4]),(rid,"ability碑"))
    shrine = r["economy"]["altar_id"]
    require(("Stations/Altar" in nodes) == bool(shrine),(rid,"altar"))
    if shrine:
        require(json.loads(nodes["Stations/Altar"][1]["metadata/altar_id"])==shrine, rid)
    producers = [json.loads(p["metadata/flag"]) for _,p in nodes.values() if "metadata/flag" in p]
    require(Counter(producers) == Counter(ev["flag"] for ev in r["events"]), (rid,"event producers"))
    for i, seg in enumerate(r["segments"]):
        bay = nodes[f"Bays/Bay{i+1:02}"][1]
        require(json.loads(bay["metadata/label"]) == seg["label"],(rid,"bay label"))
        x,y = xy(bay["position"])
        require((int(x//16),int(y//16)) in terrain,(rid,"unsupported takeoff",i))
        direction = -1 if r["act"] == 6 else 1
        if seg["depth"] or seg["column"] or seg["kind"]=="crosswind":
            vol = nodes[f"Volumes/Volume{i:02}"][1]
            require("metadata/surface_y" in vol,(rid,"volume metadata"))
            if seg["depth"] or seg["column"]:
                height = seg["depth"] or seg["column"]
                require(-2*float(vol["metadata/surface_y"]) == 16*height,(rid,"physical depth/column",i))
        elif seg["gap"] > 0:
            col, row = int(x//16), int(y//16)
            while (col+direction,row) in terrain:
                col += direction
            landing = col+(seg["gap"]+1)*direction,row-seg["rise"]
            require(landing in terrain,(rid,i,seg["label"],"landing geometry",landing))
    return sum(len(v) for v in layers.values()), doors


def reachable(rooms, edges):
    # Independently traverse authored stage and event dependencies from the compiled door records.
    queue = deque([("R01",0,"去程")])
    seen = set()
    reached = set()
    while queue:
        rid, stage, phase = queue.popleft()
        state = rid, stage, phase
        if state in seen:
            continue
        seen.add(state)
        reached.add(rid)
        if rid == "SEA":
            continue
        room = rooms[rid]
        if stage < 4 and room["grant"] == GIFTS[stage+1]:
            stage += 1
        flags = set()
        for ev in room["events"]:
            if ev["stage"] <= stage and set(ev["requires"]) <= flags:
                flags.add(ev["flag"])
        for edge in edges[rid]:
            if edge["phase"] == phase and edge["stage"] <= stage and set(edge["requires"]) <= flags:
                queue.append((edge["to"],stage,"归途" if edge["to"]=="R27" else phase))
    require(reached == set(IDS+["SEA"]), ("unreachable",set(IDS+["SEA"])-reached))


def verify():
    project = (ROOT/"project.godot").read_text()
    for token in ('run/main_scene="res://scenes/main.tscn"', 'physics_ticks_per_second=60',
                  'AudioManager="*res://scripts/audio_manager.gd"'):
        require(token in project, token)
    bp = read_json(SNAPSHOT)
    rooms = {r["id"]:r for r in bp["rooms"]}
    require(list(rooms) == IDS and len(bp["rooms"])==30, "R01–R30")
    require({p.name for p in (ROOT/"scenes/rooms").glob("*.tscn")} == {i+".tscn" for i in IDS}, "room files")
    local = ROOT/SNAPSHOT
    source = AUTHORING if AUTHORING.is_file() else local
    require(source.read_bytes() == local.read_bytes(), "Blueprint snapshot is stale; run the compiler.")
    cfg = read_json("assets/data/physics_calibrated.json")
    require((cfg["tile_px"],cfg["simulation_hz"]) == (16,60) == (bp["tile_px"],bp["simulation_hz"]), "calibration")
    refs = check_links()
    audio = check_audio(bp)
    atlas = atlas_catalog()
    incoming = {i:set() for i in IDS+["SEA"]}
    for r in rooms.values():
        for e in r["exits"]:
            incoming[e["to"]].add((r["id"],e["phase"],e["route"]))
    counts, edges = 0, {}
    for rid, r in rooms.items():
        nodes = scene_nodes(ROOT/"scenes/rooms"/(rid+".tscn"))
        cells, edges[rid] = verify_scene(r, nodes, atlas, incoming)
        counts += cells
    reachable(rooms,edges)
    require(sum(r["economy"]["oranges"] for r in rooms.values())==9,"nine oranges")
    shrines = Counter(r["economy"]["altar_id"] for r in rooms.values() if r["economy"]["altar_id"])
    require(shrines == {"STOMACH":2,"LUNG":2,"HEART":2},"three paired altars")
    digest = hashlib.sha256()
    with TemporaryDirectory(dir=ROOT,prefix=".rebuild-") as tmp:
        rebuild = Path(tmp)
        (rebuild/".gdignore").touch()
        for pass_number, input_file in enumerate([source,local]):
            out = rebuild/str(pass_number)
            compile_world(input_file, out)
            generated = sorted(p.relative_to(out) for p in out.rglob("*") if p.is_file())
            require(len(generated)==31,"compiler output set")
            for path in generated:
                contents = (out/path).read_bytes()
                require(contents==(ROOT/path).read_bytes(), f"Stale compiled output: {path}")
                if not pass_number:
                    digest.update(contents)
    total = sum(map(len,edges.values()))
    print(f"STATIC_30_WORLD_PASS | 30 rooms + SEA | {total} directed exits | {counts} native cells | "
          f"{refs} resource references | {audio} audio clips | 9 oranges / 3 paired altars\n"
          f"2 clean rebuilds match shipped bytes | SHA-256 {digest.hexdigest()}", flush=True)


def run_engine(executable):
    binary = shutil.which(executable) or str(Path(executable).expanduser().resolve())
    if not Path(binary).is_file() and executable=="godot":
        binary = str(Path.home()/"Applications/Godot-4.4.1.app/Contents/MacOS/Godot")
    if not (ROOT/".godot").exists():
        # Warm up .godot/imported on a fresh checkout so custom project fonts load cleanly on the checked import.
        warm = subprocess.run([binary,"--headless","--audio-driver","Dummy","--path",str(ROOT),"--import"],
                              cwd=ROOT, timeout=180, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              text=True, errors="replace")
        if warm.returncode in (-6,134):
            raise RuntimeError("Godot SIGABRT; run --godot from a host terminal with the macOS GUI session.")
    for args in (["--import"],["--script","res://tests/verify_30_rooms.gd"]):
        # Keep logs local. On macOS the headless binary still needs an Aqua launch context.
        work = ROOT/".acceptance"
        work.mkdir(exist_ok=True)
        (work/".gdignore").touch()
        log = work/("import.log" if args[0]=="--import" else "physics.log")
        result = subprocess.run([binary,"--headless","--audio-driver","Dummy","--path",str(ROOT),
                                 "--log-file",str(log),*args], cwd=ROOT, timeout=180,
                                stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,errors="replace")
        print(result.stdout,end="")
        if result.returncode in (-6,134):
            raise RuntimeError("Godot SIGABRT; run --godot from a host terminal with the macOS GUI session.")
        require(result.returncode==0, ("Godot exit",result.returncode,log))
        reports = result.stdout + (log.read_text(errors="replace") if log.exists() else "")
        require(not re.search(r"(?:SCRIPT ERROR|ERROR):|leaked|resources still in use|orphan.*RID",
                              reports,re.I),f"Godot reported an error or leak: {log}")
        if args[0]=="--script":
            require("GODOT_30_ROOMS_PASS" in result.stdout.splitlines(),"Missing engine completion marker")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot",nargs="?",const="godot",metavar="EXECUTABLE")
    opts = parser.parse_args()
    try:
        verify()
        if opts.godot:
            run_engine(opts.godot)
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.TimeoutExpired) as exc:
        sys.exit(f"Validation failed: {exc}")
