"""按地图自身的 firstgid、图块属性和 Wang 集局部接边。"""
from dress_room import OFFSETS, canonical
from inspect_rooms import TERRAIN_CHAR, FLUID_CHAR
from tiled_object_geometry import properties, map_bindings
from .storage import read

WALL = "地形墙体"
FLOW = "流体与风道"
MATERIALS = ("air", "hard", "brittle", "flesh", "slime", "oneway", "tooth", "hard_smooth", "low_plank", "membrane")
MEMBRANE = MATERIALS.index("membrane")  # 编辑用，游戏内仍为上沿台 5
FLUIDS = ("none", "water", "acid", "up", "left", "right", "mirror")
SYMBOLS = {"v": (MEMBRANE, 0), ".": (0, 0), "_": (8, 0), **{c: (k, 0) for k, c in TERRAIN_CHAR.items()},
           **{c: (0, k) for k, c in FLUID_CHAR.items()}}


class Tiles:
    def __init__(self, path, doc):
        self.w, self.h = doc["width"], doc["height"]
        self.layers = {l["name"]: l for l in doc["layers"]}
        self.kinds = {WALL: {0: 0}, FLOW: {0: 0}}
        self.defaults = {WALL: {0: 0}, FLOW: {0: 0}}
        self.variants = {}
        self.doc, self.path = doc, path
        self.drop_gids = set()
        for first, sheet in map_bindings(path, doc):
            if sheet.stem not in ("墙面2x2材质", "流体与风道", "鲸腔建筑与中景", "双向瓣膜",
                                  "墙面2x2材质_第五幕表界", "墙面2x2材质_第五幕里界", "第五幕双界单向平台"):
                continue
            ts = read(sheet)
            for tile in ts["tiles"]:
                for layer, key in ((WALL, "terrain_kind"), (FLOW, "fluid_kind")):
                    kind = properties(tile).get(key)
                    if kind is None:
                        continue
                    gid = first + tile["id"]
                    self.kinds[layer][gid] = kind
                    if properties(tile).get("drop_through") is True:
                        self.drop_gids.add(gid)
                    elif sheet.stem != "鲸腔建筑与中景":
                        self.defaults[layer].setdefault(kind, gid)
            if sheet.stem == "墙面2x2材质":
                for group in ts["wangsets"]:
                    for tile in group["wangtiles"]:
                        gid = first + tile["tileid"]
                        kind = self.kinds[WALL][gid]
                        if kind in (1, 2, 3, 4, 6):
                            mask = sum(v << bit for bit, v in enumerate(tile["wangid"]))
                            self.variants[kind, mask] = gid
            if sheet.stem == "流体与风道":
                # 与 extensions/wall_edges.mjs 保持一致，水面/水下、酸面/酸下。
                self.water = {(1, False): first, (1, True): first + 4,
                              (2, False): first + 5, (2, True): first + 9}
        self.grid = {}
        for name in (WALL, FLOW):
            layer = self.layers[name]
            if len(layer["data"]) != self.w * self.h:
                raise ValueError(f"{name} 尺寸不符")
            self.grid[name] = [self.kinds[name][v & 0x0fffffff] for v in layer["data"]]

    def can_drop(self, i):
        return (self.layers[WALL]["data"][i] & 0x0fffffff) in self.drop_gids

    def membrane_gid(self):
        if not self.drop_gids:
            first = 1
            for base, sheet in map_bindings(self.path, self.doc):
                ts = read(sheet)
                size = max(ts.get("tilecount", 0), max((t["id"]+1 for t in ts.get("tiles", [])), default=0))
                first = max(first, base + size)
            source = "../../tilesets/双向瓣膜.tsj"
            if not (self.path.parent / source).is_file():
                raise ValueError(f"缺失 {source}")
            self.doc["tilesets"].append(dict(firstgid=first, source=source))
            self.drop_gids.add(first)
            self.kinds[WALL][first] = 5
        return min(self.drop_gids)

    def platforms(self):
        for y in range(self.h):
            x = 0
            while x < self.w:
                i = y*self.w+x
                kind = self.grid[WALL][i]
                start = x
                x += 1
                if kind not in (5, 8):
                    continue
                drop = self.can_drop(i)
                while x < self.w and self.grid[WALL][y*self.w+x] == kind and self.can_drop(y*self.w+x) == drop:
                    x += 1
                yield dict(x=start, y=y, width=x-start, material="membrane" if drop else MATERIALS[kind])

    def rect(self, x, y, w, h):
        if not (0 <= x < x+w <= self.w and 0 <= y < y+h <= self.h):
            raise ValueError(f"矩形 {x},{y},{w},{h} 超出 {self.w}×{self.h} 或尺寸无效")
        return [j*self.w+i for j in range(y, y+h) for i in range(x, x+w)]

    def neighbors(self, i):
        x, y = i % self.w, i // self.w
        for dx, dy in OFFSETS:
            yield (y+dy)*self.w+x+dx if 0 <= x+dx < self.w and 0 <= y+dy < self.h else None

    def apply(self, name, patch):
        grid, layer = self.grid[name], self.layers[name]
        dirty = {i for i, k in patch.items()
                 if (MEMBRANE if name == WALL and self.can_drop(i) else grid[i]) != k}
        if not dirty:
            return
        if layer.get("locked"):
            raise ValueError(f"{name} 图层已锁定")
        update = set(dirty)
        for i in dirty:
            new_kind = 5 if patch[i] == MEMBRANE else patch[i]
            if new_kind == grid[i]:  # 仅切换下穿规则，无须重刷邻墙。
                continue
            grid[i] = new_kind
            if name == WALL:
                update.update(j for j in self.neighbors(i) if j is not None)
            elif i+self.w < len(grid):
                update.add(i+self.w)
        for i in update:
            kind = grid[i]
            old = layer["data"][i]
            if name == WALL and patch.get(i) == MEMBRANE:
                layer["data"][i] = self.membrane_gid()
                continue
            gid = self.defaults[name][kind]
            if name == WALL and kind in (1, 2, 3, 4, 6):
                # 不覆盖邻格的精装墙、手工翻转图块。
                if i not in dirty and old not in self.variants.values():
                    continue
                mask = sum(1 << bit for bit, j in enumerate(self.neighbors(i))
                           if j is None or kind == grid[j] or (kind <= 2 and grid[j] in (1, 2)))
                gid = self.variants.get((kind, canonical(mask)), gid)
            elif name == FLOW and kind in (1, 2):
                gid = self.water[kind, i >= self.w and grid[i-self.w] == kind]
            elif i not in dirty:
                continue
            layer["data"][i] = gid

    def stamp(self, text, x, y):
        rows = text.splitlines()
        if not rows or any(len(row) != len(rows[0]) for row in rows):
            raise ValueError("ASCII 必须为非空等宽矩形")
        indices = self.rect(x, y, len(rows[0]), len(rows))
        cells = {}
        for i, char in zip(indices, "".join(rows)):
            if char == " ":
                continue
            if char not in SYMBOLS:
                raise ValueError(f"未知字符 {char!r} @({i%self.w},{i//self.w})")
            cells[i] = SYMBOLS[char]
        for index, layer in enumerate((WALL, FLOW)):
            self.apply(layer, {i: pair[index] for i, pair in cells.items()})
