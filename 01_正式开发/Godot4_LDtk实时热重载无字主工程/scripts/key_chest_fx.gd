extends Node
## 钥匙宝箱 + 跟随飞行的金钥匙 + 钥匙锁门（100% 1:1 像素化，纯无字，遵循深海鲸骨色板）。

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

static var _chest_tex: Array[ImageTexture] = []
static var _key_tex: ImageTexture = null
static var _door_tex := {}
static var _padlock_tex: ImageTexture

static func chest_texture(opened: bool) -> ImageTexture:
	if _chest_tex.is_empty():
		var pal := {
			".": Color(0, 0, 0, 0),
			"o": Color("#070c1a"), # 深海轮廓
			"d": Color("#16264a"), # 暗鲸骨木
			"m": Color("#2a4678"), # 中鲸骨木
			"h": Color("#4e7cb0"), # 亮骨檐
			"g": Color("#d89428"), # 暖金包边
			"y": Color("#ffe88a"), # 亮金锁扣
			"k": Color("#0b1328"), # 打开内腔
		}
		var closed_rows := [
			"................",
			"................",
			"................",
			"..oooooooooooo..",
			".oghhhhhhhhhhgo.",
			".ogmmmmmmmmmmgo.",
			".oggggyyyyggggo.",
			".oooooyyyyooooo.",
			".ogddmmyymmddgo.",
			".ogddddmmddddgo.",
			".ogddddddddddgo.",
			".ogmmmmmmmmmmgo.",
			".ogddddddddddgo.",
			".ogggddddddgggo.",
			".oggggggggggggo.",
			"..oooooooooooo..",
		]
		var open_rows := [
			"..oooooooooooo..",
			".oghhhhhhhhhhgo.",
			".ogmmmmmmmmmmgo.",
			".ogkkkkkkkkkkgo.",
			".ogkkkkkkkkkkgo.",
			"..oooooooooooo..",
			".ogkkkkkkkkkkgo.",
			".ookkkkkkkkkkoo.",
			".ogddmmggmmddgo.",
			".ogddddddddddgo.",
			".ogddddddddddgo.",
			".ogmmmmmmmmmmgo.",
			".ogddddddddddgo.",
			".ogggddddddgggo.",
			".oggggggggggggo.",
			"..oooooooooooo..",
		]
		for rows in [closed_rows, open_rows]:
			var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			for y in 16:
				var r: String = rows[y]
				for x in 16:
					img.set_pixel(x, y, pal[r[x]])
			_chest_tex.append(ImageTexture.create_from_image(img))
	return _chest_tex[1 if opened else 0]

static func key_texture() -> ImageTexture:
	if _key_tex != null:
		return _key_tex
	var pal := {".": Color(0,0,0,0), "o": Color("#070c1a"), "g": Color("#d89428"), "y": Color("#fff09c"), "w": Color("#ffffff")}
	var rows := [
		"................",
		"................",
		"................",
		"....oooo........",
		"...oyyyyo.......",
		"..oyw..gyo......",
		"..oyg..gyoooooo.",
		"..oyg..gyyyyyyo.",
		"...oyyyyoogoggo.",
		"....oooo..o..oo.",
		"................",
		"................",
	]
	var img := Image.create(16, 12, false, Image.FORMAT_RGBA8)
	for y in 12:
		var r: String = rows[y]
		for x in 16:
			img.set_pixel(x, y, pal[r[x]])
	_key_tex = ImageTexture.create_from_image(img)
	return _key_tex

# 门框受房间光照，挂锁独立绘制，避免门变高时拉长锁孔。
static func _pixel_texture(rows: Array, palette: Dictionary) -> ImageTexture:
	var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		assert(row.length() == image.get_width())
		for x in image.get_width():
			image.set_pixel(x, y, palette[row[x]])
	return ImageTexture.create_from_image(image)

