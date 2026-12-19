extends "res://scripts/world_room_format.gd"
## Convert Tiled's room-local rectangles and GIDs before the game sees a snapshot.
const LAYER_NAMES := {"地形墙体": "Terrain", "流体与风道": "Fluids", "机关与实体": "Entities", "伪装假墙": "FakeWall", "中景背景墙": "Midground", "前景修饰": "Trim"}
const MECHANISM_TILESET := "常用机关.tsj"

# A native Tiled save may retain only the displayed class on an object.
const ENTITY_CLASSES := {
	"肺息黑雾": "Act3FogBreath", "河豚授能演出": "Act3PufferShrine",
	"肺腔生物风扇": "Act3LungFan", "风道机关水母": "Act3WindJelly",
	"缓归移动机关": "Act3SlowGate", "肺腔跷跷板": "Act3Seesaw",
	"错位倒影控制器": "Act3MirrorV14", "电母首领": "Act3JellyBoss", "搏心乐师": "Act4Pulse",
	"交响乐器碑": "Act4Monolith", "和弦共鸣器": "Act4ChordNode",
	"回声延时器": "Act4EchoRelay", "管风琴音阀": "Act4OrganValve",
	"搏动心肌": "Act4PumpPad", "飞奏骨钟": "Act4PulseBell",
	"出生点": "Spawn", "出口": "ExitDoor", "骨箱": "Crate", "压力板": "Plate", "闸门": "Gate",
	"盐块": "Salt", "酸液浮台": "AcidRaft", "橘子": "Orange", "奇异橘子": "SpecialOrange", "祭坛": "Altar", "尖刺": "Spike",
	"重锚": "HeavyAnchor", "动物灵": "Spirit", "深渊巨眼": "AbyssalEye", "鲸魂触发": "WhaleGhostTrigger",
	"断后门": "HoldoutGate", "镜中桥": "MirrorBridge", "紫烛": "PurpleCandle",
	"装饰与补充物": "DecorProp", "弹性骨栓": "LoosePlug",
	"晶泡跳台": "AeroBubble", "发光水母": "ElectricJelly", "垂吊鮟鱇灯": "AnglerLure",
	"猩红潜伏眼": "LurkingEye", "凝视深渊眼": "GazeEye", "离屏害羞门": "ShyGate", "镜像替身灵": "EchoMimic",
	"交替开关": "ToggleSwitch", "鲸脑翻面拉杆": "ToggleSwitch", "交替方块": "ToggleBlock", "红蓝块": "ToggleBlock",
	"鱼骨刺": "Spike", "装饰物": "DecorProp", "胃酸滴": "Act2AcidDrop", "移动平台": "Act2Platform",
	"向下风（第五幕专用）": "Act5Downwind", "滚动海胆": "RollingUrchin", "海胆（05适用）": "Act5WindUrchin", "海胆(05适用)": "Act5WindUrchin",
	"暗线黑幕区": "DarkPocket", "丁达尔光柱": "Sunbeam",
	"设计备注": "DesignNote", "设计便签": "DesignNote", "备注占位": "DesignNote",
	"钥匙宝箱": "KeyChest", "宝箱": "KeyChest", "钥匙锁门": "KeyDoor", "钥匙门": "KeyDoor",
	"玻璃墙": "GlassWall", "鹈鹕首领": "PelicanBoss", "虾炮吊台": "ShrimpDropPlatform", "荧光飞虫群": "GlowSwarm",
	"配重锚": "CounterweightAnchor", "配重托盘": "CounterweightTray"
}

# Retain parsed documents across polls, but fingerprint every reachable file once per poll.
var map_cache := {}
var asset_cache := {}
var _world_dir := ""

static func relative_file(value: Variant) -> bool:
	return value is String and not value.is_empty() and not value.is_absolute_path()

static func parse_index(bytes: PackedByteArray) -> Dictionary:
	var doc := parse_object(bytes)
	if not doc.get("maps") is Array or doc.maps.is_empty():
		return {}
	for entry in doc.maps:
		if not entry is Dictionary or not relative_file(entry.get("fileName")):
			return {}
		for key in ["x", "y", "width", "height"]:
			if not integer(entry.get(key)):
				return {}
	return doc

