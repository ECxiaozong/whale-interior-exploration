extends Node2D
## 《动物井》式深海光影与三层雾气：幽深环境光 + ≤16 盏点光源 + 1px 竖条纹光柱 + 微光尘埃 + 双噪声薄雾。

const MIST_SHADER := preload("res://scripts/atmos_mist.gdshader")
const SpecialArt := preload("res://scripts/special_orange_art.gd")
const NeonRim := preload("res://scripts/cavern_neon_rim.gd")
const MAX_LIGHTS := 16
const MAX_CREATURE_SHADOWS := 2
const HERO_ENERGY := 0.48
const HERO_RADIUS_SCALE := 0.94
const DARK_BACKDROP := Color(0.28, 0.34, 0.40, 1.0)
const TWILIGHT_BACKDROP := Color(0.56, 0.62, 0.68, 1.0)
const POCKET_AMBIENT_TINT := Color(0.035, 0.075, 0.14)
const STOMACH_LURE_LIGHT := Color("#7dff8e")

const ACT_AMBIENT := {
	1: Color(0.50, 0.62, 0.74, 1.0),
	2: Color(0.51, 0.54, 0.52, 1.0),
	3: Color(0.52, 0.62, 0.72, 1.0),
	4: Color(0.58, 0.42, 0.48, 1.0),
	5: Color(0.44, 0.46, 0.68, 1.0),
	6: Color(0.62, 0.54, 0.52, 1.0),
}

const ACT_FOG := {
	1: Color("#2a758c"),
	2: Color("#46874a"),
	3: Color("#4a7c99"),
	4: Color("#7d2e47"),
	5: Color("#60788f"),
	6: Color("#7a5a52"),
}

const ACT_SHAFT := {
	1: Color("#7be8eb"),
	2: Color("#9cf062"),
	3: Color("#8fd8f5"),
	4: Color("#eb738f"),
	5: Color("#c4daeb"),
	6: Color("#ffd085"),
}

# 从地面反射回来的色温与顶光分开，保持各幕物质感。
const BOUNCE := {
	1: Color("#479cfc"), 2: Color("#efb354"), 3: Color("#54edc6"),
	4: Color("#ff9057"), 5: Color("#ac77ff"), 6: Color("#f88776"),
}

const ACT_HERO_LIGHT := {
	1: Color("#c2f5ff"),
	2: Color("#d6ffba"),
	3: Color("#d1f0ff"),
	4: Color("#ffd4de"),
	5: Color("#d9ccff"),
	6: Color("#ffe8c2"),
}

static var _light_tex: ImageTexture = null
static var _flat_fill_tex: ImageTexture
static var _shaft_tex: ImageTexture = null

var _room: Node2D
var _hero: Node2D
var _act := 1
var _temple := false
const TEMPLE_AMBIENT := Color(0.90, 0.87, 0.84, 1.0)
var _dark_room := false
var _dark_candles: Array[Node2D] = []
var _candle_clear_fill: PointLight2D
var _candles_initialized := false
var _all_candles_lit_progress := 0.0
var _ambient: CanvasModulate = null
var _hall_light: PointLight2D
var _pockets: Array = []
var _hero_light: PointLight2D = null
var _muzzle_light: PointLight2D = null
var _muzzle_left := 0.0
var _light_count := 0
var _shafts: Array[Dictionary] = []
var _prop_lights: Array[Dictionary] = []
var _motes: MoteField = null
var _unshaded_add: CanvasItemMaterial = null

static func light_texture() -> ImageTexture:
	if _light_tex != null:
		return _light_tex
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := (sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var d := Vector2(x - half, y - half).length() / half
			var raw := pow(maxf(0.0, 1.0 - d), 1.85)
			# 12 级细腻像素阶梯衰减，兼具复古颗粒感与柔和光晕。
			var stepped := floorf(raw * 12.0 + 0.35) / 12.0
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(stepped, 0.0, 1.0)))
	_light_tex = ImageTexture.create_from_image(img)
	return _light_tex

static func _flat_fill_texture() -> ImageTexture:
	if _flat_fill_tex == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_flat_fill_tex = ImageTexture.create_from_image(img)
	return _flat_fill_tex

static func shaft_texture() -> ImageTexture:
	if _shaft_tex != null:
		return _shaft_tex
	# 对标 Animal Well：离散 1px 竖条纹光柱，非高斯平滑，自带复古体积光质感。
	var w := 48
	var h := 144
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for x in w:
		var nx := absf((float(x) - (w - 1) * 0.5) / ((w - 1) * 0.5))
		var horiz := pow(maxf(0.0, 1.0 - nx), 1.45)
		# 离散 1px 亮暗交替竖纹，偶有细微明暗节拍
		var stripe := 1.0 if (x % 2 == 0) else 0.24
		if x % 5 == 0:
			stripe *= 1.15
		for y in h:
			var ny := float(y) / float(h - 1)
			var vert := smoothstep(0.0, 0.14, ny) * pow(maxf(0.0, 1.0 - ny), 1.35)
			var a := clampf(horiz * vert * stripe, 0.0, 1.0)
			if a > 0.02:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_shaft_tex = ImageTexture.create_from_image(img)
	return _shaft_tex