static func door_texture(glass := false) -> ImageTexture:
	if _door_tex.has(glass):
		return _door_tex[glass]
	var palette := {
		".": Color.TRANSPARENT, "o": Color("#081225"), "d": Color("#142545"),
		"m": Color("#28487a"), "b": Color("#3e6793"), "s": Color("#759abb"),
		"h": Color("#aad7de"), "w": Color("#e4f4da"), "g": Color("#ca8538"), "y": Color("#ffdf82")
	}
	if glass:
		palette.merge({
			"o": Color("#174069"), "d": Color("#27668b"), "m": Color("#4fadc9"),
			"b": Color("#87dced"), "s": Color("#c6f5ff"), "h": Color("#e5fdff"), "w": Color.WHITE
		}, true)
	# 上部拱券和下部门槛保留原始像素，中间为可延展的两扇门板。
	var rows := [
		"....oooooooo....",
		"..oohhwwwwhhoo..",
		".ohhssoyyosssso.",
		"ohsboogyygoobmso",
		"ohboodoggodoomso",
		"osoodmboobmdoobo",
		"ohodmbmodmbmdoso",
		"osodmbmodmbmdobo",
		"ohobmmmodbmmboso",
		"obodddoododddobo",
		"ohsssbmoodbsssso",
		"osygbbmoodbbgybo",
		"obmmmmoddommmmdo",
		"osoooooooooooobo",
		"ohobmmmodbmmboso", # 仅延展这一行
		"oboddmmoommddobo",
		"ohsssbmoodbsssso",
		"osygbbmoodbbgybo",
		"obmmmmoddommmmdo",
		"osodddoododddobo",
		"ohobmmmodbmmboso",
		"osobbbmodbbbmbso",
		"odoooooooooooodo",
		"ohsshhsshhsshhso",
		"obmmmmmmmmmmmmbo",
	]
	_door_tex[glass] = _pixel_texture(rows, palette)
	return _door_tex[glass]

static func padlock_texture() -> ImageTexture:
	if _padlock_tex == null:
		var palette := {
			".": Color.TRANSPARENT, "o": Color("#090f23"), "d": Color("#733722"),
			"g": Color("#d47a24"), "a": Color("#ffb733"), "y": Color("#ffdb65"),
			"w": Color("#fff7be")
		}
		_padlock_tex = _pixel_texture([
			".....oooooo.....",
			"....oywwwwyo....",
			"...owyaaaagyo...",
			"...oydoooogao...",
			"...owgo..ogyo...",
			"...owgo..ogyo...",
			"...oygo..ogao...",
			"..oooooooooooo..",
			".oywwwwwwwyyygo.",
			".owyyyyooyyyyao.",
			".owyyyooooyyygo.",
			".oyyaaooooaaygo.",
			".oyaayaooyaaygo.",
			".oyaayaooyaaygo.",
			".ogaagoooogaago.",
			".oggggaaaagggdo.",
			"..oddddddddddo..",
			"...oooooooooo...",
		], palette)
	return _padlock_tex

class FollowerKeyNode extends Node2D:
	var channel := ""
	var used := false
	var _key_tex_ref: Texture2D
	var _sprite: Sprite2D
	var _halo: Sprite2D
	var _pop_time := 0.32
	var _target_door: Node2D = null
	var _fly_cb: Callable

	func configure(ch: String, start_pos: Vector2, tex: Texture2D, following := false) -> void:
		if following:
			_pop_time = 0.0
		channel = ch
		_key_tex_ref = tex
		position = start_pos
		z_index = 4
		_halo = Sprite2D.new()
		_halo.texture = Atmosphere.light_texture()
		_halo.scale = Vector2(0.28, 0.28)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_halo.material = mat
		_halo.modulate = Color(1.0, 0.85, 0.35, 0.42)
		add_child(_halo)
		_sprite = Sprite2D.new()
		_sprite.texture = _key_tex_ref
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var smat := CanvasItemMaterial.new()
		smat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_sprite.material = smat
		add_child(_sprite)

	func fly_to_door(door: Node2D, on_arrive: Callable) -> void:
		_target_door = door
		_fly_cb = on_arrive

	func tick_key(dt: float, player: Node2D) -> void:
		var t := Time.get_ticks_msec() * 0.004
		if _target_door != null:
			if not is_instance_valid(_target_door):
				queue_free()
				return
			position = position.move_toward(_target_door.position, 220.0 * dt)
			if position.distance_to(_target_door.position) <= 4.0:
				if _fly_cb.is_valid():
					_fly_cb.call()
				queue_free()
			return
		if _pop_time > 0.0:
			_pop_time = maxf(0.0, _pop_time - dt)
			position.y -= 36.0 * dt
			return
		if is_instance_valid(player):
			var face: float = float(player.facing) if ("facing" in player) else 1.0
			var goal := player.position + Vector2(-face * 14.0, -18.0 + sin(t) * 2.5)
			position = position.lerp(goal, minf(1.0, dt * 7.0))
			_sprite.flip_h = face < 0.0
		_halo.modulate.a = 0.34 + 0.12 * sin(t * 1.5)