static func tileset_ref(owner: String, ref: Variant) -> Dictionary:
	if not ref is Dictionary or not relative_file(ref.get("source")) or not integer(ref.get("firstgid")) or ref.firstgid < 1:
		return {}
	return {"path": owner.get_base_dir().path_join(ref.source).simplify_path(), "first": int(ref.firstgid)}

static func layer_name(layer: Dictionary) -> Variant:
	var kind: Variant = layer.get("class")
	return kind if kind in LAYER_NAMES.values() else LAYER_NAMES.get(layer.get("name"))

static func parse_map_snapshot(file: Dictionary, rel: String) -> Dictionary:
	var map := {} if file.is_empty() else parse_object(file.bytes)
	var sets := []
	if map.get("tilesets") is Array:
		for ref in map.tilesets:
			var binding := tileset_ref(rel, ref)
			if binding.is_empty():
				sets.clear()
				break
			sets.append(binding)
	var templates := {}
	if map.get("layers") is Array:
		for layer in map.layers:
			if not layer is Dictionary or layer_name(layer) != "Entities" or not layer.get("objects") is Array:
				continue
			for obj in layer.objects:
				if obj is Dictionary and relative_file(obj.get("template")):
					templates[obj.template] = rel.get_base_dir().path_join(obj.template).simplify_path()
	return {"file": file, "map": map, "sets": sets, "templates": templates}

func read_asset(path: String, world_dir: String, assets: Dictionary, files: Dictionary) -> Dictionary:
	if not assets.has(path):
		var file := read_file(world_dir.path_join(path).simplify_path())
		files[path] = file
		var parsed: Dictionary = asset_cache.get(path, {})
		if parsed.is_empty() or parsed.file != file:
			parsed = {"file": file, "doc": {} if file.is_empty() else parse_object(file.bytes)}
		assets[path] = parsed
	return assets[path]

func read_dependencies(doc: Dictionary, world_path: String) -> Dictionary:
	var world_dir := world_path.get_base_dir()
	_world_dir = world_dir
	var files := {}
	var maps := {}
	var assets := {}
	for entry in doc.maps:
		var rel: String = entry.fileName
		var file := read_file(world_dir.path_join(rel).simplify_path())
		files[rel] = file
		var cached: Dictionary = map_cache.get(rel, {})
		if cached.is_empty() or cached.file != file:
			cached = parse_map_snapshot(file, rel)
		maps[rel] = cached
		var deps := {}
		for ref in cached.sets:
			deps[ref.path] = true
		for path in cached.templates.values():
			deps[path] = true
			var template := read_asset(path, world_dir, assets, files)
			if template.doc.has("tileset"):
				var binding := tileset_ref(path, template.doc.tileset)
				if not binding.is_empty():
					deps[binding.path] = true
		for path in deps:
			read_asset(path, world_dir, assets, files)
		cached.dependencies = deps
	map_cache = maps
	asset_cache = assets
	return files

static func properties(items: Variant) -> Dictionary:
	var values := {}
	if items is Array:
		for item in items:
			if not item is Dictionary or not item.get("name") is String or not item.has("value") or values.has(item.name):
				return {}
			values[item.name] = item.value
	return values

static func field_instances(values: Dictionary) -> Array:
	var result := []
	for key in values:
		result.append({"__identifier": key, "__value": values[key]})
	return result

static func material_ids(doc: Dictionary) -> Dictionary:
	if doc.is_empty() or not doc.get("tiles", []) is Array:
		return {}
	# A visual-only TSJ is valid and contributes two empty material maps.
	var kinds := {"Terrain": {}, "Fluids": {}, "Arch": {}, "Drop": {}}
	for tile in doc.get("tiles", []):
		if not tile is Dictionary or not integer(tile.get("id")) or tile.id < 0:
			return {}
		var props := properties(tile.get("properties"))
		if props.has("drop_through"):
			if not props.drop_through is bool or props.get("terrain_kind") != 5:
				return {}
			if props.drop_through:
				kinds.Drop[int(tile.id)] = true
		if props.has("arch_tile"):
			if not integer(props["arch_tile"]) or props["arch_tile"] < 0 or props["arch_tile"] >= 800:
				return {}
			kinds["Arch"][int(tile.id)] = int(props["arch_tile"]) + 1
		for layer in ["Terrain", "Fluids"]:
			var key := "terrain_kind" if layer == "Terrain" else "fluid_kind"
			if props.has(key):
				var max_kind := 8 if layer == "Terrain" else 6
				if not integer(props[key]) or props[key] < 1 or props[key] > max_kind:
					return {}
				kinds[layer][int(tile.id)] = int(props[key])
	return kinds

