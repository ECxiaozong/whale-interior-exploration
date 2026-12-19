extends Node2D
## 多层嵌套深海洞腔生态造景系统：远景弯肋拱券与静谧遗迹（z=-3）+ 程序化水帘垂瀑（z=-2）+ 物理分拢植披与有机岩缘（z=1）+ 凝水滴落涟漪与受惊生灵（z=2）+ 洞口前景视差暗剪影（z=4）。

const WATERFALL_SHADER := preload("res://scripts/cavern_waterfall.gdshader")
const ArchLayer := preload("res://scripts/cavern_arch_layer.gd")
const FloraLayer := preload("res://scripts/cavern_flora_layer.gd")
const Act5DreamFloraLayer := preload("res://scripts/act5_dream_flora_layer.gd")
const EcologyLayer := preload("res://scripts/cavern_ecology_layer.gd")
const CanopyLayer := preload("res://scripts/cavern_canopy_layer.gd")
const NeonRimLayer := preload("res://scripts/cavern_neon_rim.gd")

const ACT_PALETTES := {
	1: { # 口腔：深海靛蓝 + 宝石荧光青苔 + 微珊瑚点缀
		"back_wall": Color("#0b1a36"), "back_rib": Color("#16305c"),
		"stal": Color("#2a5082"), "stal_hi": Color("#5c98c9"),
		"kelp": Color("#104854"), "kelp_tip": Color("#3ae0c8"),
		"moss": Color("#1a6e7c"), "moss_glow": Color("#50f5e8"),
		"coral": Color("#d95f86"), "fg": Color("#040914")
	},
	2: { # 胃袋：暗绿酸雾 + 荧光孢子
		"back_wall": Color("#13261d"), "back_rib": Color("#1e3b2b"),
		"stal": Color("#3d5c46"), "stal_hi": Color("#648c6a"),
		"kelp": Color("#21472c"), "kelp_tip": Color("#6fd44e"),
		"moss": Color("#3b7336"), "moss_glow": Color("#b2ff59"),
		"coral": Color("#b86b42"), "fg": Color("#050d08")
	},
	3: { # 肺腔：幽青气道 + 气囊绒须
		"back_wall": Color("#102433"), "back_rib": Color("#1c3a4f"),
		"stal": Color("#415e73"), "stal_hi": Color("#6c93ab"),
		"kelp": Color("#1b465c"), "kelp_tip": Color("#5ec8f0"),
		"moss": Color("#2a6780"), "moss_glow": Color("#6ee8ff"),
		"coral": Color("#6c8cd6"), "fg": Color("#040a10")
	},
	4: { # 心脏：暗红血腔 + 紫蓝微光菌
		"back_wall": Color("#26101a"), "back_rib": Color("#3d1a29"),
		"stal": Color("#633343"), "stal_hi": Color("#945064"),
		"kelp": Color("#47172a"), "kelp_tip": Color("#c94f78"),
		"moss": Color("#5e2445"), "moss_glow": Color("#e07bff"),
		"coral": Color("#e8687a"), "fg": Color("#0d0408")
	},
	5: { # 鲸脑：深渊靛紫 + 神经星苔
		"back_wall": Color("#12122b"), "back_rib": Color("#201f47"),
		"stal": Color("#3f3c73"), "stal_hi": Color("#6b67ab"),
		"kelp": Color("#231f54"), "kelp_tip": Color("#8b78ff"),
		"moss": Color("#3a337a"), "moss_glow": Color("#9ce6ff"),
		"coral": Color("#b875ff"), "fg": Color("#05050f")
	},
	6: { # 逃亡与海面：暮暗古骨 + 破晓暖苔
		"back_wall": Color("#1c1c29"), "back_rib": Color("#2e2c3d"),
		"stal": Color("#524a52"), "stal_hi": Color("#85777a"),
		"kelp": Color("#263b42"), "kelp_tip": Color("#68bfa8"),
		"moss": Color("#4c6958"), "moss_glow": Color("#ffe27a"),
		"coral": Color("#e68a5c"), "fg": Color("#08080d")
	},
}

var _arch_layer: Node2D
var _flora_layer: Node2D
var _ecology_layer: Node2D
var _canopy_layer: Node2D
var _neon_layer: Node2D
var _waterfall_count := 0
var _waterfall_plunges: Array[Vector2] = []

func _collect_blocked_rects(room: Node) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if room == null or not ("entities" in room):
		return out
	for node in room.entities.values():
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var sz: Vector2 = node.get_meta("size", Vector2(16, 16))
		out.append(Rect2((node as Node2D).position - sz * 0.5, sz))
	return out

