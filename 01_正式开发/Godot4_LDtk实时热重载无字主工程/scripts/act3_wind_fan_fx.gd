extends Area2D

var petals := []
var anemone := false
var petal_offset := Vector2.ZERO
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
var clipped := false
var jet_lengths := PackedFloat32Array()
var shutter_positions := []
var direct_key := ""


static func configure(pos: Vector2, size: Vector2, fields: Dictionary, player: Node2D, owner_room: Node2D) -> Node2D:
	var fan := new()
	fan.room = owner_room
	fan.clipped = fields.get("clip_wind",false)
	if fan.clipped:
		fan.process_physics_priority = -2
	fan.visual_only = fields.get("visual_only", false)
	fan.hero = player
	fan.extent = size
	fan.geyser = fields.get("mode", "fan") == "geyser"
	fan.anemone = fields.get("mode", "fan") == "anemone"
	if fan.anemone:
		fan._bind_anemone(pos)
	fan.channel = str(fields.get("channel", ""))
	fan.default_on = fields.get("default_on", true)
	var direction := Vector2(fields.get("dir_x", 0), fields.get("dir_y", -1)).normalized()
	fan.base_flow = direction * float(fields.get("speed", 10.5))
	fan.flow = fan.base_flow
	fan.reverse_on_toggle = fields.get("reverse_on_toggle", false)
	fan.z_index = 2 if fan.clipped or fan.channel in ["tier_fans", "hs_fans"] else -1
	var pigment := CanvasItemMaterial.new()
	pigment.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	fan.material = pigment
	fan.monitoring = false
	return fan

# 独立海葵只借用美术资源，不要求加载整层树干。把底缘吸附到脚下
# 的承托面，保留原始风区、入口、速度与碰撞。
func _bind_anemone(center: Vector2) -> void:
	const FRAMES := [
		preload("res://assets/environment/props/lung_forest/机关/vent_0.png"),
		preload("res://assets/environment/props/lung_forest/机关/vent_1.png"),
		preload("res://assets/environment/props/lung_forest/机关/vent_2.png"),
		preload("res://assets/environment/props/lung_forest/机关/vent_3.png")
	]
	petals = [FRAMES[0], FRAMES[1], FRAMES[2], FRAMES[3], FRAMES[2], FRAMES[1]]
	var mouth := center + Vector2.DOWN * (extent.y * 0.5)
	for rect: Rect2 in room.grid.solids:
		if absf(rect.position.y - mouth.y) > 3 or rect.size.x < 32:
			continue
		var support := Vector2(clampf(mouth.x, rect.position.x+16, rect.end.x-16), rect.position.y)
		if absf(support.x - mouth.x) <= 8:
			petal_offset = support - mouth
			break

func _ready() -> void:
	direct_key = "fan:" + str(get_meta("iid",""))
	_sync_flow()

# One group may contain intakes with opposite initial states. Keep individual
# overrides only when the shared phase cannot express a command.
func command(desired: bool, flipped: bool) -> void:
	if (default_on != flipped) == desired:
		room.toggle_phases.erase(direct_key)
	else:
		room.toggle_phases[direct_key] = 1
	_sync_flow()

func _refresh_jet() -> void:
	var shutters := [flow]
	for gate in room.by_kind.get("Act3SlowGate",[]):
		if gate.is_in_group("wind_baffle"):
			shutters.append(gate.position)
	if not jet_lengths.is_empty() and shutter_positions == shutters:
		return
	shutter_positions = shutters
	var ahead := flow.normalized()
	var across := Vector2(-ahead.y,ahead.x)
	var length := extent.dot(ahead.abs())
	var width := extent.dot(across.abs())
	var inlet := position - ahead * length * 0.5
	jet_lengths.resize(ceili(width))
	jet_lengths.fill(length)
	var obstacles: Array = room.grid.solids.duplicate()
	for kind in ["Act3SlowGate","GlassWall"]:
		for body in room.by_kind.get(kind,[]):
			if kind == "Act3SlowGate" and not body.is_in_group("wind_baffle"):
				continue
			var size: Vector2 = body.get_meta("size")
			obstacles.append(Rect2(body.position-size*0.5,size))
	for box: Rect2 in obstacles:
		var center := box.get_center()-inlet
		var half := box.size.dot(ahead.abs())*0.5
		var front := center.dot(ahead)-half
		if front+half*2.0 <= 0.0 or front >= length:
			continue
		var r := box.size.dot(across.abs())*0.5
		var x := center.dot(across)+width*0.5
		for i in range(maxi(0,roundi(x-r)),mini(jet_lengths.size(),roundi(x+r))):
			jet_lengths[i] = minf(jet_lengths[i],maxf(0.0,front))

