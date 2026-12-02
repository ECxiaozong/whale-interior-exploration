extends Control

const CATALOG := "res://scenes/catalog.json"
const SIZE := Vector2i(320, 180)
const WIND_ANGLES := [Vector2.RIGHT, Vector2.UP, Vector2(-1, 0.5), Vector2.DOWN]

var plates: Array
var index := 0
var split := true
var strengths := {}
var active_materials: Array[ShaderMaterial] = []
var hero: ShaderMaterial
var clock_seconds := 0.0
var reveal_left := 0.0
var hit_ticks := 0
var pending_flash := 0
var flashing := false
var wind_index := 0

func _ready() -> void:
	plates = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	$Enhanced.texture = $Stage.get_texture()
	$Original.texture = $SourceStage.get_texture()
	$Amount.value_changed.connect(_set_amount)
	show_plate(0)

func _sprite(parent: Node, tex: Texture2D, at: Vector2i) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.position = at
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(sprite)
	return sprite

func _material(sprite: Sprite2D, shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	sprite.material = mat
	active_materials.append(mat)
	return mat

func show_plate(next: int) -> void:
	index = wrapi(next, 0, plates.size())
	active_materials.clear()
	hero = null
	for world: Node in [$SourceStage/World, $Stage/World]:
		for child in world.get_children():
			child.free()
	var plate: Dictionary = plates[index]
	var shader: Shader = load(plate.shader)
	var sprite_effect := index in [5, 6]
	for layer: Array in plate.layers:
		var tex: Texture2D = load(layer[0])
		var at := Vector2i(int(layer[1]), int(layer[2]))
		_sprite($SourceStage/World, tex, at)
		if sprite_effect:
			var sprite := _sprite($Stage/World, tex, at)
			if layer[3] != "base":
				var mat := _material(sprite, shader)
				if index == 5:
					mat.set_shader_parameter("head_mask", 1.0 if layer[3] == "head" else 0.0)
				if layer[3] == "hero":
					hero = mat
	if not sprite_effect:
		var screen := _sprite($Stage/World, $SourceStage.get_texture(), Vector2i.ZERO)
		_material(screen, shader)
	clock_seconds = 0.0
	hit_ticks = 0
	pending_flash = 0
	flashing = false
	reveal_left = 0.0
	if index == 2:
		active_materials[0].set_shader_parameter("wind", WIND_ANGLES[wind_index])
	$Title.text = "%02d   /   %s" % [index + 1, plate.en]
	$Title.modulate = Color(plate.color)
	var value := float(strengths.get(index, plate.value))
	$Amount.set_block_signals(true)
	$Amount.max_value = float(plate.max)
	$Amount.step = 0.25 if index == 4 else 0.01
	$Amount.set_value_no_signal(value)
	$Amount.set_block_signals(false)
	_set_amount(value)
	_set_split(split)
	_sync_clock()

func _set_amount(value: float) -> void:
	var key: String = plates[index].control
	strengths[index] = value
	for mat in active_materials:
		mat.set_shader_parameter(key, value)
	$Parameter.text = "%s    %.2f" % [key, value]

func _set_split(enabled: bool) -> void:
	split = enabled
	$Original.visible = split
	$Divider.visible = split
	# Both halves sample exactly the same 160 columns at native resolution.
	var left := clampi(int(plates[index].crop[0]) - 80, 0, SIZE.x - 160)
	var crop := Rect2(left, 0, 160, 180) if split else Rect2(0, 0, 320, 180)
	$Original.region_rect = crop
	$Enhanced.region_rect = crop
	$Enhanced.position.x = 480 if split else 0
	$Mode.text = "ORIGINAL   /   ENHANCED" if split else "ENHANCED   /   FULL FRAME"
	var extra := ""
	match index:
		2: extra = "      W  Wind direction"
		4: extra = "      R  Reveal"
		6: extra = "      F  White     C  Cyan     H  Hurt"
	$Keys.text = "1–8  Select     ← →  Browse     SPACE  Compare" + extra

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.keycode
	if key >= KEY_1 and key <= KEY_8:
		show_plate(key - KEY_1)
	elif key == KEY_RIGHT or key == KEY_LEFT:
		show_plate(index + (1 if key == KEY_RIGHT else -1))
	elif key == KEY_SPACE:
		_set_split(not split)
	elif key == KEY_W and index == 2:
		wind_index = (wind_index + 1) % WIND_ANGLES.size()
		active_materials[0].set_shader_parameter("wind", WIND_ANGLES[wind_index])
	elif key == KEY_R and index == 4:
		reveal_left = 0.25
		_sync_clock()
	elif key in [KEY_F, KEY_C, KEY_H] and index == 6:
		pending_flash = {KEY_F: 1, KEY_C: 2, KEY_H: 3}[key]
	else:
		return
	get_viewport().set_input_as_handled()

func _sync_clock() -> void:
	if index != 7:
		for mat in active_materials:
			mat.set_shader_parameter("clock_seconds", clock_seconds)
	if index == 4:
		active_materials[0].set_shader_parameter("reveal", reveal_left / 0.25)

func _physics_process(delta: float) -> void:
	if pending_flash != 0:
		hero.set_shader_parameter("flash_mode", pending_flash)
		pending_flash = 0
		flashing = true
		hit_ticks = 2
	if hit_ticks > 0:
		hit_ticks -= 1
		return
	if flashing:
		hero.set_shader_parameter("flash_mode", 0)
		flashing = false
	clock_seconds += delta
	reveal_left = maxf(0.0, reveal_left - delta)
	_sync_clock()
