#!/usr/bin/env python3
"""Compile the D.1 side sections to native Godot 4.4 TileMapLayer scenes."""
import argparse
import base64
import json
import os
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = Path("data/rooms_blueprint.json")
ACTS = ("act1_mouth", "act2_stomach", "act3_lung", "act4_heart", "act5_brain", "act6_requiem")
SPIRITS = ("octopus", "puffer", "shrimp")
TILE = 16
MAT = {"#": (0, 0), ":": (10, 0), "=": (0, 5), "%": (10, 5)}
TILES = "assets/environment/tilesets/wall_2x2_tileset.tres"


def literal(value):
    return json.dumps(value, ensure_ascii=False, separators=(", ", ": "))


def vec(x, y):
    return f"Vector2({x}, {y})"


class Scene:
    def __init__(self):
        self.resources = {}
        self.shapes = {}
        self.nodes = []

    def resource(self, kind, path):
        key = (kind, path)
        if key not in self.resources:
            self.resources[key] = f"r{len(self.resources)}"
        return f'ExtResource("{self.resources[key]}")'

    def script(self, name):
        return self.resource("Script", f"scripts/{name}.gd")

    def node(self, name, node_type, parent=".", groups=(), instance=None, **props):
        attrs = [f'name="{name}"']
        if node_type:
            attrs.append(f'type="{node_type}"')
        if parent is not None:
            attrs.append(f'parent="{parent}"')
        if groups:
            attrs.append(f'groups={literal(groups)}')
        if instance:
            attrs.append("instance=" + instance)
        self.nodes.append("[node " + " ".join(attrs) + "]\n" +
                          "".join(f"{k} = {v}\n" for k, v in props.items()))

    def shape(self, parent, w, h, **props):
        key = (w, h)
        label = self.shapes.setdefault(key, f"box{len(self.shapes)}")
        self.node("Shape", "CollisionShape2D", parent, shape=f'SubResource("{label}")', **props)

    def art(self, parent, kind, **props):
        self.node("Art", "Sprite2D", parent, script=self.script("prop"), kind=literal(kind), **props)

    def render(self):
        lines = [f'[gd_scene load_steps={len(self.resources)+len(self.shapes)+1} format=3]\n']
        lines.extend(f'[ext_resource type="{kind}" path="res://{path}" id="{label}"]'
                     for (kind, path), label in self.resources.items())
        lines.append("")
        for (w, h), label in self.shapes.items():
            lines.append(f'[sub_resource type="RectangleShape2D" id="{label}"]\nsize = {vec(w, h)}\n')
        return "\n".join(lines + self.nodes)


def terrain_layer(scene, name, cells, solid=True):
    packed = bytearray(2)  # version 0 followed by 12-byte MapCell records
    for (x, y), material in sorted(cells.items(), key=lambda it: it[0][::-1]):
        if material in MAT:
            ox, oy = MAT[material]
            # Select the exposed edge in the original 3x3 patch of each atlas quadrant.
            ax = 0 if (x-1, y) not in cells else 2 if (x+1, y) not in cells else 1
            ay = 0 if (x, y-1) not in cells else 2 if (x, y+1) not in cells else 1
            tile = (0, ox+ax, oy+ay, 0)
        else:
            tile = (1, 0, int(material == "~"), 0)
        packed.extend(struct.pack("<hhHHHH", x, y, *tile))
    data = base64.b64encode(packed).decode()
    scene.node(name, "TileMapLayer", groups=["safe_floor"] if solid else [],
               material=scene.resource("ShaderMaterial", "assets/accessibility/terrain_pattern.tres"),
               tile_set=scene.resource("TileSet", TILES),
               tile_map_data=f'PackedByteArray("{data}")',
               collision_enabled=literal(solid))


def marker(scene, name, x, feet, role, label, art=None, group=None, **meta):
    parent = "Stations"
    scene.node(name, "Area2D", parent, groups=[group] if group else [],
               position=vec(x, feet-8), collision_layer=32, collision_mask=16,
               script=scene.script("station"), role=literal(role), caption=literal(label),
               **{f"metadata/{k}": v for k, v in meta.items()})
    path = f"{parent}/{name}"
    scene.shape(path, 14, 18)
    if art:
        scene.art(path, art)
    return path