func setup(room: Node2D, hero: Node2D, act: int, dark_room: bool, bounds: Vector2) -> void:
	name = "AtmosphereFX"
	_room = room
	_hero = hero
	_act = clampi(act, 1, 6)
	_dark_room = dark_room
	var realm := str(room.settings.get("act5_realm", "")) if room.get("settings") is Dictionary else ""
	_temple = _act == 5 and ((room.has_method("mirror_y_px") and room.mirror_y_px() > 0.0) or realm in ["upper", "lower"])
	var shaft_color: Color = Color("#a38cf2") if _act == 5 and not _temple else ACT_SHAFT[_act]
	var hero_color: Color = Color("#dcecff") if _temple else ACT_HERO_LIGHT[_act]
	_unshaded_add = CanvasItemMaterial.new()
	_unshaded_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_unshaded_add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	# 1. 微光浮游尘埃（严格只在洞腔开放格内绘制，绝不漂进外侧黑岩体）
	_motes = MoteField.new()
	_motes.name = "BioluminescentMotes"
	_motes.z_index = 3
	_motes.material = _unshaded_add
	var mote_color: Color = Color("#b4ff6e") if _act == 2 else shaft_color
	_motes.configure(bounds, mote_color, 22 if dark_room else 42, room.grid)
	add_child(_motes)

	_pockets = room.by_kind.get("DarkPocket", [])
	var use_cavity := not dark_room and not _temple and _pockets.is_empty()
	if use_cavity:
		# 拉杆、水体等已经自带点光。普通洞腔先扣除它们，主角与瞬时闪光预留两席。
		_light_count = mini(MAX_LIGHTS - 2, room.find_children("*", "PointLight2D", true, false).size())
	if dark_room:
		# 暗室保留 ldtk_room 既有的极暗 dark_canvas 与 0.55s 虾光闪亮逻辑，同时压暗背景并激活随身微光与移动点光源。
		if "backdrop" in room and is_instance_valid(room.backdrop):
			room.backdrop.modulate = DARK_BACKDROP
		for candle in room.by_kind.get("PurpleCandle", []):
			if not bool(candle.get_meta("fields", {}).get("indicator_only", false)):
				_dark_candles.append(candle)
		var multi_candle_room := _dark_candles.size() >= 2
		_hero_light = _spawn_light(Vector2.ZERO, hero_color, 0.22 if _temple else 0.32, 0.68)
		_setup_pocket_lights(1 if multi_candle_room else 0)
		if multi_candle_room:
			var tint: Color = ACT_AMBIENT[_act].lerp(Color("#b698ff"), 0.28) * 0.54
			_candle_clear_fill = _spawn_light(bounds * 0.5, tint, 0.0, 1.0)
			_candle_clear_fill.name = "CandleClearFillLight"
			_candle_clear_fill.enabled = false
			if _pockets.is_empty():
				_candle_clear_fill.texture = _flat_fill_texture()
				_candle_clear_fill.scale = (bounds + Vector2(96, 96)) / 4.0
			else:
				_apply_hall_mask(_candle_clear_fill, bounds, true)
	else:
		var preset_name := ""
		if "settings" in room and room.settings is Dictionary:
			preset_name = str(room.settings.get("light_preset", ""))
		var preset: Dictionary = NeonRim.resolve_preset(_act, preset_name)
		if "backdrop" in room and is_instance_valid(room.backdrop):
			room.backdrop.modulate = preset.backdrop

		# 2. 幽深环境压暗 + 房间级 LightingData 色温（对标 Animal Well 明暗预算）
		_ambient = CanvasModulate.new()
		_ambient.name = "AmbientModulate"
		_ambient.color = TEMPLE_AMBIENT if _temple else preset.ambient
		add_child(_ambient)

		# 3. 轻度双噪声深紫/深海薄雾（置于地形与岩芯阴影之后 z=-1，外侧纯黑岩壁零透雾）
		var mist := ColorRect.new()
		mist.name = "AtmosphericMist"
		mist.position = Vector2.ZERO
		mist.size = bounds
		mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mist.z_index = -1
		var mat := ShaderMaterial.new()
		mat.shader = MIST_SHADER
		mat.set_shader_parameter("fog_color", ACT_FOG[_act] if _temple else preset.fog)
		mat.set_shader_parameter("strength", 0.10 if _act in [1, 2, 3] else 0.08)
		mat.set_shader_parameter("speed", 0.85)
		if _temple:
			var axis: float = bounds.y if realm == "upper" else (0.0 if realm == "lower" else room.mirror_y_px())
			mat.set_shader_parameter("sanctuary_height", axis)
		mist.material = mat
		add_child(mist)

		# 4. 主角随身柔光灯 + 瞬态开火枪口补光（把周围精雕骨砖与后景石柱染出柔和青蓝光晕）
		_hero_light = _spawn_light(Vector2.ZERO, hero_color, 0.22 if _temple else HERO_ENERGY, HERO_RADIUS_SCALE)
		_muzzle_light = _spawn_light(Vector2.ZERO, Color("#c8fbff"), 0.0, 2.2)
		_muzzle_light.enabled = false

		if not _pockets.is_empty():
			if not _temple:
				_setup_hall_light(bounds, preset.ambient)
			_setup_pocket_lights()

	# 5. 房间内核心发光体自动配点光源（总量 ≤ 16 盏）+ 严格裁切至天花板的 1px 竖条纹光柱
	var by_kind: Dictionary = room.by_kind
	var shaft_spans: Array[Dictionary] = []
	for altar in by_kind.get("Altar", []):
		if is_instance_valid(altar):
			var lt := _spawn_light(altar.position, Color("#7efce8"), 0.62, 2.25)
			if lt != null:
				_prop_lights.append({"node": altar, "light": lt, "base": 0.62, "phase": altar.position.x * 0.03})
			var ceil_y := _ceiling_above(room.grid, altar.position)
			var clear_h: float = altar.position.y - ceil_y
			if clear_h >= 44.0:
				shaft_spans.append({"x": altar.position.x, "top": ceil_y, "h": minf(clear_h + 6.0, 144.0)})
	for special in by_kind.get("SpecialOrange", []):
		if is_instance_valid(special):
			var v := int(special.get_meta("variant", 1))
			var col := SpecialArt.glow_color(v)
			col.a = 1.0
			var lt := _spawn_light(special.position, col, 0.58, 1.75 if dark_room else 1.44)
			if lt != null:
				_prop_lights.append({"node": special, "light": lt, "base": 0.58, "phase": float(v) * 0.9, "special": true})
	for candle in by_kind.get("PurpleCandle", []):
		if is_instance_valid(candle):
			var lit: bool = candle.get_meta("lit", false)
			var c_energy := (0.0 if lit else 0.24) if dark_room else (0.72 if lit else 0.24)
			var c_scale := (0.80) if dark_room else (2.20 if lit else 0.95)
			var flame_offset := Vector2(0, 6) if candle.get_meta("mirror_inverted", false) else Vector2(0, -6)
			var lt := _spawn_light(candle.position + Vector2(candle.get_meta("wick_offset", flame_offset)), Color("#cc7eff"), c_energy, c_scale)
			if lt != null:
				var song_candle := str(candle.get_meta("fields", {}).get("sync_key", "")).begins_with("lung_song_")
				lt.enabled = lit or not song_candle
				_prop_lights.append({"song_candle": song_candle, "node": candle, "light": lt, "base": 0.72, "phase": candle.position.x * 0.05, "candle": true})
	for decor in by_kind.get("DecorProp", []):
		if not is_instance_valid(decor):
			continue
		var sp_name := str(decor.get_meta("fields", {}).get("sprite", ""))
		if sp_name == "glow_anemone":
			var always_lit := bool(decor.get_meta("fields", {}).get("always_lit", false))
			var base_e := (0.90 if always_lit else 0.56) if dark_room else (0.68 if always_lit else 0.52)
			var lt := _spawn_light(decor.position, Color("#4ef2e0"), base_e, 2.15 if always_lit else 1.75)
			if lt != null:
				_prop_lights.append({"node": decor, "light": lt, "base": base_e, "phase": decor.position.x * 0.04, "always_lit": always_lit})
		elif sp_name == "skull_lantern":
			var base_e := 1.38 if dark_room else 0.64
			var lt := _spawn_light(decor.position, Color("#5ae8ff"), base_e, 2.95 if dark_room else 2.10)
			if lt != null:
				_prop_lights.append({"node": decor, "light": lt, "base": base_e, "phase": decor.position.x * 0.05, "lantern": true, "always_lit": true})
		elif sp_name == "hopping_bean":
			var b_base := 0.42 if dark_room else 0.28
			var lt := _spawn_light(decor.position, Color("#ffe6b8"), b_base, 1.05 if dark_room else 0.85)
			if lt != null:
				_prop_lights.append({"node": decor, "light": lt, "base": b_base, "phase": decor.position.x * 0.07, "lantern": true, "always_lit": true})
		elif sp_name == "fairy_fountain":
			var f_base := 0.92 if dark_room else 0.72
			var lt := _spawn_light(decor.position, Color("#a6f6ff"), f_base, 2.75 if dark_room else 2.45)
			if lt != null:
				_prop_lights.append({"node": decor, "light": lt, "base": f_base, "phase": decor.position.x * 0.03, "lantern": true, "always_lit": true})
		elif sp_name == "puffer_dream_tree":
			var k_base := 0.78 if dark_room else 0.58
			var lt := _spawn_light(decor.position, Color("#ffd4ea"), k_base, 2.45 if dark_room else 2.20)
			if lt != null:
				_prop_lights.append({"node": decor, "light": lt, "base": k_base, "phase": decor.position.x * 0.04, "lantern": true, "always_lit": true})
	for lure in by_kind.get("AnglerLure", []):
		if is_instance_valid(lure):
			var tip: Vector2 = lure.bulb_world_pos() if lure.has_method("bulb_world_pos") else lure.position
			var lure_color := STOMACH_LURE_LIGHT if _act == 2 else Color("#68ffe8")
			var lt := _spawn_light(tip, lure_color, 0.68, 2.35 if dark_room else 1.82)
			if lt != null:
				_prop_lights.append({"node": lure, "light": lt, "base": 0.68, "phase": lure.position.x * 0.05, "lure": true})
	for jelly in by_kind.get("ElectricJelly", []):
		if is_instance_valid(jelly):
			var j_base := 1.32 if dark_room else 0.68
			var lt := _spawn_light(jelly.position, Color("#76b8ff"), j_base, 2.95 if dark_room else 1.86)
			if lt != null:
				_prop_lights.append({"node": jelly, "light": lt, "base": j_base, "phase": jelly.position.x * 0.05, "jelly": true})
	for orange in by_kind.get("Orange", []):
		if is_instance_valid(orange) and orange.visible:
			var lt := _spawn_light(orange.position, Color("#ffaa66"), 0.24, 0.85)
			if lt != null:
				_prop_lights.append({"node": orange, "light": lt, "base": 0.24, "phase": orange.position.x * 0.07, "hide_with_node": true})

	# 每间房固定投影灯位，避免跟随距离排序造成阴影跳变。暗室虾炮自带投影。
	_cast_shadow(_hero_light)
	_cast_shadow(_muzzle_light)
	var remaining := MAX_CREATURE_SHADOWS
	for item in _prop_lights:
		if item.get("jelly", false) or item.get("lure", false):
			_cast_shadow(item.light)
			remaining -= 1
			if remaining == 0:
				break

	# 暗室不放环境竖光柱，避免破坏极暗悬疑感。
	if dark_room:
		return

	if use_cavity:
		for jelly in by_kind.get("Act3WindJelly", []):
			var shimmer := _spawn_light(jelly.position, Color("#64c9ff"), 0.7, 1.83)
			if shimmer == null:
				break
			_prop_lights.append({"node": jelly, "light": shimmer, "pool_jelly": true})
		_bake_cavity_light(room.grid, get_node("AtmosphericMist").material, shaft_color)

	# 肺泡排在玩法灯之后，使用剩余灯位，暗室与暗袋不额外补光。
	var forest = room.grid.get_node_or_null("LungForest") if is_instance_valid(room.grid) else null
	if forest != null and _pockets.is_empty():
		var cold: bool = forest.theme == "silver" or forest.theme == "airway"
		for index in forest.sacs.size():
			var pos: Vector2 = forest.sacs[index]
			var light := _spawn_light(pos, Color("b2f5ed") if cold else Color("#ffba74"), 0.78, 1.44)
			if light == null:
				break
			light.name = "LungSacLight"
			_prop_lights.append({"node": forest, "light": light, "base": 0.78, "phase": pos.x * 0.016, "sac": true, "bulb": forest.get_node_or_null("AirSac%d" % index) if forest.modular else null})

	# 风口反光跟随机关。隐藏肺林时保留风口反馈，只移除树层自带的肺泡灯。
	if _pockets.is_empty() and (forest != null or (use_cavity and _act == 3 and room.level.has("scenery"))):
		for fan in by_kind.get("Act3LungFan", []):
			if fan.visual_only:
				continue
			var light := _spawn_light(fan.position, Color("#ffc78b"), 0.0, 1.08)
			if light == null:
				break
			_prop_lights.append({"node": fan, "light": light, "fan": true})

	# 若该幕是海洋/肺/海岸且祭坛没有足够净高，尝试在开放腔体补 1 束克制的天光竖纹光柱。
	if shaft_spans.is_empty() and _act in [1, 3, 6]:
		var probe := Vector2(bounds.x * 0.36, bounds.y * 0.65)
		var ceil_y := _ceiling_above(room.grid, probe)
		if probe.y - ceil_y >= 64.0:
			shaft_spans.append({"x": probe.x, "top": ceil_y, "h": minf(probe.y - ceil_y, 136.0)})
	for i in mini(2, shaft_spans.size()):
		var span: Dictionary = shaft_spans[i]
		_spawn_shaft(Vector2(span.x, span.top), float(span.h), shaft_color, 0.19 if _act in [1, 3, 6] else 0.14, float(i) * 1.9)