func tile_defaults(gid: int, binding: Dictionary) -> Dictionary:
	if binding.is_empty():
		return {}
	var doc: Dictionary = asset_cache[binding.path].doc
	var local_id: int = gid - binding.first
	if local_id < 0 or not doc.get("tiles", []) is Array:
		return {}
	for tile in doc.get("tiles", []):
		if tile is Dictionary and tile.get("id") == local_id:
			var defaults := {"width": tile.get("imagewidth", doc.get("tilewidth")),
				"height": tile.get("imageheight", doc.get("tileheight")),
				"class": tile.get("type") if tile.get("type") else tile.get("class")}
			if binding.path.get_file() == MECHANISM_TILESET:
				defaults["body"] = properties(tile.get("properties"))
				var tile_offset: Variant = doc.get("tileoffset", {})
				defaults["tile_offset_y"] = float(tile_offset.get("y", 0.0)) if tile_offset is Dictionary else 0.0
			return defaults
	if doc.has("image") and integer(doc.get("tilecount")) and local_id < doc.tilecount:
		return {"width": doc.get("tilewidth"), "height": doc.get("tileheight")}
	return {}

func expand_object(instance: Dictionary, cached: Dictionary) -> Dictionary:
	var base := {}
	var binding := {}
	var ref: Variant = instance.get("template", "")
	if ref != "":
		if not cached.templates.has(ref):
			return {}
		var path: String = cached.templates[ref]
		var template: Dictionary = asset_cache[path].doc
		if not template.get("object") is Dictionary:
			return {}
		base = template.object
		if template.has("tileset"):
			binding = tileset_ref(path, template.tileset)
			if binding.is_empty() or asset_cache[binding.path].doc.is_empty():
				return {}
	var obj := base.merged(instance, true)
	if instance.get("class") and not instance.get("type"):
		obj.type = instance["class"]
	var props := {}
	for source: Dictionary in [base, instance]:
		var items: Variant = source.get("properties", [])
		var values := properties(items)
		if not items is Array or items.size() != values.size():
			return {}
		props.merge(values, true)
	obj.properties = props
	if obj.has("gid"):
		if not integer(obj.gid) or obj.gid < 0 or obj.gid > 0xffffffff:
			return {}
		var raw_gid := int(obj.gid)
		var gid := raw_gid & 0x0fffffff
		var hflip := (raw_gid & 0x80000000) != 0
		var vflip := (raw_gid & 0x40000000) != 0
		if gid > 0:
			# An inherited gid belongs to the template. An explicit gid belongs to the map.
			if instance.has("gid"):
				binding = {}
				for candidate in cached.sets:
					if candidate.first <= gid and candidate.first > binding.get("first", 0):
						binding = candidate
			var mechanism: bool = not binding.is_empty() and binding.path.get_file() == MECHANISM_TILESET
			if mechanism or not obj.has_all(["width", "height"]) or not (obj.get("type") or obj.get("class")):
				var defaults := tile_defaults(gid, binding)
				obj.merge(defaults)
				if not (obj.get("type") or obj.get("class")):
					obj["class"] = defaults.get("class")
				if mechanism:
					var body: Dictionary = defaults.get("body", {})
					var art_width: Variant = defaults.get("width")
					var art_height: Variant = defaults.get("height")
					var body_width: Variant = body.get("body_width", art_width)
					var body_height: Variant = body.get("body_height")
					if not positive_dimension(body_width) or not positive_dimension(body_height) or not positive_dimension(art_width) or not positive_dimension(art_height):
						return {}
					if not positive_dimension(obj.width) or not positive_dimension(obj.height):
						return {}
					var left: Variant = body.get("body_left_offset", 0)
					var bottom: Variant = body.get("body_bottom_offset", 0)
					if not integer(left) or not integer(bottom):
						return {}
					var sx := float(obj.width) / float(art_width)
					var sy := float(obj.height) / float(art_height)
					# The PNG may extend past the trigger rectangle on either axis, and flipped stamps mirror those margins.
					if obj.get("x") is float or obj.get("x") is int:
						if hflip:
							obj.x += (float(art_width) + float(left) - float(body_width)) * sx
						elif left != 0:
							obj.x -= left * sx
					if obj.get("y") is float or obj.get("y") is int:
						if vflip:
							var offset_y := float(defaults.get("tile_offset_y", 0.0))
							obj.y += offset_y + (offset_y + float(bottom) + float(body_height) - float(art_height)) * sy
						elif bottom != 0:
							obj.y -= bottom * sy
					obj.width = body_width * sx
					obj.height = body_height * sy
			var raw_kind := str(obj.get("type") if obj.get("type") else obj.get("class", ""))
			if ENTITY_CLASSES.get(raw_kind, raw_kind) == "DecorProp":
				if hflip:
					props["flip_h"] = not bool(props.get("flip_h", false))
				if vflip:
					props["flip_v"] = not bool(props.get("flip_v", false))
	return obj