func reaches(p: Vector2) -> bool:
	if not clipped:
		return true
	var dir := flow.normalized()
	var delta := p-global_position
	var across := Vector2(-dir.y,dir.x)
	var lane := floori(delta.dot(across)+extent.dot(across.abs())*0.5)
	var d := delta.dot(dir)+extent.dot(dir.abs())*0.5
	return lane >= 0 and lane < jet_lengths.size() and d >= 0.0 and d < jet_lengths[lane]

func _draw_jet(ahead: Vector2, across: Vector2, length: float) -> void:
	var width := jet_lengths.size()
	for lane in range(1,width,3):
		var reach := jet_lengths[lane]
		var inlet := -ahead*length*0.5+across*(lane+0.5-width*0.5)
		for j in ceili(reach/28.0):
			var d := fposmod(clock*maxf(32,flow.length()*16.0)+j*28.0+lane*7.0,reach)
			for k in 10:
				if d-k < 5:
					break
				var pos := inlet+ahead*(d-k)
				draw_rect(Rect2(pos.floor(),Vector2.ONE),Color(0.6,0.97,1.0,(10-k)*0.078))


func _sync_flow() -> void:
	var flipped := false
	if not channel.is_empty():
		flipped = bool(room.channels.get(channel, false))
		if room.toggle_phases.has(channel):
			flipped = int(room.toggle_phases[channel]) % 2 != 0
	var on := default_on if reverse_on_toggle else default_on != flipped
	if room.toggle_phases.has(direct_key):
		on = not on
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
		if clipped:
			_refresh_jet()
		# The next breath supports a new kick only inside the active plume.
		var bounds := Rect2(global_position - extent * 0.5, extent)
		if not visual_only and hero.inflated and bounds.intersects(hero.body_rect()) and reaches(hero.body_rect().get_center()):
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
		draw_set_transform((inlet+petal_offset).round(),ahead.angle()+PI/2)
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
		var enclosed := channel in ["tier_fans", "hs_fans"]
		inlet += ahead*(5.0 if enclosed else 1.0)
		if enclosed:
			var half := Vector2(10,6) if ahead.x == 0 else Vector2(6,10)
			draw_rect(Rect2(inlet-half,half*2), Color("#263949"))
			draw_rect(Rect2(inlet-half+Vector2.ONE,half*2-Vector2.ONE*2), Color("#537785"))
			for i in 3:
				var ray := Vector2.from_angle(clock*4.0+i*TAU/3.0)
				for r in range(2,7):
					draw_rect(Rect2((inlet+ray*r).round(), Vector2(2,2)),Color("#ffdb89") if enabled else Color("#79899b"))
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
		if anemone:
			hub += petal_offset + ahead * 5.0
		for y in range(-7,8):
			var r := floori(sqrt(64-y*y))
			draw_rect(Rect2((hub+Vector2(-r,y)).round(),Vector2(r*2,1)),Color("#263949"))
		for blade in 4:
			var ray := Vector2.from_angle(clock*4.0 + blade*TAU/4.0)
			for j in range(2,7):
				draw_rect(Rect2((hub+ray*j).round(),Vector2(2,2)), Color("#ffe292") if enabled else Color("#738499"))
		draw_rect(Rect2(hub-Vector2.ONE,Vector2(2,2)),Color("#fff0b3"))
		if channel == "hs_fans":
			for side in [-1, 1]:
				var pin: Vector2 = (inlet + across*9*side).round()
				draw_rect(Rect2(pin-Vector2.ONE, Vector2(3,3)), Color("#ffd158"))
				draw_rect(Rect2(pin, Vector2.ONE), Color.WHITE)
	if not enabled:
		return
	if clipped:
		_draw_jet(ahead,across,length_px)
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