# 房间加载时逐列扫描一次。每个实心隔层都重新起算天光深度和地面反射。
# 一格一个采样点，雾和受光的砖面共用同一组几何结果，热重载时随房间释放。
func _bake_cavity_light(grid, mat: ShaderMaterial, sun: Color) -> void:
	var w: int = grid._terrain_w
	var h: int = grid._terrain_h
	if w <= 0 or h <= 0 or grid._terrain_raw.size() != w * h:
		return
	var field := Image.create(w, h, false, Image.FORMAT_RGB8)
	var bounce := Image.create(w, h, false, Image.FORMAT_RGB8)
	for x in w:
		var top := 0
		for y in range(h + 1):
			if y < h and grid._terrain_raw[y * w + x] in [0, 5, 8]:
				continue
			var aperture := smoothstep(1.0, 8.0, y - top)
			for row in range(top, y):
				var depth := float(row - top)
				# 斜光从右上方落入。沿光束反查上方的岩檐，在背阴处只保留散射光。
				var sky := aperture * exp(-depth * 0.15)
				for rise in range(2, row - top + 1):
					var sx := x + roundi(rise * 0.27)
					if sx >= w or grid._terrain_raw[(row - rise) * w + sx] not in [0, 5, 8]:
						sky *= 0.18
						break
				var rim := exp(-float(y - row - 1) * 0.64)
				var focus := pow(0.5 + 0.5 * cos((x + row * 0.27 - 9.0) * TAU / 17.0), 5.0)
				field.set_pixel(x, row, Color(sky, rim, aperture))
				var light := sun * (sky * (0.055 + 0.46 * focus))
				light += BOUNCE[_act] * (rim * (0.075 + 0.24 * focus * aperture))
				bounce.set_pixel(x, row, light)
			top = y + 1
	var size := Vector2(w, h) * 16.0
	var offset: Vector2 = grid.terrain.position
	mat.set_shader_parameter("cavity", ImageTexture.create_from_image(field))
	mat.set_shader_parameter("grid_offset", offset)
	mat.set_shader_parameter("sun", sun)
	mat.set_shader_parameter("reflected", BOUNCE[_act])
	mat.set_shader_parameter("use_cavity", true)
	var fill := _spawn_light(offset + size * 0.5, Color.WHITE, 1.0, 16.0)
	if fill != null:
		fill.name = "CavityBounce"
		fill.texture = ImageTexture.create_from_image(bounce)
		fill.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _setup_hall_light(bounds: Vector2, tint: Color) -> void:
	_ambient.color = tint * POCKET_AMBIENT_TINT
	var fill_tint := tint - _ambient.color
	fill_tint.a = 1.0
	_hall_light = _spawn_light(bounds * 0.5, fill_tint, 1.0, 1.0)
	_hall_light.name = "HallFillLight"
	_apply_hall_mask(_hall_light, bounds)

