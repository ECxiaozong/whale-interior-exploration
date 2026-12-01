import json
from pathlib import Path

rooms = []


def make(room_id, name, cols, world_x, world_y=0):
    rows = 15
    terrain = [list("." * cols) for _ in range(rows)]
    terrain[0] = terrain[-1] = list("S" * cols)
    for row in terrain:
        row[0] = row[-1] = "S"
    room = {
        "id": room_id,
        "name": name,
        "cols": cols,
        "rows": rows,
        "worldX": world_x,
        "worldY": world_y,
        "terrain": terrain,
        "entities": [],
        "decos": [],
    }
    rooms.append(room)
    return room


def line(room, x, y, width, tile):
    room["terrain"][y][x : x + width] = tile * width


def ent(room, kind, x, y, w=1, h=1, **props):
    entity = {
        "id": f'{room["id"]}_{kind}_{len(room["entities"]) + 1}',
        "type": kind,
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "props": props,
    }
    room["entities"].append(entity)
    return entity


def side_opening(left, right, y):
    for row in range(y, y + 3):
        line(left, left["cols"] - 1, row, 1, ".")
        line(right, 0, row, 1, ".")


def vertical_opening(top, bottom, world_x):
    line(top, world_x - top["worldX"], top["rows"] - 1, 3, ".")
    line(bottom, world_x - bottom["worldX"], 0, 3, ".")


def deco(room, kind, x, y, scale=1, layer="bg"):
    room["decos"].append(
        {
            "id": f'{room["id"]}_{kind}_{len(room["decos"]) + 1}',
            "type": kind,
            "x": x,
            "y": y,
            "scale": scale,
            "layer": layer,
        }
    )


mouth = make("room_01_mouth", "01 口腔", 24, 0)
line(mouth, 1, 12, 22, "S")
line(mouth, 4, 12, 3, "H")
line(mouth, 10, 9, 4, "-")
line(mouth, 15, 6, 7, "H")
ent(mouth, "spawn", 2, 11)
ent(mouth, "teeth", 7, 9, 2, 4, period=2.8, phase=0)
ent(mouth, "candle", 5, 11, lit=False)
deco(mouth, "bg_eye", 11, 3, 3)
deco(mouth, "deco_lamp", 18, 2)

cliff = make("room_02_cliff", "02 断崖", 26, 24)
line(cliff, 0, 12, 10, "S")
for x, y, width in [(3, 10, 7), (6, 8, 4)]:
    for row in range(y, 12):
        line(cliff, x, row, width, "S")
for y in range(1, 6):
    line(cliff, 8, y, 7, "S")
for y in range(8, 12):
    line(cliff, 9, y, 1, "H")
for y in range(11, 14):
    line(cliff, 15, y, 10, "S")
ent(cliff, "spawn", 1, 11)
ent(cliff, "acid", 10, 13, 5, 1, risePerSalt=0, channel="cliff")
ent(cliff, "spike", 13, 12, dir="up")
deco(cliff, "bg_eye", 11, 8, 2)
deco(cliff, "deco_torch", 9, 6)

switches = make("room_03_switches", "03 双开关", 35, 50)
line(switches, 1, 12, 20, "S")
line(switches, 0, 11, 2, "S")
line(switches, 27, 6, 5, "-")
line(switches, 23, 4, 4, "-")
line(switches, 21, 1, 3, "-")
line(switches, 14, 7, 5, "S")
for y in range(9, 14):
    line(switches, 28, y, 6, "S")
ent(switches, "spawn", 4, 11)
ent(switches, "bone_box", 10, 11)
ent(switches, "pressure_plate", 8, 11, channel="G1", delay=1.5)
ent(switches, "pressure_plate", 13, 11, channel="G1", delay=1.5)
ent(switches, "gate", 16, 8, 1, 4, channel="G1", requireCount=2)
ent(switches, "acid", 21, 11.75, 7, 2.25, risePerSalt=1.5, channel="A1")
ent(switches, "salt_block", 19, 11)
ent(switches, "float_platform", 23, 11, 4, 1, channel="A1")
deco(switches, "deco_mushroom", 6, 11)
deco(switches, "deco_lamp", 20, 3)

wind = make("room_04_wind", "04 风道", 28, 47, -15)
line(wind, 0, 5, 4, "S")
line(wind, 1, 1, 5, "S")
line(wind, 20, 14, 4, "-")
ent(wind, "spawn", 23, 13)
ent(wind, "wind", 14, 8, 10, 6, dir="left", strength=1, active=True, channel="")
ent(wind, "wind", 8, 7, 6, 7, dir="right", strength=1, active=True, channel="")
ent(wind, "wind", 2, 2, 5, 12, dir="up", strength=1, active=False, channel="W1")
ent(wind, "bone_plug", 5, 13, 1, 1, channel="W1")
ent(wind, "acid", 15, 13, 5, 1, risePerSalt=0, channel="wind")
deco(wind, "bg_eye", 12, 3, 2)
deco(wind, "deco_vine", 5, 2)
deco(wind, "deco_torch", 24, 4)

high_spawn = ent(mouth, "spawn", 17, 5)
brain = make("room_05_brain", "05 大脑镜像", 28, 19, -15)
line(brain, 4, 5, 1, "S")
line(brain, 17, 5, 11, "S")
line(brain, 5, 3, 3, "H")
line(brain, 5, 9, 12, "H")
line(brain, 1, 9, 4, "S")
line(brain, 17, 9, 1, "S")
line(brain, 25, 11, 2, "H")
ent(brain, "spawn", 4, 4)
ent(brain, "mirror_line", 1, 7, 26, 1)
ent(brain, "wind", 19, 8, 6, 5, dir="down", strength=1, active=True, channel="")
ent(brain, "exit", 6, 1, 1, 2, toRoom=mouth["id"], toSpawnId=high_spawn["id"], label="口腔高台")
ent(brain, "acid", 18, 13, 9, 1, risePerSalt=0, channel="brain")
deco(brain, "deco_lamp", 3, 3)
deco(brain, "bg_eye", 10, 10, 3)
deco(brain, "deco_torch", 25, 2)

# Each opening clears both terrain rows/columns on the shared seam.
side_opening(mouth, cliff, 9)
side_opening(cliff, switches, 8)
line(cliff, 25, 11, 1, "S")
vertical_opening(wind, switches, 71)
side_opening(brain, wind, 2)
vertical_opening(brain, mouth, 20)
# Keep the wall under the entrance to the return shaft open on the lower tier.
line(brain, 1, 9, 3, ".")
line(mouth, 22, 6, 1, "H")

for room in rooms:
    room["terrain"] = ["".join(row) for row in room["terrain"]]
project = {
    "format": "whaleforge",
    "version": 1,
    "name": "鲸体起始关卡",
    "tileSize": 16,
    "rooms": rooms,
}
output = Path(__file__).resolve().parents[1] / "samples" / "whale-starter.whaleforge.json"
output.write_text(json.dumps(project, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
