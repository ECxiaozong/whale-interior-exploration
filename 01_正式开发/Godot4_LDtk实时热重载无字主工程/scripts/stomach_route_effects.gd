extends Node

var game: Node
var last_room: Node
var last_grid: Node
const JellyNiche := preload("jelly_phase_niche.gd")
var jelly_niche: JellyNiche
var elapsed := 0.0
const MirrorArt := preload("shard_mirror.gd")
var mirror: Node2D
var jets: Array[Node2D] = []

func _physics_process(dt: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.room):
		return
	var room: Node = game.room
	if not is_instance_valid(last_room) or last_room != room or not is_instance_valid(last_grid) or last_grid != room.grid:
		last_room = room
		last_grid = room.grid
		elapsed = 0.0
		_install_room_art(room)
	elapsed += dt
	if is_instance_valid(jelly_niche):
		jelly_niche.step(dt)
	var player: Node = game.player
	var hull: Rect2 = player.body_rect()
	for raft in room.by_kind.get("Act2Platform", []):
		var fields: Dictionary = raft.get_meta("fields")
		if fields.has("crumble_delay"):
			_crumble(raft, fields, hull)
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
			var t := elapsed / float(fields.cycle_seconds)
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
		if spike.get_meta("fields").get("lethal_preview",false):
			var size: Vector2 = spike.get_meta("size")
			if hull.intersects(Rect2(spike.global_position-size*.5,size)) and player.half_hearts > 0:
				player._hurt(player.half_hearts,"spike")

func _crumble(raft: Node, fields: Dictionary, hull: Rect2) -> void:
	var extent: Vector2 = raft.get_meta("size")
	var surface := Rect2(raft.global_position - extent * 0.5, extent)
	var started := float(raft.get_meta("crumble_started", -1.0))
	if started < 0.0:
		if absf(hull.end.y - surface.position.y) < 3.5 and hull.end.x > surface.position.x and hull.position.x < surface.end.x:
			raft.set_meta("crumble_started", elapsed)
		return
	var age := elapsed - started
	var solid := age < float(fields.crumble_delay)
	if not solid and age >= float(fields.crumble_delay) + float(fields.reset_seconds) and not hull.intersects(surface.grow(3.0)):
		raft.remove_meta("crumble_started")
		solid = true
	raft.collision_layer = 1 if solid else 0
	raft.visible = solid
	raft.modulate = Color.WHITE if not raft.has_meta("crumble_started") else Color(1.0,0.72,0.56,0.75 + 0.25 * cos(age * 32.0))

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
	func _draw() -> void:
		var rim := PackedVector2Array([Vector2(-15,0),Vector2(-12,-5),Vector2(11,-5),Vector2(15,0),Vector2(11,6),Vector2(-11,6),Vector2(-15,0)])
		draw_colored_polygon(rim, Color("#294c51"))
		draw_polyline(rim, Color("#9cf9af"), 1.0)
		draw_line(Vector2(-10,-3),Vector2(-4,-3),Color("#e5ffcc"),1.0)