class KeyChestNode extends Node2D:
	var channel := "key_1"
	var opened := false
	var _tex_closed: Texture2D
	var _tex_open: Texture2D
	var _art: Sprite2D
	var _halo: Sprite2D

	func configure(ch: String, tex_c: Texture2D, tex_o: Texture2D) -> void:
		channel = ch if not ch.is_empty() else "key_1"
		_tex_closed = tex_c
		_tex_open = tex_o
		z_index = 1
		_halo = Sprite2D.new()
		_halo.texture = Atmosphere.light_texture()
		_halo.scale = Vector2(0.32, 0.32)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_halo.material = mat
		_halo.modulate = Color(1.0, 0.80, 0.32, 0.30)
		add_child(_halo)
		_art = Sprite2D.new()
		_art.texture = _tex_closed
		_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_art)

	func set_opened(state: bool) -> void:
		opened = state
		if _art != null:
			_art.texture = _tex_open if opened else _tex_closed
		if _halo != null:
			_halo.visible = not opened

	func tick_chest(player: Node2D, room: Node) -> void:
		if opened or not is_instance_valid(player):
			return
		var center: Vector2 = player.body_rect().get_center() if player.has_method("body_rect") else player.position
		if center.distance_to(global_position) <= 15.0:
			set_opened(true)
			player.sound("altar_save_chime")
			room.pixel_burst(room, position + Vector2(0, -4), Color("#ffe88a"), -32.0)
			room.grant_key(channel, position + Vector2(0, -6))

class KeyDoorNode extends StaticBody2D:
	var channel := "key_1"
	var box_size := Vector2(16, 32)
	var unlocked := false
	var _unlocking := false
	var _tex: Texture2D

	func configure(ch: String, sz: Vector2, tex: Texture2D, lock_tex: Texture2D) -> void:
		channel = ch if not ch.is_empty() else "key_1"
		box_size = sz
		_tex = tex
		collision_layer = 1
		collision_mask = 0
		z_index = 2
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = sz
		col.shape = rect
		add_child(col)

		# 锁身比锁弓重，整体上移一像素，使锁孔贴近钥匙落点。
		var padlock := Sprite2D.new()
		padlock.texture = lock_tex
		padlock.offset.y = -1
		var mat := CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		padlock.material = mat
		add_child(padlock)

	func set_unlocked() -> void:
		unlocked = true
		_unlocking = false
		visible = false
		collision_layer = 0

	func tick_door(player: Node2D, room: Node) -> void:
		if unlocked or _unlocking or not is_instance_valid(player):
			return
		var center: Vector2 = player.body_rect().get_center() if player.has_method("body_rect") else player.position
		if center.distance_to(global_position) <= maxf(box_size.x, box_size.y) * 0.5 + 16.0:
			var key_node = room.consume_key(channel)
			if key_node != null:
				_unlocking = true
				key_node.fly_to_door(self, func():
					set_unlocked()
					if is_instance_valid(player):
						player.sound("gate_open")
					if is_instance_valid(room):
						room.pixel_burst(room, position, Color("#ffe88a"), -16.0)
						room.unlock_key_channel(channel)
				)

	func _draw() -> void:
		if unlocked or _tex == null:
			return
		var h := roundi(box_size.y)
		var w := box_size.x
		var top := -h * 0.5
		var arch := mini(14, h / 2)
		var sill := mini(10, h / 2)
		var panel := h - arch - sill
		draw_texture_rect_region(_tex, Rect2(-w * 0.5, top, w, arch), Rect2(0, 0, 16, arch))
		if panel > 0:
			draw_texture_rect_region(_tex, Rect2(-w * 0.5, top + arch, w, panel), Rect2(0, 14, 16, 1))
		draw_texture_rect_region(_tex, Rect2(-w * 0.5, top + h - sill, w, sill), Rect2(0, _tex.get_height() - sill, 16, sill))