func _apply_hall_mask(light: PointLight2D, bounds: Vector2, exclude_pocket_interior := false) -> void:
	# 房间静态补光纹理每 4 个世界像素采样一次。只在暗室附近改写纹理。
	const STEP := 4
	var size := Vector2i((bounds / STEP).ceil())
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for pocket in _pockets:
		var chamber: Rect2 = pocket.room_rect()
		var area := chamber.grow(64.0)
		var hall_cells := _lit_air_near(area.grow(32.0))
		var start := Vector2i((area.position / STEP).floor()).max(Vector2i.ZERO)
		var end := Vector2i((area.end / STEP).ceil()).min(size)
		for y in range(start.y, end.y):
			for x in range(start.x, end.x):
				var pos := (Vector2(x, y) + Vector2(0.5, 0.5)) * STEP
				var to_chamber := pos.distance_to(pos.clamp(chamber.position, chamber.end))
				var nearest_sq := 96.0 * 96.0
				for cell in hall_cells:
					nearest_sq = minf(nearest_sq, pos.distance_squared_to(pos.clamp(cell.position, cell.end)))
				# 石壁哪一面朝向有光的洞腔，由两侧空气格的距离决定。
				var hall := smoothstep(-8.0, 18.0, to_chamber - sqrt(nearest_sq))
				hall = maxf(hall, smoothstep(36.0, 64.0, to_chamber))
				if exclude_pocket_interior:
					# Keep the inner edge transparent even between linearly filtered samples.
					hall *= smoothstep(float(STEP), 12.0, to_chamber)
				img.set_pixel(x, y, Color(1, 1, 1, minf(img.get_pixel(x, y).a, hall)))
	light.position = Vector2(size) * STEP * 0.5
	light.texture_scale = STEP
	light.texture = ImageTexture.create_from_image(img)
	light.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _lit_air_near(area: Rect2) -> Array[Rect2]:
	var cells: Array[Rect2] = []
	var grid = _room.grid
	var offset: Vector2 = grid.terrain.position
	var start := Vector2i(((area.position - offset) / 16.0).floor()).max(Vector2i.ZERO)
	var end := Vector2i(((area.end - offset) / 16.0).ceil()).min(Vector2i(grid._terrain_w, grid._terrain_h))
	for y in range(start.y, end.y):
		for x in range(start.x, end.x):
			if grid._terrain_raw[y * grid._terrain_w + x] not in [0, 5]:
				continue
			var cell := Rect2(offset + Vector2(x, y) * 16.0, Vector2(16, 16))
			var center := cell.get_center()
			if grid.fake_walls != null and grid.fake_cells.has(grid.fake_walls.local_to_map(center - grid.fake_walls.position)):
				continue
			if _pockets.any(func(p): return p.room_rect().has_point(center)):
				continue
			cells.append(cell)
	return cells