func convert_entities(objects: Variant, cached: Dictionary) -> Array:
	var entities := []
	var ids := {}
	var has_spawn := false
	if not objects is Array:
		return []
	var map_fields := properties(cached.get("map", {}).get("properties", []))
	for instance in objects:
		if not instance is Dictionary or not integer(instance.get("id")) or ids.has(instance.id):
			return []
		ids[instance.id] = true
		var obj := expand_object(instance, cached)
		if obj.is_empty():
			push_warning("Invalid Tiled object %s (template: %s)" % [instance.id, instance.get("template", "")])
			return []
		for key in ["x", "y"]:
			if not (obj.get(key) is int or obj.get(key) is float):
				return []
		var kind: Variant = obj.get("type", "")
		if kind == "":
			kind = obj.get("class")
		kind = ENTITY_CLASSES.get(kind, kind)
		if not positive_dimension(obj.get("width")) or not positive_dimension(obj.get("height")):
			return []
		# Orthogonal tile objects are anchored bottom-left, rectangles top-left.
		var tile_object := (int(obj.get("gid", 0)) & 0x0fffffff) != 0
		var rot := posmod(int(roundf(float(obj.get("rotation", 0.0)))), 360)
		var out_w := float(obj.width)
		var out_h := float(obj.height)
		var half_height := out_h * 0.5
		var center := [obj.x + out_w * 0.5, obj.y - half_height if tile_object else obj.y + half_height]
		if kind == "Gate" and rot in [90, 270]:
			var dx := out_w * 0.5
			var dy := -half_height if tile_object else half_height
			if rot == 90:
				center = [obj.x - dy, obj.y + dx]
			else:
				center = [obj.x + dy, obj.y - dx]
			obj.width = out_h
			obj.height = out_w
		var props: Dictionary = obj.properties
		if kind == "Altar" and map_fields.has("act") and not properties(instance.get("properties", [])).has("act"):
			props["act"] = map_fields.act
		if kind == "Orange" and props.get("orange_id") == "orange_1" and map_fields.has("id"):
			props["orange_id"] = "%s_orange_%d" % [map_fields.id, int(obj.id)]
		if kind == "Act2Platform" and props.has("crumble_delay"):
			props.merge({"crumble_warning_seconds":0.0})
		if kind == "ToggleSwitch" and not props.has("lever_mode"):
			props["lever_mode"] = ""
		if kind == "DecorProp" and props.get("sprite") == "echo_conch":
			props.merge(ECHO_CONCH_DEFAULTS)
		if kind == "DecorProp" and props.get("sprite") == "puffer_dream_tree":
			props.merge({"flight_dx": 0.0, "flight_dy": 0.0})
		if kind == "Act4Monolith" and props.get("channel", "") == "":
			props["channel"] = "perm_stem_" + str(props.get("stem_id", ""))
		if kind == "Act4ChordNode":
			props.merge({"puffer_only":false, "hold_seconds":6.0})
		if kind == "Act4EchoRelay":
			props.merge({"flight_beats":2.0, "sync_beat":1.0, "window_beats":0.45})
		if kind == "Act4PumpPad":
			props.merge({"launch_dx":0.0, "launch_dy":-1.0, "launch_tiles":9.5, "beat_stride":2, "beat_offset":0.0})
		if kind == "Act4PulseBell":
			props.merge({"channel":"", "note_index":0, "order_index":0, "beat_stride":2, "beat_offset":0.0,
				"boost_dx":1.0, "boost_dy":-0.65, "boost_tiles":5.8})
		if kind == "Act4Pulse":
			props.merge({"score":"call", "channel":"perm_beat"})
		if kind == "Act3LungFan":
			props.merge({"reverse_on_toggle":false, "clip_wind":false})
		if kind == "Act3SlowGate" and props.has("move_axis"):
			props.merge({"initial_state":"A", "move_duration":0.5, "show_ghost":true, "signal_color":"#35e6f5"})
		if kind == "ToggleBlock":
			props.merge({"one_way":false})
		if kind == "MirrorBridge":
			props.merge(MIRROR_BRIDGE_MOVEMENT)
		if kind == "AeroBubble":
			props.merge({"respawn_seconds": 2.2, "bounce_boost": 1.22})
		if kind == "Act5WindUrchin":
			props.merge({
				"channel": "wind_gate", "baffle_phase": 1, "spawn_interval": 6.0, "speed": 46.0,
				"despawn_x": 80.0, "lane_top_y": 88.0, "lane_bottom_y": 104.0,
				"loop_rect": "400,48,80,64", "max_loop_count": 5
			})
		if kind == "DarkPocket" and not props.has("reveal_strength"):
			props["reveal_strength"] = 1.0
		if kind == "GlowSwarm":
			props.merge({"swarm_count": 14, "chase_speed": 78.0, "stun_seconds": 1.0, "return_delay": 0.5, "home_x": 0.0, "home_y": 0.0})
		if kind == "CounterweightAnchor":
			props.merge({"max_travel_px": 128.0, "pulley_y": 0.0})
		if kind == "CounterweightTray":
			props.merge({"guard_rails": true})
		if kind == "EchoMimic" and not props.has("shy_occlusion"):
			props["shy_occlusion"] = false
		if kind == "Gate":
			props.merge(GateMode.DEFAULTS)
			props.merge({"requires_badge": ""})
		if kind == "GlassWall" and not props.has("tint"):
			props["tint"] = "#8be8ff"
		if kind == "PelicanBoss":
			props.merge({"channel": "pelican_badge", "fish_needed": 3, "water_y": 0})
		if kind == "Crate" and not props.has("surface"):
			props["surface"] = "hard_rough"
		if kind == "Plate":
			var legacy_echo: Variant = props.get("echo_only", false)
			if not legacy_echo is bool:
				return []
			props.erase("echo_only")
			if legacy_echo:
				props["accepts_echo"] = true
			elif not props.has("accepts_echo"):
				# 旧展厅用对象名标注替身压板。
				props["accepts_echo"] = obj.get("name", "") == "替身压板"
			if not props.has("show_link"):
				props["show_link"] = false
			if props.has("linked_gate_id"):
				var link: Variant = props.linked_gate_id
				if not integer(link):
					return []
				props.erase("linked_gate_id")
				props["linked_gate"] = {"entityIid": str(int(link))} if link != 0 else null
		var entity := {"__identifier": kind, "iid": str(int(obj.id)), "px": center,
			"width": obj.width, "height": obj.height, "__pivot": [0.5, 0.5],
			"fieldInstances": field_instances(props)}
		# LoosePlug is a Tiled-only entity with no mandatory custom fields.
		if (kind != "LoosePlug" or FIELDS.has(kind)) and not valid_entity(entity):
			return []
		entities.append(entity)
		has_spawn = has_spawn or kind == "Spawn"
	return entities if has_spawn else []

