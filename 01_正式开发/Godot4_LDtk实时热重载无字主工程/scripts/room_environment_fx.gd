extends RefCounted

const Act4OasisBackdropFX := preload("res://scripts/act4_oasis_backdrop_fx.gd")
const Act4MusicBackdropFX := preload("res://scripts/act4_music_backdrop_fx.gd")
const Act5TempleBackdropFX := preload("res://scripts/act5_temple_backdrop_fx.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const ACT_BACKDROP_COLORS := [
	Color("#040712"),
	Color("#040712"),
	Color("#050a08"),
	Color("#040812"),
	Color("#0a050b"),
	Color("#050612"),
	Color("#070812")
]
const BACKGROUNDS := [
	preload("res://assets/environment/parallax/act6_requiem/parallax.tscn"),
	preload("res://assets/environment/parallax/act1_mouth/parallax.tscn"),
	preload("res://assets/environment/parallax/act2_stomach/parallax.tscn"),
	preload("res://assets/environment/parallax/act3_lung/parallax.tscn"),
	preload("res://assets/environment/parallax/act4_heart/parallax.tscn"),
	preload("res://assets/environment/parallax/act5_brain/parallax.tscn"),
	preload("res://assets/environment/parallax/act6_requiem/parallax.tscn")
]

static func add_backdrop(room: Node2D, act: int, room_size: Vector2) -> Node2D:
	var act_idx := clampi(act, 0, BACKGROUNDS.size() - 1)
	var fill := ColorRect.new()
	fill.z_index = -40
	fill.color = ACT_BACKDROP_COLORS[act_idx]
	fill.position = Vector2(-160, -160)
	fill.size = room_size + Vector2(320.0, 320.0)
	room.add_child(fill)
	var backdrop: Node2D = BACKGROUNDS[act_idx].instantiate()
	if backdrop.has_node("Gaze"):
		backdrop.get_node("Gaze").free() # The editable Entities layer supplies this eye.
	var repeats := maxi(4, ceili(room_size.x / 320.0) + 2)
	for child in backdrop.get_children():
		if child is Parallax2D:
			child.scroll_scale.y = 1.0
			child.repeat_times = repeats
			if act_idx == 1 and child.name in ["Far", "Mid"]:
				child.repeat_size = Vector2(320.0, 180.0)
	room.add_child(backdrop)
	return backdrop

static func add_music_backdrop(room: Node2D, backdrop: Node2D, room_size: Vector2) -> void:
	backdrop.hide()
	var music := Act4MusicBackdropFX.new()
	music.setup(room_size)
	room.add_child(music)

static func add_oasis_backdrop(room: Node2D, backdrop: Node2D, room_size: Vector2) -> void:
	if backdrop:
		backdrop.hide()
	var oasis := Act4OasisBackdropFX.new()
	oasis.extent = Vector2i(room_size)
	room.add_child(oasis)

static func add_pipe_whisper(room: Node2D, altar: Node2D) -> void:
	var whisper := Act4MusicBackdropFX.PipeWhisper.new()
	whisper.position = altar.position.round()
	room.add_child(whisper)

static func add_temple_backdrop(room: Node2D, backdrop: Node2D, room_size: Vector2, mirror_y: float, room_id: String = "", realm: String = "") -> void:
	backdrop.hide()
	var temple := Act5TempleBackdropFX.new()
	temple.setup(room_size, mirror_y, room_id, realm)
	room.add_child(temple)

static func add_shrimp_flash(room: Node2D) -> PointLight2D:
	var light := PointLight2D.new()
	light.name = "ShrimpFlashLight"
	light.texture = Atmosphere.light_texture()
	light.color = Color("#b8f7ff")
	light.energy = 0.0
	light.texture_scale = 2.8
	light.blend_mode = Light2D.BLEND_MODE_ADD
	light.shadow_enabled = true
	light.shadow_color = Color(0.01, 0.015, 0.025, 0.94)
	light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	light.shadow_filter_smooth = 1.0
	light.enabled = false
	room.add_child(light)
	return light

static func add_visibility_mask(room: Node2D, room_size: Vector2, radius_px: float, hero_center: Vector2) -> ColorRect:
	var mask := ColorRect.new()
	mask.name = "DarkRoomVisibility"
	mask.size = room_size
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.z_index = 100
	var sight_material := ShaderMaterial.new()
	sight_material.shader = preload("res://scripts/dark_room_visibility.gdshader")
	sight_material.set_shader_parameter("room_size", mask.size)
	sight_material.set_shader_parameter("radius_px", radius_px)
	sight_material.set_shader_parameter("hero_center", hero_center)
	mask.material = sight_material
	room.add_child(mask)
	return mask

static func add_exit_beacon(room: Node2D, position: Vector2) -> void:
	var beacon := ColorRect.new()
	beacon.name = "ExitBeacon"
	beacon.size = Vector2(18, 26)
	beacon.position = position - beacon.size * 0.5
	beacon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	beacon.z_index = 101
	var beacon_material := ShaderMaterial.new()
	beacon_material.shader = preload("res://scripts/exit_beacon.gdshader")
	beacon.material = beacon_material
	room.add_child(beacon)

static func fade_fake_walls(walls: TileMapLayer, fake_cells: Dictionary, center: Vector2, dt: float) -> void:
	if walls == null or fake_cells.is_empty():
		return
	var c := walls.local_to_map(walls.to_local(center))
	var inside := false
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if fake_cells.has(c + Vector2i(dx, dy)):
				inside = true
				break
		if inside:
			break
	var target_alpha := 0.25 if inside else 1.0
	walls.modulate.a = lerpf(walls.modulate.a, target_alpha, 1.0 - exp(-9.0 * dt))

static func move_backdrop(backdrop: Node2D, viewport: Viewport, room_height: float) -> void:
	if not is_instance_valid(backdrop):
		return
	var cam := viewport.get_camera_2d()
	if cam == null:
		return
	var view_h := viewport.get_visible_rect().size.y / maxf(0.01, cam.zoom.y)
	var bg_scale := maxf(1.0, view_h / 180.0)
	backdrop.scale = Vector2(bg_scale, bg_scale)
	var top_y := cam.get_screen_center_position().y - view_h * 0.5
	backdrop.position.y = floorf(clampf(top_y, 0.0, maxf(0.0, room_height - 180.0 * bg_scale)))

static func set_backdrop_shader(backdrop: Node2D, mat: ShaderMaterial) -> void:
	if backdrop == null or not is_instance_valid(backdrop):
		return
	var stack: Array[Node] = [backdrop]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Sprite2D:
			(cur as Sprite2D).material = mat
		for child in cur.get_children():
			stack.append(child)
