"""Tiled 对象图与玩法矩形之间的像素坐标换算。"""
import json

MECHANISM_TILESET = "常用机关.tsj"
ACT_TINTS = dict(zip(range(2, 7), ("#4dff52", "#a8f0ff", "#ff5e7a", "#c48aff", "#ffd26a")))


def temple_realm(settings):
    """单界神殿不画镜轴，但和双界共用神殿材质与背景。"""
    realm = settings.get("act5_realm")
    if settings.get("act") == 5 and settings.get("visual_theme") != "frutiger_aero" and realm in ("upper", "lower"):
        return realm
    return None


def temple_axis_px(settings, water_y=-1):
    """与 Godot 的 mirror_y_px 一致。双界场景与翻面机关可独立启用。"""
    if settings.get("act") != 5 or settings.get("visual_theme") == "frutiger_aero":
        return -1
    axis = int(settings.get("mirror_y", -1))
    if axis < 0:
        return water_y
    return axis * 16 if 0 < axis <= 40 else axis


def hard_wall_style(raw, arch_first):
    """硬骨的编辑器外观，两个建筑面板共用格位。镜殿实机另用上下两张材质图。"""
    gid = int(raw) & 0x0FFFFFFF
    if arch_first is None or not arch_first <= gid < arch_first + 400:
        return "legacy"
    tile = (gid - arch_first) % 200
    return "beam" if tile >= 100 else "rock" if tile % 20 < 10 else "stone"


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


def ensure_tile_range(owner, doc, name, local_id):
    """只在要写入的图块会落入下一套图集时搬迁。模板的局部 GID 不随地图搬迁。"""
    refs = doc["tilesets"]
    ref = next((r for r in refs if r["source"].split("/")[-1] == name), None)
    if ref is not None:
        first = ref["firstgid"]
        stop = min((r["firstgid"] for r in refs if r["firstgid"] > first), default=0x10000000)
        if first + local_id < stop:
            return first

    end = 1
    for other in refs:
        if other is ref:
            continue
        sheet = read_object_data(owner.parent / other["source"])
        size = max(sheet.get("tilecount", 0), max((t["id"] + 1 for t in sheet.get("tiles", [])), default=0))
        end = max(end, other["firstgid"] + size)
    if ref is None:
        refs.append(dict(firstgid=end, source="../../tilesets/" + name))
        return end

    def remap(gid):
        return gid + end - first if first <= (gid & 0x0fffffff) < stop else gid

    # 不依赖机关类型清单。未登记预览的对象和装饰层也可能引用这套图集。
    def move(layers):
        for layer in layers:
            for obj in layer.get("objects", []):
                if "gid" in obj:
                    obj["gid"] = remap(obj["gid"])
            if "data" in layer:
                layer["data"] = [remap(gid) for gid in layer["data"]]
            move(layer.get("layers", []))

    move(doc["layers"])
    ref["firstgid"] = end
    refs.sort(key=lambda item: item["firstgid"])
    return end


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
