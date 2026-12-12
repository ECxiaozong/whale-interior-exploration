extends Area2D

var flow: Vector2
var extent: Vector2
var channel: String
var default_on: bool
var geyser: bool
var room: Node2D
var hero: Node2D
var enabled := false
var clock := 0.0

static func configure(_pos: Vector2, size: Vector2, fields: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
	var fan := new()
	fan.room = owner_room
	fan.hero = player
	fan.extent = size
	fan.geyser = fields.get("mode", "fan") == "geyser"
	fan.channel = str(fields.get("channel", ""))
	fan.default_on = fields.get("default_on", true)
	var direction := Vector2(fields.get("dir_x", 0), fields.get("dir_y", -1)).normalized()
	fan.flow = direction * float(fields.get("speed", 10.5))
	fan.z_index = 2 if fan.channel == "tier_fans" else -1
	var pigment := CanvasItemMaterial.new()
	pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	fan.material = pigment
	fan.monitoring = false
	return fan

func _ready() -> void:
	_sync_flow()

func _sync_flow() -> void:
	var on := default_on
	if not channel.is_empty():
		if room.toggle_phases.has(channel):
			on = default_on != (int(room.toggle_phases[channel]) % 2 != 0)
		elif room.channels.get(channel, false):
			on = not default_on
	var next := on and not flow.is_zero_approx()
	if has_meta("wind_velocity") and next == enabled:
		return
	enabled = next
	queue_redraw()
	set_meta("wind_velocity", flow if enabled else Vector2.ZERO)
	if enabled and not is_in_group("wind"):
		add_to_group("wind")
	elif not enabled and is_in_group("wind"):
		remove_from_group("wind")

func _physics_process(delta: float) -> void:
	_sync_flow()
	if enabled:
		clock += delta
		# The next breath supports a new kick only inside the active plume.
		var bounds := Rect2(global_position - extent * 0.5, extent)
		if hero.inflated and bounds.intersects(hero.body_rect()):
			hero.air_shot_ready = true
		queue_redraw()

# Paint in plume coordinates. Longitudinal distance starts at the inlet.
func _draw() -> void:
	var ahead := flow.normalized()
	if ahead == Vector2.ZERO:
		ahead = Vector2.UP
	var across := Vector2(-ahead.y, ahead.x)
	var length_px := extent.abs().dot(ahead.abs())
	var breadth := extent.abs().dot(across.abs())
	var inlet := -ahead * (length_px * 0.5 - 1.0)
	# 风口基座的最外层像素贴住实体面。
	for i in 3:
		var at := inlet + ahead*i - across*(10-i)
		var span := across.abs()*(21-2*i)+ahead.abs()
		draw_rect(Rect2(at.min(at+across*(20-2*i)).round(),span),Color("#415c72") if i!=1 else Color("#87acc0"))
	inlet += ahead*(5.0 if channel=="tier_fans" else 1.0)
	if channel == "tier_fans":
		draw_rect(Rect2(inlet-Vector2(10,6),Vector2(20,12)), Color("#263949"))
		draw_rect(Rect2(inlet-Vector2(9,5),Vector2(18,10)), Color("#537785"))
		for i in 3:
			var ray := Vector2.from_angle(clock*4.0+i*TAU/3.0)
			for r in range(2,7):
				draw_rect(Rect2((inlet+ray*r).round(), Vector2(2,2)),Color("#ffdb89"))
		draw_rect(Rect2(inlet-Vector2.ONE,Vector2(3,3)),Color("#ecc78a"))
	if not geyser:
		# Six rotating lamellae inside the mouth; their tips curl with the flow.
		for blade in 6:
			for r in range(1, 8):
				var angle := clock * 3.2 + TAU * blade / 6.0 + r * 0.09
				var tip := inlet + ahead * (5.0 + sin(angle) * r * 0.48) + across * cos(angle) * r
				var ink := Color("#ffdb89") if enabled else Color("#a2adb9")
				draw_rect(Rect2(tip.round(), Vector2(2, 1)), ink)
	var shell := Color("#ae733e") if enabled else Color("#526273")
	var rib := Color("#fff0b3") if enabled else Color("#bbc4cc")
	for i in range(-3, 4):
		var spread := i * minf(2.4, breadth / 16.0)
		for j in range(5):
			var flare := 1.0 + float(j) * 0.22
			var flex := sin(clock * 5.0 + i * 0.8) * j * 0.28 if enabled else 0.0
			var pt := inlet + across * (spread * flare + flex) + ahead * (j + absi(i))
			draw_rect(Rect2(pt.round(), Vector2(2, 2)), rib if j == 4 else shell)
	if not enabled:
		return
	var count := maxi(8, ceili(length_px * breadth / 115.0))
	for i in count:
		var lane := fposmod(i * 0.618034, 1.0) - 0.5
		var along := fposmod(clock * (59.0 if geyser else 42.0) + i * 17.7, length_px)
		var curl := sin(along * 0.092 - clock * 4.2 + i) * 2.6
		var pt := inlet + ahead * along + across * (lane * (breadth - 6.0) + curl)
		var shine := Color(0.40, 0.85, 0.83, 0.48) if geyser else Color(0.64, 0.86, 0.73, 0.35)
		for j in range(4 if geyser else 3):
			draw_rect(Rect2((pt - ahead * j).round(), Vector2.ONE), shine)
		if geyser and i % 4 == 0:
			draw_rect(Rect2((pt + across * 2.0).round(), Vector2.ONE), Color("#a5ded9"))