func setup(grid: Node, hero: Node2D, act: int, bounds: Vector2, room: Node = null) -> void:
	name = "CavernDecor"
	var clamped_act := clampi(act, 1, 6)
	var realm := str(room.settings.get("act5_realm", "")) if (room != null and room.get("settings") is Dictionary) else ""
	var temple := clamped_act == 5 and room != null and ((room.has_method("mirror_y_px") and float(room.mirror_y_px()) > 0.0) or realm in ["upper", "lower"])
	var preset_name := ""
	if room != null and ("settings" in room) and room.settings is Dictionary:
		preset_name = str(room.settings.get("light_preset", ""))
	var neon_preset: Dictionary = NeonRimLayer.resolve_preset(clamped_act, preset_name)
	var pal: Dictionary = (ACT_PALETTES[clamped_act] as Dictionary).duplicate()
	pal["moss_glow"] = neon_preset.flora
	pal["coral"] = Color(neon_preset.flora).lerp(Color("#8c4a7e"), 0.55)
	pal["fg"] = Color("#040712")
	if grid == null or grid._terrain_w <= 0 or grid._terrain_raw.is_empty():
		return
	# 珠母嵌画已包含拱肩、灯饰和花纹，避免再用垂藤遮住浮雕。
	if room != null and room.settings.get("visual_theme", "") == "pearl_inlay":
		return
	# 肺林自带树冠、根须、飘絮，不再叠加洞柱和水草。
	if grid.has_node("LungForest") and grid.get_node("LungForest").theme != "airway":
		return
	var w: int = grid._terrain_w
	var h: int = grid._terrain_h
	var raw: PackedInt32Array = grid._terrain_raw
	var offset: Vector2 = grid.terrain.position
	var blocked := _collect_blocked_rects(room)
	var water_rects: Array[Rect2] = []
	for p in grid.water_pools:
		water_rects.append(p.rect)
	var water_fx: Node = room.water_fx if (room != null and ("water_fx" in room)) else null

	if not temple:
		_arch_layer = ArchLayer.new()
		_arch_layer.name = "BackWallDepth"
		_arch_layer.z_index = -3
		_arch_layer.configure(w, h, raw, offset, pal, clamped_act, blocked)
		if clamped_act in [1, 2, 3, 4]:
			_arch_layer.visible = false
		add_child(_arch_layer)

		var forced_col := -2
		if room != null and ("settings" in room) and room.settings is Dictionary and room.settings.has("waterfall_col"):
			forced_col = int(room.settings.get("waterfall_col", -2))
		_setup_waterfalls(w, h, raw, offset, grid.water_pools, clamped_act, forced_col)

	var hidden_rects: Array[Rect2] = []
	var dark_pockets: Array = []
	var tendril_rects: Array[Rect2] = []
	if room != null and ("by_kind" in room):
		for dp in room.by_kind.get("DarkPocket", []):
			if is_instance_valid(dp) and ("box_size" in dp):
				dark_pockets.append(dp)
				hidden_rects.append(Rect2((dp as Node2D).position - dp.box_size * 0.5, dp.box_size))
		for dec in room.by_kind.get("DecorProp", []):
			if is_instance_valid(dec):
				var df: Dictionary = dec.get_meta("fields", {})
				if str(df.get("sprite", "")) == "tendril_veil":
					var dsz: Vector2 = dec.get_meta("size", Vector2(16, 32))
					tendril_rects.append(Rect2((dec as Node2D).position - dsz * 0.5, dsz))

	if clamped_act == 5:
		_flora_layer = Act5DreamFloraLayer.new()
		_flora_layer.name = "EdgeFloraAndTrim"
		_flora_layer.z_index = 1
		_flora_layer.configure(w, h, raw, offset, pal, hero, blocked, water_rects, room)
		add_child(_flora_layer)
	else:
		_flora_layer = FloraLayer.new()
		_flora_layer.name = "EdgeFloraAndTrim"
		_flora_layer.z_index = 1
		_flora_layer.configure(w, h, raw, offset, pal, hero, blocked, water_rects, dark_pockets, tendril_rects)
		add_child(_flora_layer)

	if not temple:
		_neon_layer = NeonRimLayer.new()
		_neon_layer.name = "NeonRimAndFireflies"
		_neon_layer.z_index = 2
		_neon_layer.configure(w, h, raw, offset, clamped_act, preset_name, hidden_rects)
		add_child(_neon_layer)

	if not temple:
		_ecology_layer = EcologyLayer.new()
		_ecology_layer.name = "CavernEcology"
		_ecology_layer.z_index = 2
		_ecology_layer.configure(w, h, raw, offset, pal, hero, water_fx, grid.water_pools, _flora_layer.drip_anchors(), _waterfall_plunges, blocked)
		add_child(_ecology_layer)

		_canopy_layer = CanopyLayer.new()
		_canopy_layer.name = "ForegroundFrame"
		_canopy_layer.z_index = 4
		_canopy_layer.configure(w, h, raw, offset, bounds, pal, blocked)
		add_child(_canopy_layer)

	# 秤房需要一眼读出两个落差。收淡枝影、吊须和萤点，留出箱子弹道与风向提示。
	if act == 3 and room != null and room.by_kind.has("Act3Seesaw"):
		room.backdrop.get_node("Near").hide()
		room.backdrop.get_node("Mid").modulate.a = 0.28
		_arch_layer.modulate.a = 0.28
		_flora_layer.modulate.a = 0.25
		_neon_layer.modulate.a = 0.4
		_ecology_layer.modulate.a = 0.25

