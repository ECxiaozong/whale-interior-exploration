extends Node
## Autoload as AccessibilityManager. Use the helpers at the host's damage and FX decision points.
signal settings_changed
signal caption_requested(cue: String, chinese: String, english: String)
const SPEEDS := [70, 80, 90, 100]
const PATTERN := preload("colorblind_pattern_overlay.gdshader")
const CAPTION_VIEW := preload("caption_capsule.gd")
const WALLS := preload("res://assets/environment/tilesets/wall_2x2_tileset.tres")
const KINDS := ["Hard Bone", "Soft Flesh", "Slick Hard", "Mucus Soft"]
const CUES := {
	"shrimp_shoot_hard": ["虾枪 · 硬壁回弹", "Shrimp • hard recoil"],
	"shrimp_shoot_soft_muffled": ["虾枪 · 软壁闷响", "Shrimp • muffled hit"],
	"octo_slip_mucus": ["章鱼 · 黏壁打滑", "Octopus • slipping"],
	"shrimp_break_rock": ["硬骨 · 碎裂", "Bone • shattering"],
	"octo_k17_heavy_yank": ["锈锚 · 拔出", "Anchor • torn free"],
	"hippo_eat_orange": ["橘子 · 咀嚼", "Orange • crunch"],
	"altar_save_chime": ["祭坛 · 钟声", "Altar • chime"],
	"whale_ghost_roar": ["鲸魂 · 逼近", "Whale ghost • roar"]
}
var speed_percent := 100
var extra_hearts := false
var acid_safe := false
var flash_reduction := 0
var hitstop_reduction := 0
var high_contrast := false
var captions := false
var timer_hud := false
var single_stick := false
var config_path := "user://wr_assist.cfg"
var _materials: Array[ShaderMaterial] = []

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for kind in 4:
		var mat := ShaderMaterial.new()
		mat.shader = PATTERN
		mat.set_shader_parameter("material_kind", kind)
		_materials.append(mat)
	var config := ConfigFile.new()
	if FileAccess.file_exists(config_path) and config.load(config_path) == OK:
		configure(config.get_value("assist", "settings", {}), false)
	else:
		configure({}, false)

## Partial updates. Invalid speed leaves the current tier selected.
func configure(options: Dictionary, persist := true) -> void:
	var speed := int(options.get("speed_percent", speed_percent))
	if speed in SPEEDS:
		speed_percent = speed
	extra_hearts = bool(options.get("extra_hearts", extra_hearts))
	acid_safe = bool(options.get("acid_safe", acid_safe))
	flash_reduction = clampi(int(options.get("flash_reduction", flash_reduction)), 0, 100)
	hitstop_reduction = clampi(int(options.get("hitstop_reduction", hitstop_reduction)), 0, 100)
	var patterns := bool(options.get("high_contrast", high_contrast))
	if patterns != high_contrast:
		high_contrast = patterns
		_update_tiles()
	timer_hud = bool(options.get("timer_hud", timer_hud))
	captions = bool(options.get("captions", captions))
	single_stick = bool(options.get("single_stick", single_stick))
	Engine.time_scale = speed_percent / 100.0
	for mat in _materials:
		mat.set_shader_parameter("strength", 1.0 if high_contrast else 0.0)
	if has_node("/root/WRInput"):
		get_node("/root/WRInput").set("single_stick", single_stick)
	if persist:
		var config := ConfigFile.new()
		var values := {}
		for key in ["speed_percent", "extra_hearts", "acid_safe", "flash_reduction", "hitstop_reduction", "high_contrast", "captions", "single_stick", "timer_hud"]:
			values[key] = get(key)
		config.set_value("assist", "settings", values)
		if config.save(config_path) != OK:
			push_warning("Could not save assist settings")
	for item in get_tree().get_nodes_in_group("pixel_effect"):
		refresh_effect(item)
	settings_changed.emit()

func _update_tiles() -> void:
	var walls := WALLS.get_source(0) as TileSetAtlasSource
	for index in walls.get_tiles_count():
		var data := walls.get_tile_data(walls.get_tile_id(index), 0)
		var kind := KINDS.find(data.get_custom_data("material_name"))
		data.material = wall_material(kind) if high_contrast else null

## Materials belong to the drawable, so masks, flash modes and reveal envelopes
## never bleed between instances. Groups release nodes automatically on exit.
func bind_effect(item: CanvasItem, shader: Shader, levels: Dictionary) -> ShaderMaterial:
	var material := item.material as ShaderMaterial
	if material == null or material.shader != shader:
		material = ShaderMaterial.new()
		material.shader = shader
		item.material = material
	item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	item.set_meta("effect_levels", levels)
	item.add_to_group("pixel_effect")
	refresh_effect(item)
	return material

func refresh_effect(item: CanvasItem) -> void:
	var levels: Dictionary = item.get_meta("effect_levels")
	for param in levels:
		item.material.set_shader_parameter(param, float(levels[param]) * flash_alpha(1.0))

func max_hearts() -> int:
	return 5 if extra_hearts else 3

func damage(source: String, half_hearts: int) -> int:
	return 0 if acid_safe and source == "acid" else maxi(half_hearts, 0)

func flash_alpha(base_alpha: float) -> float:
	return clampf(base_alpha, 0.0, 1.0) * (1.0 - flash_reduction / 100.0)

func hitstop_frames(base_frames: int) -> int:
	return roundi(maxi(0, base_frames) * (1.0 - hitstop_reduction / 100.0))

func wall_material(kind: int) -> ShaderMaterial:
	if kind < 0 or kind >= _materials.size():
		return null
	return _materials[kind]

func sound_cue(id: String) -> void:
	if captions and CUES.has(id):
		caption_requested.emit(id, CUES[id][0], CUES[id][1])

func add_caption_capsule(hud: Control) -> CAPTION_VIEW:
	var capsule := CAPTION_VIEW.new()
	hud.add_child(capsule)
	caption_requested.connect(capsule.show_cue)
	settings_changed.connect(capsule.hide)
	return capsule