func _setup_pocket_lights(reserved_lights := 0) -> void:
	for pocket in _pockets:
		if _light_count >= MAX_LIGHTS - reserved_lights:
			break
		var light := _spawn_light(Vector2.ZERO, ACT_HERO_LIGHT[_act], 0.0, 1.0, pocket)
		if light != null:
			light.name = "PocketRevealLight"
			light.scale = (pocket.box_size + Vector2(56, 48)) / light.texture.get_size()
			light.enabled = false
			pocket.light = light

func _ceiling_above(grid: Node, pos: Vector2) -> float:
	if grid == null or grid._terrain_w <= 0 or grid._terrain_raw.is_empty():
		return maxf(0.0, pos.y - 96.0)
	var col := clampi(int(floorf((pos.x - grid.terrain.position.x) / 16.0)), 0, grid._terrain_w - 1)
	var start_row := clampi(int(floorf((pos.y - grid.terrain.position.y) / 16.0)), 0, grid._terrain_h - 1)
	var top_open := start_row
	for r in range(start_row, -1, -1):
		var k: int = int(grid._terrain_raw[r * grid._terrain_w + col])
		if k != 0 and k != 5:
			return grid.terrain.position.y + float(r + 1) * 16.0
		top_open = r
	return grid.terrain.position.y + float(top_open) * 16.0