func convert_room(entry: Dictionary, cached: Dictionary, meta: Dictionary, gids: Dictionary) -> Dictionary:
	var map: Dictionary = cached.map
	if not valid_visual_theme(meta) or not valid_room_booleans(meta):
		return {}
	if not meta.get("bgm_track") is String or not integer(meta.get("mirror_y")):
		return {}
	if not integer(meta.get("act")) or meta.act < 0 or meta.act > 6:
		return {}
	if not integer(meta.get("shader_id")) or meta.shader_id < 1 or meta.shader_id > 8:
		return {}
	if not meta.get("camera_mode", "auto") is String or meta.get("camera_mode", "auto").to_lower() not in ["auto", "lock", "snap", "follow"]:
		return {}
	if map.get("tilewidth") != 16 or map.get("tileheight") != 16 or not map.get("layers") is Array:
		return {}
	if not integer(map.get("width")) or not integer(map.get("height")) or map.width <= 0 or map.height <= 0:
		return {}
	var settings := meta.duplicate()
	settings.erase("id")
	if meta.has("custom_wall_sheet"):
		if not meta.custom_wall_sheet is String:
			return {}
		var custom_rel := str(meta.custom_wall_sheet).strip_edges()
		if not custom_rel.is_empty():
			var tmj_dir := _world_dir.path_join(str(entry.fileName)).get_base_dir()
			settings["custom_wall_sheet"] = tmj_dir.path_join(custom_rel).simplify_path()
	var room := {"identifier": meta.id, "iid": meta.id, "worldX": entry.x, "worldY": entry.y,
		"pxWid": int(map.width)*16, "pxHei": int(map.height)*16,
		"fieldInstances": field_instances(settings), "layerInstances": []}
	# Keep rendering annotations out of gameplay entities. Reuse the TSJ snapshots
	# already read by the watcher, including when switching to a sandbox world.
	if map.layers.any(func(l): return l is Dictionary and (l.get("class") == "Scenery" or l.get("name") == "生理节律")):
		var assets := {}
		for ref in cached.sets:
			if not ref.path.ends_with(".scenery.tsj"): continue
			var atlas: Dictionary = asset_cache[ref.path].doc
			var key: String = ref.path.get_file().trim_suffix(".scenery.tsj")
			if assets.has(key): return {}
			var folder := _world_dir.path_join(str(ref.path)).get_base_dir().simplify_path()
			if not atlas.has("image"):
				var parts := {}
				if not atlas.get("tiles") is Array: return {}
				for tile in atlas.tiles:
					if not tile is Dictionary or not integer(tile.get("id")) or tile.id < 0: return {}
					if not relative_file(tile.get("image")) or tile.image != tile.image.get_file() or not tile.image.ends_with(".png"): return {}
					if not integer(tile.get("imagewidth")) or not integer(tile.get("imageheight")): return {}
					var gid := int(ref.first + tile.id)
					if parts.has(gid): return {}
					parts[gid] = tile
				assets[key] = {"parts":parts, "folder":folder, "first":ref.first}
				continue
			if not integer(atlas.get("columns")) or atlas.columns <= 0 or not integer(atlas.get("tilecount")) or atlas.tilecount <= 0:
				return {}
			if not relative_file(atlas.get("image")) or atlas.image != atlas.image.get_file(): return {}
			assets[key] = {"atlas":atlas, "first":ref.first, "image":folder.path_join(atlas.image)}
		room.scenery = {"layers":map.layers, "width":map.width, "assets":assets,
			"sounds":_world_dir.path_join("../tilesets/胃潮/sounds").simplify_path()}
	var found := {}
	for src in map.layers:
		if not src is Dictionary:
			return {}
		if src.get("class") == "Scenery":
			var art: Dictionary = room.scenery.assets.get(src.get("name"), {})
			if art.has("parts"):
				if src.get("type") != "objectgroup" or not src.get("objects") is Array or src.get("draworder") != "index":
					return {}
				for obj in src.objects:
					if not obj is Dictionary or not integer(obj.get("gid")) or not integer(obj.get("x")) or not integer(obj.get("y")): return {}
					var part: Dictionary = art.parts.get(int(obj.gid), {})
					if part.is_empty() or obj.get("width") != part.imagewidth or obj.get("height") != part.imageheight or obj.get("rotation",0) != 0: return {}
					if not part.get("animation",[]) is Array: return {}
					for frame in part.get("animation",[]):
						if not frame is Dictionary or not integer(frame.get("tileid")) or not integer(frame.get("duration")) or frame.duration < 1: return {}
						var pose: Dictionary = art.parts.get(int(art.first + frame.tileid), {})
						if pose.is_empty() or pose.imagewidth != part.imagewidth or pose.imageheight != part.imageheight: return {}
				continue
			if art.is_empty() or src.get("width") != map.width or src.get("height") != map.height:
				return {}
			if not src.get("data") is Array or src.data.size() != int(map.width*map.height): return {}
			continue
		var name_: Variant = layer_name(src)
		if name_ == null:
			continue
		if found.has(name_) or not integer(src.get("offsetx", 0)) or not integer(src.get("offsety", 0)):
			return {}
		found[name_] = true
		var layer := {"__identifier": name_, "iid": str(meta.id) + "/" + str(name_), "__gridSize": 16, "__cWid": map.width, "__cHei": map.height,
			"__pxTotalOffsetX": src.get("offsetx", 0), "__pxTotalOffsetY": src.get("offsety", 0)}
		if name_ == "Entities":
			if src.get("type") != "objectgroup":
				return {}
			layer.__type = "Entities"
			var objects: Array = src.get("objects", []).duplicate()
			if meta.has("abc_zone"):
				for extra in map.layers:
					if extra.get("name") in ["FogRegions", "Transitions"]:
						objects.append_array(extra.get("objects", []))
			layer.entityInstances = convert_entities(objects, cached)
			if layer.entityInstances.is_empty():
				return {}
		else:
			if src.get("type") != "tilelayer" or not src.get("data") is Array or src.data.size() != int(map.width)*int(map.height):
				return {}
			layer.__type = "IntGrid"
			var is_arch_layer: bool = name_ in ["Midground", "Trim"]
			var gid_table: Dictionary = gids["Arch"] if is_arch_layer else (gids["Terrain"] if name_ == "FakeWall" else gids[name_])
			var arch_table: Dictionary = gids["Arch"]
			var csv := []
			var drop_csv := PackedByteArray()
			var arch_csv := []
			var flip_csv := []
			var has_arch := false
			for raw in src.data:
				if not integer(raw) or raw < 0 or raw > 0xffffffff:
					return {}
				var raw_i := int(raw)
				var gid := raw_i & 0x0fffffff
				if not gid_table.has(gid):
					return {}
				csv.append(gid_table[gid])
				if name_ == "Terrain":
					drop_csv.append(int(gids.Drop.has(gid)))
				var a_val: int = int(arch_table.get(gid, 0))
				if a_val > 0:
					has_arch = true
				arch_csv.append(a_val)
				flip_csv.append((raw_i >> 29) & 7)
			layer.intGridCsv = csv
			if name_ == "Terrain":
				layer.dropCsv = drop_csv
			if is_arch_layer or has_arch:
				layer.archCsv = arch_csv
				layer.flipCsv = flip_csv
		room.layerInstances.append(layer)
	return room if found.has_all(["Terrain", "Fluids", "Entities"]) else {}

