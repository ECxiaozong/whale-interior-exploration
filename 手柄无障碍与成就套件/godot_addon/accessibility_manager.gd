extends Node
## Autoload as WRAssist. Use the helpers at the host's damage and FX decision points.
signal settings_changed
signal caption_requested(cue: String, chinese: String, english: String)
const SPEEDS := [70, 80, 90, 100]
const PATTERN := preload("colorblind_pattern_overlay.gdshader")
const CAPTION_VIEW := preload("caption_capsule.gd")
const PAUSE_MENU := preload("pause_menu.gd")
const CUES := {
	"shrimp_shoot_hard": ["虾枪 · 硬壁回弹", "Shrimp • hard recoil"],
	"shrimp_shoot_soft_muffled": ["虾枪 · 软壁闷响", "Shrimp • muffled hit"],
	"octo_slip_mucus": ["章鱼 · 黏壁打滑", "Octopus • slipping"],
	"whale_ghost_roar": ["鲸魂 · 逼近", "Whale ghost • roar"]
}
var speed_percent := 100
var extra_hearts := false
var acid_safe := false
var flash_reduction := 0
var hitstop_reduction := 0
var high_contrast := false
var captions := false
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
	high_contrast = bool(options.get("high_contrast", high_contrast))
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
		for key in ["speed_percent", "extra_hearts", "acid_safe", "flash_reduction", "hitstop_reduction", "high_contrast", "captions", "single_stick"]:
			values[key] = get(key)
		config.set_value("assist", "settings", values)
		if config.save(config_path) != OK:
			push_warning("Could not save assist settings")
	settings_changed.emit()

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

func add_pause_menu(hud: Control) -> PAUSE_MENU:
	var menu := PAUSE_MENU.new()
	hud.add_child(menu)
	return menu
