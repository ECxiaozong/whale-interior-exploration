"""Tiled 对象图与玩法矩形之间的像素坐标换算。"""
import json

MECHANISM_TILESET = "常用机关.tsj"
ACT_TINTS = dict(zip(range(2, 7), ("#4dff52", "#a8f0ff", "#ff5e7a", "#c48aff", "#ffd26a")))


def terrain_tint(settings):
    if settings.get("visual_theme") == "frutiger_aero":
        return "#70f5ff"
    return ACT_TINTS.get(settings.get("act"))


def properties(obj):
    return {item["name"]: item["value"] for item in obj.get("properties", [])}


def read_object_data(path):
    return json.loads(path.read_text(encoding="utf-8"))

def body_geometry(obj, tile=None):
    """Decode into a top-left body rectangle, including scaled or flipped tile objects."""
    x, y, w, h = (obj[key] for key in ("x", "y", "width", "height"))
    raw_gid = int(obj.get("gid", 0))
    if tile:
        props = properties(tile)
        art_w, art_h = tile["imagewidth"], tile["imageheight"]
        body_w, body_h = props.get("body_width", art_w), props["body_height"]
        left, bottom = props.get("body_left_offset", 0), props.get("body_bottom_offset", 0)
        sx, sy = w / art_w, h / art_h
        if raw_gid & 0x80000000:
            x += (art_w + left - body_w) * sx
        else:
            x -= left * sx
        if raw_gid & 0x40000000:
            offset_y = tile.get("_tile_offset_y", 5)
            y += offset_y + (offset_y + bottom + body_h - art_h) * sy
        else:
            y -= bottom * sy
        w, h = body_w * sx, body_h * sy
    return dict(x=x, y=y - h if raw_gid & 0x0fffffff else y, width=w, height=h)


def tile_geometry(body, tile):
    props = properties(tile)
    sx = body["width"] / props.get("body_width", tile["imagewidth"])
    sy = body["height"] / props["body_height"]
    # Invert the same anchor rules used by body_geometry, including overhang on flips.
    image = dict(x=0, y=0, width=tile["imagewidth"] * sx, height=tile["imageheight"] * sy)
    offset = body_geometry(image | {"gid": int(body.get("gid", 0)) | 1}, tile)
    return image | {"x": body["x"] - offset["x"], "y": body["y"] - offset["y"]}


def map_bindings(owner, doc):
    return [(ref.get("firstgid", 1), (owner.parent / ref["source"]).resolve())
            for ref in doc.get("tilesets") or []]


def resolve_object(owner, instance, bindings):
    base = {}
    template_binding = []
    if instance.get("template"):
        path = owner.parent / instance["template"]
        template = read_object_data(path)
        base = template["object"]
        if "tileset" in template:
            template_binding = [(template["tileset"]["firstgid"],
                                 (path.parent / template["tileset"]["source"]).resolve())]
    obj = base | instance
    if instance.get("class") and not instance.get("type"):
        obj["type"] = instance["class"]
    tile = None
    gid = int(obj.get("gid", 0)) & 0x0fffffff
    if gid:
        sets = bindings if "gid" in instance else template_binding
        first, path = max((entry for entry in sets if entry[0] <= gid), default=(0, None))
        if path is not None and path.name == MECHANISM_TILESET:
            sheet = read_object_data(path)
            tile = next(t for t in sheet["tiles"] if t["id"] == gid - first)
            tile = dict(tile, _tile_offset_y=(sheet.get("tileoffset") or {}).get("y", 0))
            obj.setdefault("width", tile["imagewidth"])
            obj.setdefault("height", tile["imageheight"])
    return obj, properties(base) | properties(instance), tile
