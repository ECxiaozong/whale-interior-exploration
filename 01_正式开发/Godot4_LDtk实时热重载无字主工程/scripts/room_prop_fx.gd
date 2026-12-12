extends RefCounted

const Grid := preload("res://scripts/room_grid.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const ForegroundArchFX := preload("res://scripts/foreground_arch_fx.gd")
const SkullLanternFX := preload("res://scripts/skull_lantern_fx.gd")
const HoppingBeanFX := preload("res://scripts/hopping_bean_fx.gd")
const Act3MuralFX := preload("res://scripts/act3_mural_fx.gd")
const Act5TemplePropsFX := preload("res://scripts/act5_temple_props_fx.gd")
const ORGAN_PROPS := preload("res://assets/environment/props/organ_landmarks.png")
const MEMORY_VAULT := preload("res://assets/environment/act5_temple/bg_memory_vault.png")
const EXTRA_PROPS := preload("res://assets/environment/props/extra_props_decor_sheet.png")

static func make_decor(f: Dictionary, pos: Vector2, size: Vector2, act: int, additive_material: Callable) -> Node2D:
	var node: Node2D
	var sp_name := str(f.sprite)
	var is_foreground := bool(f.get("foreground", false)) or sp_name in ["fg_pillar", "fg_bridge"]
	if sp_name == "skull_lantern":
		var sl := SkullLanternFX.new()
		sl.configure(pos, str(f.get("patrol_axis", "x")), float(f.get("patrol_px", 96.0)),
			float(f.get("patrol_speed", 0.85)), Atmosphere.light_texture(), additive_material.call())
		node = sl
	elif sp_name.begins_with("temple_") and Act5TemplePropsFX.supports(sp_name):
		node = Act5TemplePropsFX.build(sp_name, size, additive_material)
	elif sp_name == "hopping_bean":
		var bean := HoppingBeanFX.new()
		bean.configure(pos, Atmosphere.light_texture(), additive_material.call())
		node = bean
	elif sp_name == "organ_memory_vault":
		# 单屏静态远景压在原神殿背景之上，始终让出中景、机关和镜轴。
		var vault := Sprite2D.new()
		vault.z_index = -11
		vault.texture = MEMORY_VAULT
		vault.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		vault.scale = size / MEMORY_VAULT.get_size()
		vault.modulate = Color(0.72, 0.69, 0.74)
		node = vault
	elif sp_name == "mural_whale_sacrifice":
		node = Act3MuralFX.build(size)
	elif sp_name in ["mural_pelican", "mural_shrimp_grant"]:
		node = Node2D.new()
		node.z_index = -1
		var art := Sprite2D.new()
		art.texture = load("res://assets/environment/props/mural_shrimp_grant.png")
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var tw := float(art.texture.get_width()) if art.texture != null else 80.0
		var th := float(art.texture.get_height()) if art.texture != null else 48.0
		art.scale = Vector2(minf(size.x / tw, size.y / th), minf(size.x / tw, size.y / th)) * 1.15
		art.modulate = Color(0.84, 0.92, 0.98, 0.90)
		node.add_child(art)
	elif sp_name in ["fg_pillar", "fg_bridge"]:
		var fg := ForegroundArchFX.new()
		fg.z_index = 6 if is_foreground else -2
		fg.configure(sp_name, size, act, pos)
		node = fg
	else:
		node = Node2D.new()
		node.z_index = 6 if is_foreground else -2
		var organ := sp_name.begins_with("organ_")
		var sheet := "res://assets/environment/props/organ_landmarks.json" if organ else "res://assets/environment/props/extra_props_decor_sheet.json"
		var extra_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(sheet))
		if extra_doc is Dictionary and extra_doc.get("sprites", {}).has(sp_name):
			var box: Array = extra_doc.sprites[sp_name]
			var art := Sprite2D.new()
			art.texture = ORGAN_PROPS if organ else EXTRA_PROPS
			art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			art.region_enabled = true
			art.region_rect = Rect2(box[0], box[1], box[2], box[3])
			art.scale = size / Vector2(box[2], box[3])
			if sp_name in ["shrine_pillar", "ribcage_arch", "moving_platform_l", "moving_platform_m", "moving_platform_r", "depth_ruler", "bone_gate", "human_skeleton"]:
				var bone_mat := Grid.bone_palette_material(act)
				if bone_mat != null:
					art.material = bone_mat
			if sp_name.begins_with("mural_"):
				art.modulate = Color(0.50, 0.62, 0.76, 0.70)
			elif is_foreground:
				art.modulate = Color(0.66, 0.72, 0.76, 1.0)
			node.add_child(art)
			if sp_name == "glow_anemone":
				# 感应式深海微光：默认走近（<=116px）才苏醒；勾选 always_lit 时全屏保持柔和常亮路标。
				var always_lit := bool(f.get("always_lit", false))
				var bio_art := Sprite2D.new()
				bio_art.texture = EXTRA_PROPS
				bio_art.region_enabled = true
				bio_art.region_rect = art.region_rect
				bio_art.scale = art.scale
				var bio_mat := CanvasItemMaterial.new()
				bio_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
				bio_art.material = bio_mat
				bio_art.modulate = Color(0.45, 0.92, 0.96, 0.62 if always_lit else 0.0)
				var halo := Sprite2D.new()
				halo.texture = Atmosphere.light_texture()
				halo.scale = Vector2(0.28, 0.28) if always_lit else Vector2(0.24, 0.24)
				var halo_mat := CanvasItemMaterial.new()
				halo_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
				halo_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
				halo.material = halo_mat
				halo.modulate = Color(0.28, 0.88, 0.94, 0.28 if always_lit else 0.0)
				node.add_child(halo)
				node.add_child(bio_art)
				node.set_meta("bio_art", bio_art)
				node.set_meta("bio_halo", halo)
				node.set_meta("bio_always_lit", always_lit)
				node.set_meta("bio_glow", 1.0 if always_lit else 0.0)
	return node