func on_shot(world_pos: Vector2) -> void:
	if _flora_layer != null:
		_flora_layer.disturb(world_pos, 46.0, 64.0)
	if _ecology_layer != null:
		_ecology_layer.disturb(world_pos, 96.0)

func waterfall_count() -> int:
	return _waterfall_count

func flora_layer() -> Node2D:
	return _flora_layer

func ecology_layer() -> Node2D:
	return _ecology_layer

func canopy_layer() -> Node2D:
	return _canopy_layer

## forced_col：房间可选属性 waterfall_col（-2=自动取中间列，-1=本房不生成落水帘，≥0=指定列），
## 供 Boss 房等英雄房把水帘挪开视觉焦点。
func _setup_waterfalls(w: int, h: int, raw: PackedInt32Array, offset: Vector2, pools: Array, act: int, forced_col := -2) -> void:
	_waterfall_count = 0
	_waterfall_plunges.clear()
	if pools.is_empty() or act == 5 or forced_col == -1:
		return # 第五幕大脑保留静谧镜面水，不加落水帘
	for p in pools:
		var kind: int = int(p.kind)
		if kind != 1 and kind != 2:
			continue
		var rect: Rect2 = p.rect
		var col0 := clampi(int(floorf((rect.position.x - offset.x) / 16.0)) + 1, 1, w - 2)
		var col1 := clampi(int(floorf((rect.end.x - offset.x) / 16.0)) - 1, col0, w - 2)
		var surf_row := clampi(int(floorf((rect.position.y - offset.y) / 16.0)), 2, h - 1)
		var candidates: Array[Dictionary] = []
		for cx in range(col0, col1 + 1):
			var top_row := surf_row - 1
			while top_row > 0 and raw[top_row * w + cx] == 0:
				top_row -= 1
			var span := surf_row - (top_row + 1)
			if span >= 4:
				candidates.append({"x": cx, "top": top_row + 1, "span": span})
		if candidates.is_empty():
			continue
		var picked: Dictionary = candidates[candidates.size() / 2]
		if forced_col >= 0:
			var hit := candidates.filter(func(c): return int(c.x) == forced_col)
			if hit.is_empty():
				continue
			picked = hit[0]
		var wf := ColorRect.new()
		wf.name = "CavernWaterfall_%d" % _waterfall_count
		wf.z_index = -2
		wf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wf_w := 12.0 if kind == 1 else 10.0
		var wx := offset.x + float(picked.x) * 16.0 + (16.0 - wf_w) * 0.5
		var wy := offset.y + float(picked.top) * 16.0 - 2.0
		var wh := maxf(24.0, rect.position.y - wy + 4.0)
		wf.position = Vector2(wx, wy)
		wf.size = Vector2(wf_w, wh)
		var mat := ShaderMaterial.new()
		mat.shader = WATERFALL_SHADER
		if kind == 2:
			mat.set_shader_parameter("core_color", Color(0.18, 0.52, 0.18, 0.40))
			mat.set_shader_parameter("foam_color", Color(0.56, 0.78, 0.36, 0.48))
			mat.set_shader_parameter("flow_speed", 3.6)
		else:
			mat.set_shader_parameter("core_color", Color(0.14, 0.44, 0.88, 0.76))
			mat.set_shader_parameter("foam_color", Color(0.68, 0.97, 1.0, 0.96))
			mat.set_shader_parameter("flow_speed", 4.6)
		mat.set_shader_parameter("seed_phase", float(picked.x) * 1.73)
		mat.set_shader_parameter("rect_px", Vector2(wf_w, wh))
		wf.material = mat
		add_child(wf)
		_waterfall_plunges.append(Vector2(wx + wf_w * 0.5, rect.position.y + 1.0))
		_waterfall_count += 1
		if _waterfall_count >= 2:
			break




