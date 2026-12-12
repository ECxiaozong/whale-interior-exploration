from copy import deepcopy

from build_tiled_world import SETS, FIRST, VERSION, prop
from dress_room import dress_document
from tiled_object_geometry import properties, terrain_tint
from validate_room_design import SIZES

from . import storage
from .entities import Entities
from .tiles import Tiles, WALL, FLOW, MATERIALS, FLUIDS


class Room(Entities):
    def __init__(self, rid, new=None):
        self.rid = rid
        self.path = storage.room_path(rid)
        self.file = storage.Document(self.path, new)
        self.data = self.file.data
        meta = properties(self.data)
        self.act = meta["act"]
        if meta["id"] != rid or (rid.startswith("A") and self.act != int(rid[1])):
            raise ValueError(f"{rid} 文件名与地图属性不符")
        self.tiles = Tiles(self.path, self.data)

    @classmethod
    def create(cls, rid, size=(32, 18), fill="hard", camera=None):
        path = storage.room_path(rid)
        if not rid.startswith(("A3_", "A4_", "A5_", "A6_")) or size not in SIZES:
            raise ValueError(f"只在第三至六幕新建，支持房型 {sorted(SIZES)}")
        act = int(rid[1])
        w, h = size
        defaults = properties(storage.read(path.with_name(f"A{act}_01.tmj")))
        camera = camera or ("lock" if size == (32, 18) else "follow")
        if camera not in ({"lock", "auto"} if size == (32, 18) else {"auto", "follow", "snap"}):
            raise ValueError("镜头模式与房型不符")
        meta = dict(id=rid, act=act, bgm_track=defaults["bgm_track"], shader_id=defaults["shader_id"],
                    mirror_y=-1, camera_mode=camera)
        layers = [dict(id=i, name=name, type="tilelayer", width=w, height=h, x=0, y=0,
                       visible=True, opacity=1, data=[0]*(w*h)) for i, name in enumerate((WALL, FLOW), 1)]
        layers[0]["tintcolor"] = terrain_tint(meta)
        layers.append(dict(id=3, name="机关与实体", type="objectgroup", visible=True, opacity=1,
                           x=0, y=0, draworder="topdown", objects=[]))
        doc = dict(**VERSION, type="map", width=w, height=h, tilewidth=16, tileheight=16,
                   orientation="orthogonal", renderorder="right-down", infinite=False, compressionlevel=-1,
                   nextobjectid=1, nextlayerid=4, layers=layers,
                   properties=[prop(k, v) for k, v in meta.items()],
                   tilesets=[dict(firstgid=g, source=f"../../tilesets/{s}.tsj") for g, s in zip(FIRST, SETS)])
        room = cls(rid, doc)
        room.fill(fill)
        return room

    def fill(self, material):
        self.paint(material, 0, 0, self.tiles.w, self.tiles.h)

    def paint(self, material, x, y, w, h):
        self.tiles.apply(WALL, dict.fromkeys(self.tiles.rect(x, y, w, h), MATERIALS.index(material)))

    def carve(self, x, y, w, h):
        self.paint("air", x, y, w, h)

    def water(self, x, y, w, h, fluid="water"):
        self.tiles.apply(FLOW, dict.fromkeys(self.tiles.rect(x, y, w, h), FLUIDS.index(fluid)))

    def stamp(self, text, x=0, y=0):
        self.tiles.stamp(text, x, y)

    def dress(self, recipe=None, *, rebuild=False):
        doc = deepcopy(self.data)
        result = dress_document(doc, self.path, recipe, rebuild=rebuild)
        self.tiles = Tiles(self.path, doc)
        self.data = self.file.data = doc
        return result

    def save(self, *, dry_run=False, detail=False, intent=None, polish=False):
        if self.path != storage.room_path(self.rid):
            raise ValueError('不能跨沙盒保存房间，请在原作用域内保存')
        self.check_links()
        from .world import check_doors, world
        check_doors(self, world().data["maps"])
        from .intent import documents
        return storage.save_all(self.file, *documents(self, intent), dry_run=dry_run, detail=detail, polish=polish)
