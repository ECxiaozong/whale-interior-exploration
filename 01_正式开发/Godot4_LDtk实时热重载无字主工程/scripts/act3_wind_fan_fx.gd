extends Area2D

var petals := []
var visual_only := false
var flow: Vector2
var base_flow: Vector2
var reverse_on_toggle := false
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
	fan.visual_only = fields.get("visual_only", false)
	fan.hero = player
	fan.extent = size
	fan.geyser = fields.get("mode", "fan") == "geyser"
	fan.channel = str(fields.get("channel", ""))
	fan.default_on = fields.get("default_on", true)
	var direction := Vector2(fields.get("dir_x", 0), fields.get("dir_y", -1)).normalized()
	fan.base_flow = direction * float(fields.get("speed", 10.5))
	fan.flow = fan.base_flow
	fan.reverse_on_toggle = fields.get("reverse_on_toggle", false)
	fan.z_index = 2 if fan.channel == "tier_fans" else -1
	var pigment := CanvasItemMaterial.new()
	pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	fan.material = pigment
	fan.monitoring = false
	return fan

func _ready() -> void:
	_sync_flow()

func _sync_flow() -> void:
	var flipped := false
	if not channel.is_empty():
		flipped = bool(room.channels.get(channel, false))
		if room.toggle_phases.has(channel):
			flipped = int(room.toggle_phases[channel]) % 2 != 0
	var on := default_on if reverse_on_toggle else default_on != flipped
	var next_flow := -base_flow if reverse_on_toggle and flipped else base_flow
	var next := on and not next_flow.is_zero_approx()
	if has_meta("wind_velocity") and next == enabled and flow == next_flow:
		return
	flow = next_flow
	enabled = next
	queue_redraw()
	set_meta("wind_velocity", flow if enabled and not visual_only else Vector2.ZERO)
	if enabled and not visual_only and not is_in_group("wind"):
		add_to_group("wind")
	elif not enabled and is_in_group("wind"):
		remove_from_group("wind")

func _physics_process(delta: float) -> void:
	_sync_flow()
	if enabled:
		clock += delta
		# The next breath supports a new kick only inside the active plume.
		var bounds := Rect2(global_position - extent * 0.5, extent)
		if not visual_only and hero.inflated and bounds.intersects(hero.body_rect()):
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
	# 可换向风道的两端都保留风口。闭合的那端只露出暗色的瓣脊。
	if reverse_on_toggle:
		for j in range(-9,10):
			var rib := -inlet + across*j - ahead*roundf(2.0 - 2.0*absf(j)/9.0)
			draw_rect(Rect2(rib.round(),Vector2(2,2)), Color("785455"))
			draw_rect(Rect2((rib-ahead).round(),Vector2.ONE),Color("d9ad82"))
	if not petals.is_empty():
		draw_set_transform(inlet.round(),ahead.angle()+PI/2)
		var frame := int(clock*6) % petals.size() if enabled else 0
		draw_texture(petals[frame],Vector2(-16,-15),Color.WHITE if enabled else Color("726576"))
		draw_set_transform(Vector2.ZERO)
		inlet += ahead
	else:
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
	if not geyser:
		var hub := -ahead * (length_px * 0.5 - 3.0)
		draw_circle(hub, 8, Color("#263949"))
		for blade in 4:
			var ray := Vector2.from_angle(clock*4.0 + blade*TAU/4.0)
			draw_line((hub+ray*2).round(), (hub+ray*6).round(), Color("#e6c58a"), 2)
		draw_rect(Rect2(hub-Vector2.ONE,Vector2(2,2)),Color("#fff0b3"))
	if not enabled:
		return
	# 薄膜从喷口舒展成三股气丝，末端渐隐。横风和竖风共享一个方向向量。
	for strand in [-1,0,1]:
		var reach := minf(32.0, length_px - 11.0)
		for i in int(reach):
			var u := float(i) / reach
			var sweep: float = strand * minf(0.36*breadth, 13.0) * (0.46+0.54*u)
			var sway := sin(clock*3.8-u*5.0+strand) * (0.4+u*1.8)
			var at := inlet + ahead*(i+7) + across*(sweep+sway)
			var ink := Color("9af4ed") if geyser else Color("fce6b7")
			ink.a = (1.0-u) * (0.34 + 0.2*sin(clock*6.3-u*7.0))
			draw_rect(Rect2(at.round(),Vector2.ONE),ink)
	preload("res://scripts/wind_trails.gd").paint(self, extent, flow, clock, geyser)