func _cast_shadow(light: PointLight2D) -> void:
	if light == null:
		return
	light.shadow_enabled = true
	light.shadow_color = Color(0.02, 0.03, 0.06, 0.86)
	light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	light.shadow_filter_smooth = 1.0

func _spawn_light(pos: Vector2, color: Color, energy: float, scale_factor: float, parent: Node2D = self) -> PointLight2D:
	if _light_count >= MAX_LIGHTS:
		return null
	_light_count += 1
	var light := PointLight2D.new()
	light.position = pos
	light.texture = light_texture()
	light.texture_scale = scale_factor
	light.color = color
	light.energy = energy
	light.blend_mode = Light2D.BLEND_MODE_ADD
	parent.add_child(light)
	return light

func _spawn_shaft(top_center: Vector2, height_px: float, color: Color, alpha: float, phase: float) -> void:
	var sp := Sprite2D.new()
	sp.name = "LightShaft"
	sp.texture = shaft_texture()
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.material = _unshaded_add
	sp.centered = false
	sp.position = Vector2(roundf(top_center.x - 24.0), roundf(top_center.y))
	sp.scale.y = clampf(height_px / 144.0, 0.25, 1.0)
	sp.z_index = 2 if _temple or not _pockets.is_empty() else -1
	sp.self_modulate = Color(color.r, color.g, color.b, alpha)
	add_child(sp)
	_shafts.append({"node": sp, "base_alpha": alpha, "phase": phase})

func pulse_muzzle(world_pos: Vector2) -> void:
	if _dark_room or _muzzle_light == null or not is_instance_valid(_muzzle_light):
		return
	_muzzle_light.position = to_local(world_pos)
	_muzzle_light.enabled = true
	_muzzle_light.energy = 1.35
	_muzzle_left = 0.15

# 祭坛复用现有补光，亮度由空化泡动画驱动。普通房仍按 pulse_muzzle 的计时衰减。
func sync_wave_light(world_pos: Vector2, intensity: float) -> void:
	if _dark_room or not is_instance_valid(_muzzle_light):
		return
	_muzzle_left = 0.0
	_muzzle_light.position = to_local(world_pos)
	_muzzle_light.energy = intensity
	_muzzle_light.enabled = intensity > 0.0

func _all_dark_candles_lit() -> bool:
	for candle in _dark_candles:
		if not is_instance_valid(candle) or not bool(candle.get_meta("lit", false)):
			return false
	return not _dark_candles.is_empty()

