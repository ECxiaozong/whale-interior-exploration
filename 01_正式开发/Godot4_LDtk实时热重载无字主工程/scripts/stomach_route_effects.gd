extends Node

var game: Node
var last_grid_id := 0
var elapsed := 0.0
const MirrorArt := preload("shard_mirror.gd")
const JellyNiche := preload("jelly_phase_niche.gd")
var mirror: Node2D
var jelly_niche: Node2D
var jets: Array[Node2D] = []

func _physics_process(dt: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.room):
		return
	var room: Node = game.room
	# 热重载会复用房间节点，但格网和机关会重建。
	var grid_id: int = room.grid.get_instance_id()
	if grid_id != last_grid_id:
		last_grid_id = grid_id
		elapsed = 0.0
		_install_room_art(room)
	elapsed += dt
	if room.settings.get("act") == 4:
		var audio_time: float = get_node("/root/AudioManager").beat_clock() if DisplayServer.get_name() != "headless" else -1.0
		if audio_time >= 0:
			elapsed = audio_time
		elif room.by_kind.has("Act4Pulse"):
			# 无声回放时上层交替方块与下层乐师保持同速。
			elapsed = room.elapsed * room.by_kind.Act4Pulse[0].rate
	if is_instance_valid(jelly_niche):
		jelly_niche.step(dt)
	var player: Node = game.player
	var hull: Rect2 = player.body_rect()
	for raft in room.by_kind.get("Act2Platform", []):
		var fields: Dictionary = raft.get_meta("fields")
		if fields.has("crumble_delay"):
			_crumble(raft, fields, hull, dt)
		elif fields.has("bubble_height"):
			var t := fposmod(elapsed + float(fields.get("phase_offset", 0.0)), float(fields.cycle_seconds)) / float(fields.cycle_seconds)
			var origin: Vector2 = raft.get_meta("origin")
			var collision_on := t < 0.88
			raft.position = origin + Vector2(0, -float(fields.bubble_height) * t / 0.88)
			raft.visible = collision_on
			raft.collision_layer = 1 if collision_on else 0
			_draw_bubble(raft)
		elif fields.has("lift_height"):
			var origin: Vector2 = raft.get_meta("origin")
			var cycle := maxf(0.2, float(fields.get("cycle_seconds", 4.0)))
			var t := (elapsed + float(fields.get("phase_offset", 0.0))) / cycle
			raft.position = origin + Vector2(0, -float(fields.lift_height) * (0.5 - 0.5 * cos(TAU * t)))
		elif fields.has("slide_unlock_channel"):
			var origin: Vector2 = raft.get_meta("origin")
			var open: bool = bool(room.channels.get(fields.slide_unlock_channel, false))
			var offset := Vector2(float(fields.slide_dx), float(fields.slide_dy)) if open else Vector2.ZERO
			raft.position = raft.position.move_toward(origin + offset, dt * 70.0)
	for block in room.by_kind.get("ToggleBlock", []):
		if is_instance_valid(jelly_niche) and jelly_niche.drives(block):
			continue
		var fields: Dictionary = block.get_meta("fields")
		if not fields.has("beat_seconds"):
			continue
		var beat_seconds := float(fields.beat_seconds)
		var expected := int(floor(elapsed / beat_seconds)) % 2
		if int(block.get_meta("preview_beat", -1)) != expected:
			block.set_meta("preview_beat", expected)
			block.set_phase(expected, player, [], [])
		var base := Color("#89cbff") if int(fields.phase) == 0 else Color("#c59dfa")
		var time_left := beat_seconds - fposmod(elapsed, beat_seconds)
		var warning := 0.0
		if int(fields.phase) == expected:
			warning = 1.0 - smoothstep(0.0, 0.32, time_left)
		block.modulate = base.lerp(base.darkened(0.55), warning)
	if is_instance_valid(mirror):
		mirror.queue_redraw()
	for jet in jets:
		jet.advance(elapsed,hull,player)
	for spike in room.by_kind.get("Spike", []):
		var fields: Dictionary = spike.get_meta("fields")
		if fields.get("lethal_preview", false):
			var hitbox: CollisionShape2D = spike.get_node("Hitbox")
			var size: Vector2 = (hitbox.shape as RectangleShape2D).size
			if hull.intersects(Rect2(hitbox.global_position - size * 0.5, size)) and player.half_hearts > 0:
				player._hurt(player.half_hearts, "spike")

