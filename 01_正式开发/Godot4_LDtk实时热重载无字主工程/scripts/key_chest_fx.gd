extends Node
## 钥匙宝箱 + 跟随飞行的金钥匙 + 钥匙锁门（100% 1:1 像素化，纯无字，遵循深海鲸骨色板）。

const Atmosphere := preload("res://scripts/atmosphere_fx.gd")

static var _chest_tex: Array[ImageTexture] = []
static var _key_tex: ImageTexture = null
static var _door_tex: ImageTexture = null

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

static func door_texture() -> ImageTexture:
	if _door_tex != null:
		return _door_tex
	var pal := {
		".": Color(0,0,0,0), "o": Color("#070c1a"), "d": Color("#142240"), "m": Color("#284272"),
		"h": Color("#4c78a8"), "g": Color("#c88424"), "y": Color("#ffd86b"), "w": Color("#fff8cc"), "k": Color("#050914")
	}
	var rows := [
		".oooooooooooooo.",
		"oghhhhhhhhhhhhgo",
		"ogmggggggggggmgo",
		"ogmmyyyyyyyymmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddyyyyddmmgo",
		"ogmmdywwwwydmmgo",
		"ogmmdywkkwydmmgo",
		"ogmmdywkkwydmmgo",
		"ogmmdyykkyydmmgo",
		"ogmmddykkyddmmgo",
		"ogmmddykkyddmmgo",
		"ogmmddyyyyddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmddddddddmmgo",
		"ogmmyyyyyyyymmgo",
		"ogmggggggggggmgo",
		"ogmmmmmmmmmmmmgo",
		"ogddddddddddddgo",
		"oghhhhhhhhhhhhgo",
		"oggggggggggggggo",
		".oooooooooooooo.",
	]
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var r: String = rows[y]
		for x in 16:
			img.set_pixel(x, y, pal[r[x]])
	_door_tex = ImageTexture.create_from_image(img)
	return _door_tex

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

	func configure(ch: String, sz: Vector2, tex: Texture2D) -> void:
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
		var tex := _tex
		var h := roundi(box_size.y)
		var w := box_size.x
		var top := -h * 0.5
		var cap := mini(8, h / 2)
		var mid := h - cap * 2
		if cap > 0:
			draw_texture_rect_region(tex, Rect2(-w * 0.5, top, w, cap), Rect2(0, 0, 16, cap))
		if mid > 0:
			draw_texture_rect_region(tex, Rect2(-w * 0.5, top + cap, w, mid), Rect2(0, 8, 16, 16))
		if cap > 0:
			draw_texture_rect_region(tex, Rect2(-w * 0.5, top + h - cap, w, cap), Rect2(0, 32 - cap, 16, cap))