func _update_candle_fill(dt: float) -> float:
	if _candle_clear_fill == null:
		return 0.0
	var progress := 0.0
	if _all_dark_candles_lit():
		progress = minf(1.0, _all_candles_lit_progress + dt / 0.85) if _candles_initialized else 1.0
	_candles_initialized = true
	if progress == _all_candles_lit_progress:
		return _candle_clear_fill.energy
	_all_candles_lit_progress = progress
	var eased := 1.0 - pow(1.0 - progress, 3.0)
	_candle_clear_fill.enabled = eased > 0.001
	_candle_clear_fill.energy = eased
	if is_instance_valid(_room.backdrop):
		_room.backdrop.modulate = DARK_BACKDROP.lerp(TWILIGHT_BACKDROP, eased)
	for candle in _dark_candles:
		if is_instance_valid(candle) and candle.get_meta("lit", false):
			var halo := candle.get_node_or_null("CandleLight") as PointLight2D
			if halo != null:
				halo.energy = lerpf(1.0, 1.24, eased)
				halo.scale = Vector2.ONE * lerpf(1.0, 1.38, eased)
	return eased

func _ready() -> void:
	if _temple and _dark_room and is_instance_valid(_room.dark_canvas):
		_room.dark_canvas.color = TEMPLE_AMBIENT