# 跨房烛保留火芯，接收端只显示镶嵌的灯石。箱形承盘只在有效配重落位后亮起。
class SignalMark extends Node2D:
	var shape: String
	var active := false

	func _init(kind: String) -> void:
		name = "SignalMark"
		shape = kind
		z_index = 1

	func set_active(value: bool) -> void:
		active = value
		queue_redraw()

	func _draw() -> void:
		var ink := Color("#10172d")
		var rim := Color("#8379b9") if shape != "crate" else Color("#c39558")
		var light := Color("#95ffdf") if active else Color("#f1d09c")
		if shape == "crate":
			if not active:
				draw_rect(Rect2(-5, -10, 10, 9), ink)
				draw_rect(Rect2(-4, -9, 8, 7), rim)
				draw_rect(Rect2(-3, -8, 6, 5), ink)
				for x in 5:
					draw_rect(Rect2(x - 2, x - 8, 1, 1), light)
					draw_rect(Rect2(2 - x, x - 8, 1, 1), light)
			for side in [-1, 1]:
				draw_rect(Rect2(side * 8 - 1, -3, 2, 4), light)
			return
		if shape == "indicator":
			draw_rect(Rect2(-6, -4, 12, 9), ink)
			draw_rect(Rect2(-5, -5, 10, 9), rim)
			draw_rect(Rect2(-4, -4, 8, 7), ink)
			for y in range(-3, 3):
				var half := 3 - floori(absf(y + 0.5))
				draw_rect(Rect2(-half, y, half * 2, 1), Color("#f4baff") if active else Color("#514576"))
			if active:
				draw_rect(Rect2(-1, -2, 2, 3), Color("#fff5ff"))
		for side in [-1, 1]:
			draw_rect(Rect2(side * 6 - 1, 3, 2, 3), rim)
			draw_rect(Rect2(side * 5 - 2, 5, 4, 1), light)