func _crumble(raft: Node2D, fields: Dictionary, hull: Rect2, dt: float) -> void:
	var extent: Vector2 = raft.get_meta("size")
	var surface := Rect2(raft.global_position - extent * 0.5, extent)
	var art: Sprite2D = raft.get_node("MechanismArt")
	var started := float(raft.get_meta("crumble_started", -1.0))
	if started < 0.0:
		if raft.has_meta("crumble_reform_flash"):
			var remaining := maxf(0.0, float(raft.get_meta("crumble_reform_flash")) - dt)
			art.modulate = Color.WHITE.lerp(Color(1.30, 1.18, 0.93), remaining / 0.22)
			if remaining <= 0.0:
				raft.remove_meta("crumble_reform_flash")
			else:
				raft.set_meta("crumble_reform_flash", remaining)
		var touches_top := absf(hull.end.y - surface.position.y) < 3.5
		var overlaps := hull.end.x > surface.position.x and hull.position.x < surface.end.x
		if game.player.is_on_floor() and touches_top and overlaps:
			raft.set_meta("crumble_started", elapsed)
			raft.remove_meta("crumble_reform_flash")
		return
	var age := elapsed - started
	var delay := maxf(float(fields.crumble_delay), 1.25)
	if age < delay:
		# 未指定末段警告的旧碎台仍在承重时间的 45% 处开始闪烁。
		var warning := float(fields.get("crumble_warning_seconds", 0.0))
		var warn_start := delay - warning if warning > 0.0 else delay * 0.45
		var warning_time := age - warn_start
		var cracks := art.get_node("Cracks") as Sprite2D
		if warning_time < 0.0:
			art.position = Vector2.DOWN if fmod(age, 0.24) < 0.05 else Vector2.ZERO
			art.modulate = Color.WHITE
			if warning > 0.0:
				cracks.show()
				cracks.self_modulate.a = smoothstep(0.15, 1.0, age / warn_start)
		else:
			var beat := floori(warning_time * 12)
			art.position = Vector2.LEFT if beat % 2 == 0 else Vector2.RIGHT
			if warning > 0.0:
				art.modulate = Color("#ff7865") if beat % 2 == 0 else Color("#ffb69a")
				cracks.self_modulate = Color.WHITE
				cracks.show()
			else:
				art.modulate = Color("#ffc298") if beat % 2 == 0 else Color.WHITE
				cracks.visible = beat % 2 == 0
			var dust_beat := beat / 3
			if dust_beat != int(raft.get_meta("dust_beat", -1)):
				raft.set_meta("dust_beat", dust_beat)
				var x := roundf(extent.x * (-0.25 if dust_beat % 2 == 0 else 0.25))
				game.room.pixel_burst(raft, Vector2(x, ceilf(extent.y * 0.5)), Color("#b9a17d"), 110.0)
		return
	var ghost := raft.get_node_or_null("CrumbleGhost") as CrumbleGhost
	if ghost == null:
		ghost = CrumbleGhost.new()
		ghost.name = "CrumbleGhost"
		ghost.extent = extent
		raft.add_child(ghost)
	if art.visible:
		art.get_node("Cracks").hide()
		art.hide()
		art.position = Vector2.ZERO
		raft.collision_layer = 0
		game.room.pixel_burst(raft, Vector2.ZERO, Color("#e0c9a6"), 150.0)
	var reset_sec := maxf(0.05, float(fields.get("reset_seconds", 1.8)))
	ghost.progress = clampf((age - delay) / reset_sec, 0.0, 1.0)
	if ghost.progress >= 1.0 and not hull.intersects(surface.grow(3.0)):
		raft.remove_meta("crumble_started")
		raft.remove_meta("dust_beat")
		raft.set_meta("crumble_reform_flash", 0.22)
		raft.collision_layer = 1
		art.modulate = Color(1.30, 1.18, 0.93)
		art.show()
		ghost.hide()
	else:
		ghost.show()
		ghost.queue_redraw()