func _process(dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var candle_glow := _update_candle_fill(dt)
	var pocket_focus := 0.0
	var hero_focus := 0.0
	if _hall_light != null:
		for pocket in _pockets:
			hero_focus = maxf(hero_focus, pocket.focus)
			pocket_focus = maxf(pocket_focus, pocket.focus * pocket.reveal_strength)
		_hall_light.energy = lerpf(1.0, 0.42, pocket_focus)
	if _hero_light != null and is_instance_valid(_hero_light) and is_instance_valid(_hero):
		var center: Vector2 = _hero.body_rect().get_center() if _hero.has_method("body_rect") else _hero.position + Vector2(0, -8)
		_hero_light.position = center
		if _temple:
			_hero_light.energy = 0.22
		elif _dark_room:
			_hero_light.texture_scale = lerpf(0.68, 0.92, candle_glow)
			_hero_light.energy = lerpf(0.34, 0.44, candle_glow) + 0.03 * sin(t * 2.1)
		else:
			_hero_light.texture_scale = lerpf(HERO_RADIUS_SCALE, 1.32, hero_focus)
			_hero_light.energy = lerpf(HERO_ENERGY, 0.56, hero_focus) + 0.03 * sin(t * 2.1)
	if _muzzle_left > 0.0 and _muzzle_light != null:
		_muzzle_left = maxf(0.0, _muzzle_left - dt)
		_muzzle_light.energy = 1.35 * (_muzzle_left / 0.15)
		if _muzzle_left <= 0.0:
			_muzzle_light.enabled = false
	for entry in _shafts:
		var sp: Sprite2D = entry.node
		if is_instance_valid(sp):
			sp.self_modulate.a = entry.base_alpha * (0.76 + 0.24 * sin(t * 0.85 + entry.phase))
	for item in _prop_lights:
		var node: Node2D = item.node
		var lt: PointLight2D = item.light
		if not is_instance_valid(node) or not is_instance_valid(lt):
			continue
		if item.get("special", false):
			lt.enabled = node.visible and node.collision_layer != 0
			if lt.enabled:
				lt.energy = item.base * (0.90 + 0.10 * sin(t * 2.6 + item.phase))
		elif item.get("candle", false):
			var lit: bool = node.get_meta("lit", false)
			if item.get("song_candle", false) and not lit:
				lt.enabled = false
				continue
			if _dark_room:
				# 暗室里点亮后由 PurpleCandle 自带 CandleLight 接管，未点亮时仅保留极微弱紫蕊微光。
				lt.enabled = not lit
				lt.texture_scale = 0.78
				lt.energy = 0.22 * (0.90 + 0.10 * sin(t * 4.5 + item.phase))
			else:
				lt.enabled = true
				lt.texture_scale = 1.85 if lit else 0.85
				lt.energy = (0.92 if lit else 0.26) * (0.92 + 0.08 * sin(t * 4.5 + item.phase))
		elif item.get("lure", false):
			lt.position = node.bulb_world_pos() if node.has_method("bulb_world_pos") else node.position
			lt.energy = item.base * (0.90 + 0.10 * sin(t * 2.4 + item.phase))
		elif item.get("pool_jelly",false):
			lt.position = node.position
			lt.energy = 0.64 + 0.10 * sin(t*2.8)
		elif item.get("fan", false):
			lt.enabled = node.enabled
			var direction: Vector2 = node.flow.normalized()
			lt.position = node.position - direction * (0.5 * direction.abs().dot(node.extent) - 4.0)
			lt.energy = 0.50 + 0.04 * sin(t * 2.2)
		elif item.get("sac", false):
			if is_instance_valid(item.bulb):
				var phase: float = (item.bulb.frame + item.bulb.frame_progress)/item.bulb.sprite_frames.get_frame_count(&"default")
				var opening := 0.5 - 0.5*cos(phase*TAU)
				lt.texture_scale = 1.43 + opening*0.34
				lt.energy = (0.44 + opening*0.35) * (0.54 if node.theme == "airway" else 0.81 if node.theme == "silver" else 1.0)
			else:
				lt.energy = item.base * (0.85 + 0.15 * sin(t * 1.26 - item.phase))
		elif item.get("lantern", false):
			lt.position = node.position
			lt.energy = item.base * (0.90 + 0.10 * sin(t * 3.8 + item.phase))
		elif item.get("jelly", false):
			lt.position = node.position
			var zapping := float(node.get_meta("zap_left", 0.0)) > 0.0
			var dream_col := Color("#54eeff").lerp(Color("#ba82ff"), 0.5 + 0.5 * sin(t * 1.4 + item.phase))
			lt.color = Color("#fff399") if zapping else dream_col
			lt.energy = (1.10 if zapping else item.base) * (0.88 + 0.12 * sin(t * 2.8 + item.phase))
		elif item.get("hide_with_node", false):
			lt.enabled = node.visible
			lt.energy = item.base
		else:
			lt.energy = item.base * (0.92 + 0.08 * sin(t * 2.2 + item.phase))
		# 藏在暗室里的发光道具共享局部亮度；常亮路标不受暗区压暗。
		if lt.enabled and not item.get("always_lit", false):
			for pocket in _pockets:
				if pocket.room_rect().has_point(lt.position):
					lt.energy *= pocket.illumination * pocket.reveal_strength

class MoteField extends Node2D:
	var _bounds := Vector2(512, 288)
	var _tint := Color("#8ef2ec")
	var _motes: Array[Dictionary] = []
	var _grid: Node = null

	func configure(bounds: Vector2, tint: Color, count: int, grid: Node = null) -> void:
		_bounds = bounds
		_tint = tint
		_grid = grid
		_motes.clear()
		var rng := RandomNumberGenerator.new()
		rng.seed = int(bounds.x) * 31 + int(bounds.y) * 17 + count * 13
		for i in count:
			_motes.append({
				"x": rng.randf_range(8.0, maxf(16.0, bounds.x - 8.0)),
				"y": rng.randf_range(8.0, maxf(16.0, bounds.y - 8.0)),
				"vx": rng.randf_range(-4.5, 4.5),
				"vy": rng.randf_range(-5.5, -1.6),
				"phase": rng.randf_range(0.0, TAU),
				"cross": (i % 4 == 0),
				"alpha": rng.randf_range(0.24, 0.56)
			})

	func _in_open_air(x: float, y: float) -> bool:
		if _grid == null or _grid._terrain_w <= 0 or _grid._terrain_raw.is_empty():
			return true
		var cx := int(floorf((x - _grid.terrain.position.x) / 16.0))
		var cy := int(floorf((y - _grid.terrain.position.y) / 16.0))
		if cx < 0 or cx >= _grid._terrain_w or cy < 0 or cy >= _grid._terrain_h:
			return false
		var k: int = _grid._terrain_raw[cy * _grid._terrain_w + cx]
		return k == 0 or k == 5

	func _process(dt: float) -> void:
		var t := Time.get_ticks_msec() * 0.001
		for m in _motes:
			m.x += (m.vx + sin(t * 0.7 + m.phase) * 2.2) * dt
			m.y += m.vy * dt
			if m.x < 4.0:
				m.x = _bounds.x - 4.0
			elif m.x > _bounds.x - 4.0:
				m.x = 4.0
			if m.y < 4.0:
				m.y = _bounds.y - 4.0
			elif m.y > _bounds.y - 4.0:
				m.y = 4.0
		queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() * 0.001
		for m in _motes:
			if not _in_open_air(m.x, m.y):
				continue
			var a: float = m.alpha * (0.65 + 0.35 * sin(t * 1.8 + m.phase))
			var col := Color(_tint.r, _tint.g, _tint.b, a)
			var pt := Vector2(roundf(m.x), roundf(m.y))
			draw_rect(Rect2(pt, Vector2.ONE), col)
			if m.cross:
				var soft := Color(_tint.r, _tint.g, _tint.b, a * 0.52)
				draw_rect(Rect2(pt + Vector2.LEFT, Vector2.ONE), soft)
				draw_rect(Rect2(pt + Vector2.RIGHT, Vector2.ONE), soft)
				draw_rect(Rect2(pt + Vector2.UP, Vector2.ONE), soft)
				draw_rect(Rect2(pt + Vector2.DOWN, Vector2.ONE), soft)