static func setup_plate(node: Node2D, size: Vector2, f: Dictionary, idle_glow: Color) -> void:
	_setup_plate_art(node, size)
	var art := node.get_node("Art") as Sprite2D
	idle_glow.a = clampf(float(f.get("glow_strength",idle_glow.a)),0.0,1.0)
	node.set_meta("idle_glow",idle_glow)
	var plate_glow := node.get_node("Glow") as Sprite2D
	plate_glow.self_modulate = idle_glow
	if f.has("glow_strength"):
		plate_glow.scale = Vector2(size.x+20.0,14.0)/plate_glow.texture.get_size()
	if f.get("high_visibility",false):
		node.z_index = 20
		var bright_material := CanvasItemMaterial.new()
		bright_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		art.material = bright_material
		art.scale = Vector2(maxf(20.0,size.x)/16.0,1.0)
		art.position.y = size.y*.5-8.0
		art.modulate = Color("#ffe26d")
		idle_glow = Color(1.0,.78,.14,.9)
		node.set_meta("idle_glow",idle_glow)
		plate_glow.self_modulate = idle_glow
		plate_glow.scale = Vector2(42,24)/plate_glow.texture.get_size()
		var bright_add := CanvasItemMaterial.new()
		bright_add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		bright_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		plate_glow.material = bright_add
		var rim := Line2D.new()
		rim.name = "PlateRim"
		rim.points = PackedVector2Array([Vector2(-10,2),Vector2(-10,-4),Vector2(10,-4),Vector2(10,2),Vector2(-10,2)])
		rim.width = 1.0
		rim.default_color = Color("#fff2a0")
		rim.material = bright_material
		node.add_child(rim)

static var _plate_textures: Array[ImageTexture] = []

static func plate_texture(pressed: bool) -> ImageTexture:
	if _plate_textures.is_empty():
		var rim := Color("#070c1a")
		var base_d := Color("#16264a")
		var base_m := Color("#2e4f82")
		var base_h := Color("#5488b8")
		var pad_hi := Color("#e8f8ff")
		var pad_mid := Color("#8bc2de")
		var pad_sh := Color("#3a5c8a")
		var amb_hi := Color("#fff4b8")
		var amb_m := Color("#f2b844")
		var amb_d := Color("#b86c1c")
		var cya_hi := Color("#e6fff8")
		var cya_m := Color("#4ce8c8")
		var cya_d := Color("#1a8c7c")
		for state in 2:
			var is_down := state == 1
			var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			# 1. 底座（紧贴格子最底行 y=13..15，彻底消除悬空！）
			for x in range(0, 16):
				img.set_pixel(x, 15, rim)
				img.set_pixel(x, 14, base_m if (x >= 1 and x <= 14) else rim)
				img.set_pixel(x, 13, base_h if (x >= 2 and x <= 13) else (base_d if (x == 1 or x == 14) else rim))
			# 2. 踏板本体（未踩抬起在 y=9..12，踩下物理压沉 2px 到 y=11..13）
			var py := 11 if is_down else 9
			for x in range(2, 14):
				img.set_pixel(x, py, pad_hi if (x >= 3 and x <= 12) else pad_mid)
				img.set_pixel(x, py + 1, pad_mid if (x >= 3 and x <= 12) else pad_sh)
				img.set_pixel(x, py + 2, rim)
			img.set_pixel(1, py + 1, rim)
			img.set_pixel(14, py + 1, rim)
			if not is_down:
				# 抬起态可见底部压缩槽暗影，一眼看出“可踩下”
				for x in range(3, 13):
					img.set_pixel(x, 12, base_d if (x % 3 != 0) else rim)
			# 3. 中央锁芯宝石（未踩暖琥珀金呼应骨锁门，踩下亮起荧光青绿！）
			var gh := cya_hi if is_down else amb_hi
			var gm := cya_m if is_down else amb_m
			var gd := cya_d if is_down else amb_d
			for x in range(6, 10):
				img.set_pixel(x, py, gh if (x == 7 or x == 8) else gm)
				img.set_pixel(x, py + 1, gm if (x == 7 or x == 8) else gd)
			img.set_pixel(5, py, rim)
			img.set_pixel(10, py, rim)
			_plate_textures.append(ImageTexture.create_from_image(img))
	return _plate_textures[1 if pressed else 0]

static func _setup_plate_art(node: Node2D, size: Vector2) -> void:
	var art := node.get_node("Art") as Sprite2D
	art.texture = plate_texture(false)
	art.region_enabled = false
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.scale = Vector2(maxf(1.0, size.x / 16.0), 1.0)
	art.position = Vector2(0.0, size.y * 0.5 - 8.0)