func assemble_rooms(doc: Dictionary, files: Dictionary, previous_files := {}, previous_rooms := {}) -> Dictionary:
	var rooms := {}
	for entry in doc.maps:
		var rel: String = entry.fileName
		var cached: Dictionary = map_cache[rel]
		var meta := properties(cached.map.get("properties"))
		if not meta.get("id") is String or meta.id.is_empty() or rooms.has(meta.id) or cached.sets.is_empty():
			return {}
		var reuse: bool = previous_rooms.has(meta.id) and files[rel] == previous_files.get(rel)
		for path in cached.dependencies:
			reuse = reuse and files[path] == previous_files.get(path)
		if reuse:
			rooms[meta.id] = previous_rooms[meta.id]
			continue
		var gids := {"Terrain": {0: 0}, "Fluids": {0: 0}, "Arch": {0: 0}, "Drop": {}}
		for ref in cached.sets:
			var asset: Dictionary = asset_cache[ref.path]
			if not asset.has("kinds"):
				asset.kinds = material_ids(asset.doc)
			var kinds: Dictionary = asset.kinds
			if kinds.is_empty():
				return {}
			for layer in gids:
				for local_id in kinds[layer]:
					gids[layer][ref.first + local_id] = kinds[layer][local_id]
		var room := convert_room(entry, cached, meta, gids)
		if room.is_empty():
			push_warning("Invalid Tiled room: " + rel)
			return {}
		rooms[meta.id] = room
	return rooms
