"""The 39-column, 8-neighbor atlas layout used by js/autotile.js."""
from wf_project import SOLID

ATLAS_COLS = 39
WALL_OFFSETS = {
    "tl": 0, "top": 1, "tr": 2, "left": 39, "single": 1, "right": 41,
    "bl": 78, "bottom": 79, "br": 80, "inTL": 117, "inTR": 118,
    "inBL": 156, "inBR": 157,
}
EDGES = {
    (False, True, True, True): "left",
    (True, False, True, True): "right",
    (True, True, False, True): "top",
    (True, True, True, False): "bottom",
    (False, True, False, True): "tl",
    (True, False, False, True): "tr",
    (False, True, True, False): "bl",
    (True, False, True, False): "br",
}
TILE_SLOTS = {"S": "soft_wall", "H": "hard_wall", "-": "oneway", "B": "breakable"}


def tile_at(terrain, x, y):
    if 0 <= y < len(terrain) and 0 <= x < len(terrain[y]):
        return terrain[y][x]
    return None


def wall_variant(tile, x, y):
    def solid(dx, dy):
        return tile(x + dx, y + dy) in SOLID

    neighbors = tuple(solid(dx, dy) for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)])
    if all(neighbors):
        missing = [name for dx, dy, name in [
            (-1, -1, "inBR"), (1, -1, "inBL"), (-1, 1, "inTR"), (1, 1, "inTL"),
        ] if not solid(dx, dy)]
        if not missing:
            return "inside"
        if len(missing) == 1:
            return missing[0]
    return EDGES.get(neighbors, "single")


def atlas_chip(terrain, x, y, char, tile=None):
    if tile is None:
        def tile(col, row):
            return tile_at(terrain, col, row)
    if char == "-":
        left = tile(x - 1, y) == "-"
        right = tile(x + 1, y) == "-"
        return 8 * ATLAS_COLS + (2 if left and not right else 0 if right and not left else 1)
    variant = wall_variant(tile, x, y)
    return 1 if variant == "inside" else ATLAS_COLS + (6 if char == "H" else 0) + WALL_OFFSETS[variant]
