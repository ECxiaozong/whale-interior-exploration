extends RefCounted

const Grid := preload("res://scripts/room_grid.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const ForegroundArchFX := preload("res://scripts/foreground_arch_fx.gd")
const SkullLanternFX := preload("res://scripts/skull_lantern_fx.gd")
const EchoConchFX := preload("res://scripts/echo_conch_fx.gd")
const LadderPair := preload("res://scripts/ladder_pair.gd")
const WorldlineEcho := preload("res://scripts/worldline_echo_fx.gd")
const HoppingBeanFX := preload("res://scripts/hopping_bean_fx.gd")
const FairyFountainFX := preload("res://scripts/fairy_fountain_fx.gd")
const PufferKirbyFX := preload("res://scripts/puffer_kirby_fx.gd")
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
	elif sp_name == "echo_conch":
		var shell := EchoConchFX.new()
		shell.configure(int(f.get("echo_variant", 0)), Atmosphere.light_texture(), additive_material.call())
		node = shell
	elif sp_name == "ladder_pair":
		node = LadderPair.new()
	elif sp_name == "straw_hat":
		node = preload("res://scripts/keepsake_art.gd").straw_hat()
	elif sp_name == "worldline_echo":
		node = WorldlineEcho.new()
	elif sp_name == "fairy_fountain":
		node = FairyFountainFX.new()
	elif sp_name == "puffer_dream_tree":
		var pk := PufferKirbyFX.new()
		pk.configure(float(f.get("flight_dx", 0.0)), float(f.get("flight_dy", 0.0)))
		node = pk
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
	elif sp_name == "mural_wing_votive":
		node = Votive.new()
	elif sp_name == "mural_whale_sacrifice":
		node = Act3MuralFX.build(size)
	elif sp_name == "mural_act5_mirror_carry":
		node = Node2D.new()
		node.z_index = -1
		var art := Sprite2D.new()
		art.texture = load("res://assets/environment/props/mural_act5_mirror_carry.png")
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var tw := float(art.texture.get_width()) if art.texture != null else 128.0
		var th := float(art.texture.get_height()) if art.texture != null else 96.0
		art.scale = size / Vector2(tw, th)
		art.modulate = Color(0.92, 0.90, 0.90, 0.94)
		node.add_child(art)
	elif sp_name in ["mural_sea_academy", "mural_sea_socrates"]:
		node = Node2D.new()
		node.z_index = -1
		var art := Sprite2D.new()
		var tex_path := "res://assets/environment/props/mural_sea_academy.png" if sp_name == "mural_sea_academy" else "res://assets/environment/props/mural_sea_socrates.png"
		art.texture = load(tex_path)
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.flip_h = bool(f.get("flip_h", false))
		art.flip_v = bool(f.get("flip_v", false))
		var tw := float(art.texture.get_width()) if art.texture != null else (160.0 if sp_name == "mural_sea_academy" else 144.0)
		var th := float(art.texture.get_height()) if art.texture != null else 96.0
		art.scale = size / Vector2(tw, th)
		art.modulate = Color(0.90, 0.90, 0.92, 0.94)
		node.add_child(art)
	elif sp_name in ["pillar_hippo_clean", "pillar_hippo_corrupt"]:
		node = Node2D.new()
		node.z_index = 6 if is_foreground else -2
		var art := Sprite2D.new()
		var is_clean := sp_name == "pillar_hippo_clean"
		var tex_path := "res://assets/environment/props/pillar_hippo_clean.png" if is_clean else "res://assets/environment/props/pillar_hippo_corrupt.png"
		art.texture = load(tex_path)
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.flip_h = bool(f.get("flip_h", false))
		art.flip_v = bool(f.get("flip_v", false))
		var tw := float(art.texture.get_width()) if art.texture != null else 32.0
		var th := float(art.texture.get_height()) if art.texture != null else (48.0 if is_clean else 64.0)
		art.scale = size / Vector2(tw, th)
		art.modulate = Color(0.95, 0.96, 0.99, 0.98) if is_clean else Color(0.96, 0.92, 0.94, 0.98)
		node.add_child(art)
		# 柱头承重接缝阴影：增强女神柱托住上方/下方墙体的建筑实感
		var cap_shadow := ColorRect.new()
		cap_shadow.color = Color(0.14, 0.17, 0.26, 0.28) if is_clean else Color(0.05, 0.01, 0.03, 0.42)
		cap_shadow.size = Vector2(size.x * 0.84, 2.0)
		cap_shadow.position = Vector2(-size.x * 0.42, (size.y * 0.5 - 2.0) if art.flip_v else (-size.y * 0.5))
		node.add_child(cap_shadow)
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

# 跨房烛的接收端通常只显示灯石，第五幕保留完整烛身。
static func attach_candle_mark(candle: Node2D, indicator: bool, act: int) -> void:
	var art: Sprite2D = candle.get_node("Art")
	art.visible = not indicator or act == 5
	# 镜殿两端都显示双面烛，用底座标记区分。相邻紫光不能把未燃替身照成亮烛。
	var shape := "indicator" if indicator else "source"
	if act == 5 and indicator:
		art.modulate = Color(0.72, 0.70, 0.84)
		art.self_modulate = Color(0.62, 0.64, 0.75)
	candle.add_child(SignalMark.new("mirror_" + shape if act == 5 else shape))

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
		if shape == "mirror_indicator":
			# 菱形嵌在托座中央，留出两侧面孔和上方火芯。
			draw_rect(Rect2(-3, 5, 6, 3), ink)
			var gem := Color("#95ffdf") if active else Color("#c5affe")
			draw_rect(Rect2(-2, 6, 4, 1), gem)
			draw_rect(Rect2(-1, 5, 2, 3), gem)
			return
		if shape == "mirror_source":
			for side in [-1, 1]:
				draw_rect(Rect2(side * 5 - 2, 6, 4, 1), light)
			return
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

class Votive extends Node2D:
	# 中轴两侧对称的珐琅砖。坐标由 Tiled 壁画中心决定。
	func _draw() -> void:
		var ivory := Color("#e3e8ed")
		var glint := Color("#62b5dd")
		var rows := [
			".......bb.",
			"......bwb.",
			".....bwb..",
			"...b.bwb..",
			".....bwwbb",
			"......bwww",
			".......wbb",
			"....bb.wbb",
			"..bbbb.bww",
			"b..bccb.bb",
			"..bbbccccb",
			"....ccccbb",
			".b.cbbcbbb",
			"...b.bb.bb",
			".........b",
			".....c.c..",
			"....ccbcbb",
			".....cccbb"]
		for side in [-1,1]:
			for y in rows.size():
				for x in 10:
					var cell: String = rows[y][x]
					if cell==".":
						continue
					var at := Vector2(side*(10-x)*16-8,y*16-144)
					var ink := ivory if cell=="w" else glint if cell=="c" else Color("#294c77")
					draw_rect(Rect2(at,Vector2(16,16)),ink.darkened(0.62))
					draw_rect(Rect2(at+Vector2.ONE,Vector2(14,13)),ink)
					draw_rect(Rect2(at+Vector2(2,1),Vector2(12,1)),ink.lightened(0.25))
					if cell=="c":
						for j in 11:
							draw_rect(Rect2(at+Vector2(2+j,12-j),Vector2(2,1)),ivory)
		draw_rect(Rect2(-5,-96,10,128),Color("#112642"))
		draw_rect(Rect2(-3,-95,6,126),ivory)
		for y in 8:
			draw_rect(Rect2(-3,-96+16*y,6,1),Color("#7497b1"))