def environment(scene, room):
    w, h = (n*TILE for n in room["size"])
    act = room["act"]
    folder = "assets/environment/parallax/" + ACTS[act-1]
    scene.node("Interior", "Node2D", texture_filter=1)
    # With unit vertical scroll the artwork spans the complete playable height,
    # even at the top of a shaft. Horizontal repeats match the scaled plate.
    scale = h/180
    for i, (layer, speed) in enumerate(zip(("Far", "Mid", "Near"), (0.14, 0.36, 0.7))):
        scene.node(layer, "Parallax2D", "Interior", z_index=-30+i,
                   scroll_scale=vec(speed, 1), repeat_size=vec(320*scale, 0), repeat_times=3)
        scene.node("Plate", "Sprite2D", "Interior/"+layer, centered="false", scale=vec(scale, scale),
                   texture=scene.resource("Texture2D", f"{folder}/bg_{layer.lower()}.png"))
    if act == 5:
        scene.node("Gaze", "Parallax2D", "Interior", z_index=-26, scroll_scale=vec(0.16, 1))
        scene.node("AbyssEye", "Node2D", "Interior/Gaze", position=vec(208,h-164),
                   script=scene.script("abyss_eye"))
        for part in ("Socket", "Pupil"):
            scene.node(part, "Sprite2D", "Interior/Gaze/AbyssEye",
                       texture=scene.resource("Texture2D", f"{folder}/abyss_eye_{part.lower()}.png"))
    scene.node("Ecology", "Node2D", z_index=-5, modulate="Color(0.78, 0.88, 0.91, 0.85)")
    species = ("jellyfish", "bone_crab", "phosphor", "bubble_column")
    for i in range(3):
        index = (int(room["id"][1:])+i) % len(species)
        anim = species[index]
        y = h-24 if anim == "bone_crab" else h-80-16*i
        scene.node("Creature"+str(i), "AnimatedSprite2D", "Ecology",
                   position=vec(w*(2+3*i)//10, y),
                   sprite_frames=scene.resource("SpriteFrames","assets/npc/ambient_creatures/ambient_creatures.tres"),
                   animation=literal(anim), autoplay=literal(anim))
    if room["id"] == "R26":
        scene.node("Mirror", "Node2D", position=vec(int(w*.58), h-96), z_index=-2,
                   script=scene.script("mirror_tableau"))
        for i, animal in enumerate(SPIRITS):
            for label, anim, y in (("Spirit", "idle", -22), ("Remains", "skeleton_idle", 22)):
                scene.node(label+animal.title(), "AnimatedSprite2D", "Mirror", position=vec((i-1)*48,y),
                           flip_v=literal(y>0), sprite_frames=spirit_frames(scene, animal),
                           animation=literal(anim), autoplay=literal(anim))
    if room["id"] in ("R27", "R28", "R29"):
        animal = SPIRITS[int(room["id"][1:])-27]
        scene.node("Holdout", "AnimatedSprite2D", visible="false", z_index=7,
                   sprite_frames=spirit_frames(scene, animal), animation=literal("hold_boss"))


def spirit_frames(scene, animal):
    return scene.resource("SpriteFrames", f"assets/npc/spirits_and_skeletons/{animal}_spirit.tres")


def measured_course(scene, room, cells, fluid):
    """Reserve a continuous lower inspection walk. The numbered upper bays use exact spans."""
    w, h = room["size"]
    segments = room["segments"]
    widths = [max(4, s["gap"]+max(4, 2+s.get("deck", 0)), s.get("shaft", 0)+2,
                  s.get("length", 0)+2, s.get("slide", 0)+s.get("near", 0)+3)
              for s in segments]
    free = w - 6 - sum(widths)
    if free < 0:
        raise ValueError(f"{room['id']}: measured bays exceed room width")
    cursor = 3
    finishes = []
    for i, (s, width) in enumerate(zip(segments, widths)):
        width += free//len(segments) + int(i < free % len(segments))
        x = cursor
        cursor += width
        # Return side-sections run from right to left.
        def column(offset):
            u = x + offset
            return w-1-u if room["act"] == 6 else u

        def ledge(start, count, row, mat):
            for j in range(start, start+count):
                cells[column(j), row] = mat

        kind, mat = s["kind"], room["material"]
        gap, rise, depth = s["gap"], s["rise"], s["depth"]
        base = max(h-6, depth + max(0, rise) + 2)
        source_y = base - max(0, -rise)
        if depth:
            source_y = base - depth
        start = max(1, (width - gap - 2)//2)
        if "deck" in s:
            start = width-s["deck"]-gap-1
        landing = start + gap + 1
        dock = 0
        finish = width-2
        finish_y = source_y-rise
        if depth:
            # Dry lips, independent liquid volumes and a solid bottom. Leave the
            # water column open, including the launch path above a breach.
            finish = width-1
            pool_start, pool_end = 1, width-2
            for j in range(pool_start, pool_end+1):
                for row in range(source_y, base):
                    fluid[column(j), row] = "~" if kind == "acid" else "w"
                ledge(j, 1, base, mat)
            ledge(0, 1, source_y, mat)
            ledge(width-1, 1, source_y, mat)
            if kind == "breach":
                finish = pool_end
                one_way(scene, f"Breach{i}", column(finish), source_y-rise)
            elif kind == "acid":
                if room["id"] == "R09":
                    dock = -1
                    ledge(-2, 2, source_y, mat)
                    scene.node("Salt", "CharacterBody2D", "Mechanisms", groups=["bone_box"],
                               position=vec(column(0)*TILE+8, source_y*TILE-8),
                               collision_layer=1, collision_mask=31)
                    scene.shape("Mechanisms/Salt", 15.9, 15.9)
                    scene.art("Mechanisms/Salt", "salt")
                for j in range(3, pool_end+1, 3):
                    one_way(scene, f"Raft{i}_{j}", column(j), source_y)

            left = min(column(pool_start), column(pool_end))*TILE
            volume(scene, i, "acid" if kind == "acid" else "water", left, source_y*TILE,
                   (pool_end-pool_start+1)*TILE, depth*TILE)
        elif s["column"]:
            ledge(0, width, base, mat)
            finish = 3
            ledge(finish, min(2, width-finish), base-rise, mat)
            left = min(column(1), column(2))*TILE
            volume(scene, i, "wind", left, (base-s["column"])*TILE,
                   2*TILE, s["column"]*TILE, (0, -s["speed"]))
        elif kind == "z":
            shaft = s["shaft"]
            ledge(0, width, base, "#")
            dock = 1
            finish, finish_y = shaft+1, base-s["wall"]
            for row in range(base-s["wall"], base):
                ledge(0, 1, row, "#")
                ledge(shaft+1, 1, row, "#")
        else:
            ledge(0, start+1, source_y, "#" if kind in ("hard", "l2", "ray") else mat)
            ledge(landing, width-landing, source_y-rise, mat)
            finish = max(landing,width-2)
            for row in range(source_y-rise, source_y-rise+min(s["wall"], max(0, rise))):
                ledge(landing, 1, row, mat)
            if s["wall"] and not rise:
                wall = s.get("surface", "#" if kind == "ray" else mat)
                for row in range(base-s["wall"], base):
                    ledge(width-1, 1, row, wall)
            if kind == "carry" and room["id"] == "R21":
                one_way(scene, "BrittleBone", column(start+1), source_y, brittle=True)
            if kind in ("plates", "carry"):
                box_offset = 2+s["near"] if kind == "plates" else max(0, start-1)
                box_name = f"Box{i}"
                scene.node(box_name, "CharacterBody2D", "Mechanisms", groups=["bone_box"],
                           position=vec(column(box_offset)*TILE+8, source_y*TILE-8),
                           collision_layer=1, collision_mask=31)
                scene.shape("Mechanisms/"+box_name, 15.9, 15.9)
                scene.art("Mechanisms/"+box_name, "bone_crate")
                if kind == "plates":
                    for label, offset in (("A", 1.5), ("B", box_offset+s["slide"])):
                        name = f"Plate{i}{label}"
                        scene.node(name, "Area2D", "Mechanisms", position=vec(column(offset)*TILE+8,
                                   source_y*TILE-1), collision_layer=0, collision_mask=17,
                                   script=scene.script("plate"), caption=literal(label))
                        scene.shape("Mechanisms/"+name, 46 if label == "A" else 14, 4)
            if kind == "crosswind":
                left = min(column(0), column(s["length"]-1))*TILE
                volume(scene, i, "wind", left, (base-2)*TILE, s["length"]*TILE,
                       2*TILE, (s["side_speed"], 0))
        finishes.append((column(finish)*TILE+8, finish_y*TILE))
        pos = column(dock)*TILE + 8
        # The lower dock lets a reviewer enter each measurement from its take-off side.
        scene.node(f"Bay{i+1:02}", "Marker2D", "Bays", position=vec(pos, source_y*TILE),
                   **{"metadata/label": literal(s["label"]), "metadata/index": i})
    return finishes


def one_way(scene, name, col, row, brittle=False):
    path = "Mechanisms/"+name
    props = {"script": scene.script("brittle_bone")} if brittle else {}
    scene.node(name, "StaticBody2D", "Mechanisms", groups=["brittle"] if brittle else ["safe_floor"],
               position=vec(col*TILE+8, row*TILE+2), collision_layer=1, **props,
               **{"metadata/surface": literal("hard_rough")})
    scene.shape(path, 16, 4, one_way_collision="true")
    scene.art(path, "bone_platform", scale=vec(1, 0.35))


def volume(scene, index, group, x, y, w, h, flow=(0, 0)):
    name = f"Volume{index:02}"
    scene.node(name, "Area2D", "Volumes", groups=[group], position=vec(x+w/2, y+h/2),
               collision_layer=32, collision_mask=0, monitoring="false",
               **({"script": scene.script("acid_pool")} if group == "acid" else {}),
               **{"metadata/surface_y": -h/2, "metadata/wind_velocity": vec(*flow)})
    scene.shape("Volumes/"+name, w, h)


def make_room(r):
    sc = Scene()
    w, h = r["size"]
    ground = (h-1)*TILE
    reverse = r["act"] == 6
    material = r["material"]
    sc.node(r["id"], "Node2D", None, script=sc.script("room"), room_id=literal(r["id"]),
            room_size=f"Vector2i({w}, {h})")
    environment(sc, r)
    sc.node("Backdrop", "Polygon2D", z_index=-40,
            polygon=f"PackedVector2Array(0, 0, {w*TILE}, 0, {w*TILE}, {h*TILE}, 0, {h*TILE})",
            color="Color(0.12, 0.17, 0.19, 1)")
    for name in ("Bays", "Volumes", "Mechanisms", "Stations", "Doors", "Entries", "Sketch"):
        sc.node(name, "Node2D")
    # The ASCII side-section is a back-wall relief. The metric section in front
    # is built independently because the blueprint explicitly compresses its ASCII.
    relief = {}
    drawing = r["ascii"]
    cols = max(map(len, drawing))
    prop_symbols = {"^": "fishbone", "b": "bone_crate", "p": "bone_platform", "c": "candle",
                    "*": "spring_plug", "?": "bone_platform"}
    for y, row in enumerate(drawing):
        top = 1 + y*(h-6)//len(drawing)
        bottom = 1 + (y+1)*(h-6)//len(drawing)
        for x, ch in enumerate(row):
            left, right = 1+x*(w-2)//cols, 1+(x+1)*(w-2)//cols
            if ch in MAT or ch in "w~+s":
                ink = {"+": "#", "s": material}.get(ch, ch)
                for xx in range(left, right):
                    for yy in range(top, bottom):
                        relief[xx, yy] = ink
            elif ch in prop_symbols:
                node = f"Glyph{x}_{y}"
                sc.node(node, "Node2D", "Sketch", position=vec((left+right)*8, (top+bottom)*8))
                sc.art("Sketch/"+node, prop_symbols[ch])
    terrain_layer(sc, "SideSection", relief, False)
    # Keep the silhouette behind all interactive objects.
    sc.nodes[-1] += "z_index = -4\nmodulate = Color(0.38, 0.4, 0.48, 0.55)\n"
    cells = {(x, h-1): material for x in range(w)}
    for y in range(h):
        cells[0, y] = cells[w-1, y] = material
    fluid = {}
    finishes = measured_course(sc, r, cells, fluid)
    # Two vertically separated doors on the return fork. A normal jump reaches the upper lip.
    if r["id"] in ("R27", "R28", "R29"):
        cells[1, h-3] = cells[2, h-3] = cells[3, h-3] = "#"
    if any(e["route"].startswith("高路") for e in r["entrances"]):
        cells[w-3,h-4] = cells[w-2,h-4] = "#"
    if fluid:
        terrain_layer(sc, "Liquid", fluid, False)
    terrain_layer(sc, "Terrain", cells)
    sc.node("Grid", "Node2D", script=sc.script("ruler"), z_index=12, visible="false")
    number = int(r["id"][1:])
    for i, edge in enumerate(r["exits"]):
        left = edge["phase"] == "归途" or int(edge["to"][1:]) < number
        high = reverse and edge["lane"] == "高"
        px = (1.6 if left else w-1.6)*TILE
        py = ground-10-(32 if high else 0)
        name = f"Door_{edge['to']}"
        sc.node(name, "Area2D", "Doors", position=vec(px, py), collision_layer=0,
                collision_mask=16, script=sc.script("door"), edge=literal(edge))
        sc.shape("Doors/"+name, 15, 18)
    for e in r["entrances"]:
        # Departing a right-hand room through a revisit door returns to its neighbour's right lip.
        left = not reverse and e["phase"] == "去程" and int(e["from"][1:]) < number
        x = (4.5 if left else w-4.5)*TILE
        if e["route"].startswith("高路"):
            x = (w-2)*TILE
        sc.node("From_"+e["from"], "Marker2D", "Entries", position=vec(x, ground-2-(48 if e["route"].startswith("高路") else 0)),
                **{"metadata/phase": literal(e["phase"]), "metadata/route": literal(e["route"])})
    spawn = (w-4.5 if reverse else 4.5)*TILE
    sc.node("Start", "Marker2D", "Entries", position=vec(spawn, ground-2))
    def at(fraction):
        return int(w*TILE*(1-fraction if reverse else fraction))

    if r["economy"]["oranges"]:
        col = next(row.index("o") for row in drawing if "o" in row)
        # Keep rewards clear of door sensors on very short sketches.
        x = min((w-7)*16, max(7*16, int((col+0.5)*w*TILE/cols)))
        marker(sc, "Orange", x, ground, "orange", "橘子", "orange", "orange")
    if r["economy"]["altar_id"]:
        path = marker(sc, "Altar", at(.32), ground, "altar", r["economy"]["altar"],
                      "altar_blood" if reverse else "altar_white", "altar",
                      altar_id=literal(r["economy"]["altar_id"]))
        sc.node("Spawn", "Marker2D", path, position=vec(0, 7))
    if r["grant"] and r["grant"] != "K17":
        marker(sc, "Gift", at(.44), ground, "grant", r["grant"]+"能力碑", "candle")
    for i, ev in enumerate(r["events"]):
        flag = ev["flag"]
        if flag in ("破脑", "裂齿已破", "终锚脱槽") or r["grant"] == "K17":
            heavy = flag in ("解房", "终锚脱槽")
            name = "Anchor" if heavy else "Target"
            x = at(.58 if heavy or flag=="破脑" else .74)
            sc.node(name, "StaticBody2D", "Stations", groups=["heavy_hatch"] if heavy else [],
                    position=vec(x, ground-10), collision_layer=1, collision_mask=16,
                    **{"metadata/surface": literal("hard_rough"), "metadata/flag": literal(flag)})
            sc.shape("Stations/"+name, 14, 20)
            art = ("heavy_hatch" if r["grant"] == "K17" else "rust_anchor") if heavy else (
                "candle" if flag == "破脑" else "teeth_gate")
            sc.art("Stations/"+name, art)
        else:
            x, feet = at(.62), ground
            if flag == "解房":
                # Require contact with the measured landing of the principal exercise.
                choices = [j for j, seg in enumerate(r["segments"]) if seg["route"] == "主路"]
                j = max(choices or range(len(finishes)), key=lambda j: sum(
                    abs(r["segments"][j][key]) for key in ("gap", "rise", "depth", "column", "wall")))
                if r["id"] == "R02":
                    # Both pools are for observation before puffer is acquired.
                    j = next(j for j in choices if r["segments"][j]["kind"] == "jump")
                x, feet = finishes[j]
            elif flag == "高路机关":
                x, feet = 3.5*TILE, ground-32
            marker(sc, f"Switch{i}", x, feet, "event", flag, "spring_plug",
                   flag=literal(flag))
    sc.node("Player", None, instance=sc.resource("PackedScene", "scenes/player.tscn"),
            position=vec(spawn, ground-2), shrimp_unlocked="false")
    sc.node("Camera", "Camera2D", "Player", zoom=vec(2.25, 2.25), limit_left=0, limit_top=0,
            limit_right=w*TILE, limit_bottom=h*TILE, position=vec(0, -34))
    return sc.render().encode()


def products(raw):
    bp = json.loads(raw)
    ids = [r["id"] for r in bp["rooms"]]
    if ids != [f"R{i:02}" for i in range(1, 31)] or (bp["tile_px"], bp["simulation_hz"]) != (16, 60):
        raise ValueError("Expected R01–R30 at 16 px / 60 Hz")
    result = {Path(f"scenes/rooms/{r['id']}.tscn"): make_room(r) for r in bp["rooms"]}
    result[SNAPSHOT] = raw
    return result


def compile_world(source, output):
    files = products(source.read_bytes())
    for name, contents in files.items():
        target = output/name
        if target.is_file() and target.read_bytes() == contents:
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        tmp = target.with_suffix(target.suffix + f".{os.getpid()}.tmp")
        tmp.write_bytes(contents)
        os.replace(tmp, target)
    return len(files)-1


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT/SNAPSHOT)
    args = parser.parse_args()
    print(f"Compiled {compile_world(args.source, ROOT)} rooms from {args.source}")