class CrumbleGhost extends Node2D:
	var extent := Vector2(32, 5)
	var progress := 0.0

	func _draw() -> void:
		var half := extent * 0.5
		var left := -roundf(half.x)
		var top := -roundf(half.y)
		var w := roundf(extent.x)
		var h := maxf(3.0, roundf(extent.y))
		var pulse := 0.45 + 0.35 * progress
		var rim := Color(0.86, 0.72, 0.54, pulse)
		# 1:1 像素虚线残影边框 + 中央随复原进度扩展的实心聚拢条
		var x := left
		while x < left + w:
			var seg := minf(3.0, left + w - x)
			draw_rect(Rect2(x, top, seg, 1.0), rim)
			draw_rect(Rect2(x, top + h - 1.0, seg, 1.0), rim)
			x += 5.0
		draw_rect(Rect2(left, top, 1.0, h), rim)
		draw_rect(Rect2(left + w - 1.0, top, 1.0, h), rim)
		var fill_w := roundf((w - 4.0) * progress)
		if fill_w >= 1.0:
			var fx := roundf(-fill_w * 0.5)
			var fill_col := Color(0.95, 0.84, 0.64, 0.28 + 0.48 * progress)
			draw_rect(Rect2(fx, top + 1.0, fill_w, maxf(1.0, h - 2.0)), fill_col)


func _draw_bubble(raft: Node) -> void:
	if raft.has_node("泡光"):
		return
	raft.get_node("MechanismArt").hide()
	var art := BubbleArt.new()
	art.name = "泡光"
	raft.add_child(art)

func _install_room_art(room: Node) -> void:
	jelly_niche = null
	if room.by_kind.has("ElectricJelly"):
		var niche := JellyNiche.new()
		if niche.configure(room, game.player):
			room.add_child(niche)
			jelly_niche = niche
		else:
			niche.free()
	mirror = null
	jets.clear()
	for marker in room.by_kind.get("DesignNote", []):
		var fields: Dictionary = marker.get_meta("fields")
		if fields.get("preview_jet",false):
			var jet := JetArt.new()
			jet.position=marker.position
			jet.direction=float(fields.jet_direction)
			jet.distance=float(fields.jet_range)
			jet.period=float(fields.cycle_seconds)
			jet.z_index=3
			room.add_child(jet)
			jets.append(jet)
		if not fields.get("preview_mirror", false):
			continue
		var art := MirrorArt.new()
		art.player = game.player
		art.position = marker.position
		art.extent = marker.get_meta("size")
		art.z_index = 1
		room.add_child(art)
		mirror = art

class JetArt extends Node2D:
	var direction := -1.0
	var distance := 192.0
	var period := 2.1
	var phase := 0.0
	var projectile := -1.0
	var fired := -1
	var hit := false
	func advance(time: float,hull: Rect2,player: Node) -> void:
		var cycle := int(floor(time/period))
		if fired != cycle:
			fired=cycle
			hit=false
		phase=fposmod(time,period)
		projectile=(phase-.55)*210.0
		if not hit and projectile >= 0.0 and projectile < distance:
			var point := global_position + Vector2(direction*projectile,0)
			var query := PhysicsRayQueryParameters2D.create(global_position,point,1)
			if not get_world_2d().direct_space_state.intersect_ray(query).is_empty():
				hit=true
			elif hull.grow(3.0).has_point(point):
				player._hurt(1,"acid")
				hit=true
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(-5,-5,10,10),Color("#647263"))
		draw_rect(Rect2(-4,-2,8,4),Color("#d8fa69") if phase < .55 else Color("#46613f"))
		if not hit and projectile >= 0.0 and projectile < distance:
			draw_rect(Rect2(Vector2(direction*projectile-5,-2),Vector2(10,4)),Color("#c6fa5e"))

class BubbleArt extends Node2D:
	static var bubble_texture: ImageTexture

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if bubble_texture == null:
			var image := Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
			var insets := [5, 4, 4, 3, 2, 1, 2, 3, 3, 4, 5, 6]
			for y in insets.size():
				var x: int = insets[y]
				var width := 32 - 2 * x
				image.fill_rect(Rect2i(x, y + 3, width, 1), Color("#9cf9af"))
				if y > 0 and y < insets.size() - 1:
					image.fill_rect(Rect2i(x + 1, y + 3, width - 2, 1), Color("#294c51"))
			image.fill_rect(Rect2i(6, 5, 7, 1), Color("#e5ffcc"))
			bubble_texture = ImageTexture.create_from_image(image)

	func _draw() -> void:
		draw_texture(bubble_texture, Vector2(-16, -8))
