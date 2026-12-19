extends "res://scripts/act4_beat_device.gd"
## 一组只保留当前空中乐句。落地失效，完成后由房间永久频道接管。
var lit := false
var deadline := 0.0
var misses := 0
var tether := 0

func _ready() -> void:
	super()
	# 只挂到同列最近的实顶，不从上方的单向台穿过去。
	var gap := INF
	for wall: Rect2 in room.grid.solids:
		if wall.position.x <= position.x and position.x < wall.end.x and wall.end.y < position.y:
			gap = minf(gap, position.y - wall.end.y)
	if is_finite(gap):
		tether = roundi(gap)

func shot_distance(origin: Vector2, muzzle: Vector2, point: Vector2) -> float:
	var distance := origin.distance_to(global_position)
	if distance <= 28.0 or room._shot_target_distance(muzzle, point, global_position, 14.0) < INF:
		return distance
	return INF

func _group() -> Array:
	return room.by_kind.Act4PulseBell.filter(func(other): return other.fields.channel == fields.channel)

func _reset_phrase() -> void:
	for bell in _group():
		bell.lit = false

func _physics_process(dt: float) -> void:
	super(dt)
	if lit and not room.channels.has(fields.channel) and (hero.is_on_floor() or room.elapsed >= deadline):
		_reset_phrase()

func strike() -> void:
	var delta := delta_sec()
	if absf(delta) > 0.175:
		misses += 1
		miss()
		return
	hero.launch_impulse(Vector2(fields.boost_dx, fields.boost_dy), fields.boost_tiles, 0.32)
	accent("echo", int(fields.note_index), delta)
	var channel: String = fields.channel
	if channel.is_empty() or room.channels.has(channel):
		return
	var group := _group()
	if lit or group.any(func(other): return other.fields.order_index < fields.order_index and not other.lit):
		_reset_phrase()
		return
	lit = true
	deadline = room.elapsed + 2.8
	if group.all(func(other): return other.lit):
		for i in 3:
			if i != fields.note_index:
				play_note(Instruments.note("echo", i), -6.0)
		room._signal_gates(global_position, channel, MINT)
		room._unlock_channel(channel)

func _draw() -> void:
	var delta := delta_sec()
	var opened := absf(delta) <= 0.175
	var active: bool = lit or (not fields.channel.is_empty() and room.channels.has(fields.channel))
	var h := roundi(size.y * 0.5)
	var w := roundi(size.x * 0.5)
	var gap := 5 if opened else 0
	var ivory := GOLD if opened else Color("#a48691")
	var shell := Color("#4a3552")
	for row in range(h, tether):
		var gold_band := posmod(row - h, 6) == 4
		draw_rect(Rect2(-1,-row,2,1), Color("#977265") if gold_band else shell)
		if gold_band:
			draw_rect(Rect2(-2,-row,4,1), Color("#bd8771"))
	if tether > h:
		draw_rect(Rect2(-3,-tether,6,2), Color("#816273"))
	var radius := maxi(w,h) + 6
	if opened:
		Instruments.ring(self,Vector2.ZERO,radius+2,5,Color(GOLD,0.22))
		Instruments.ring(self,Vector2.ZERO,radius,2,GOLD)
	if delta >= -0.26 and delta <= 0.0:
		var approach := radius + roundi(-delta * 14.0 / 0.26)
		Instruments.ring(self,Vector2.ZERO,approach,2,PEAK)
	var dots := int(fields.order_index) + 1
	for i in dots:
		draw_rect(Rect2(4*i-2*dots+1,-h-3,2,2), MINT if active else GOLD)
	draw_rect(Rect2(-1,-h,2,5),ivory)
	draw_rect(Rect2(-4,-h+3,8,2),shell)
	var core := MINT if opened else (Color("#59cbbf") if active else Color("#623854"))
	for y in range(-5,6):
		var span := 4 - floori(absf(y)*0.6)
		draw_rect(Rect2(-span,y,span*2,1),core)
	for side in [-1,1]:
		for y in range(-h+4,h-2):
			var t := float(y+h-4) / maxf(1,2*h-7)
			var tip := roundi(sin(t * PI) * (w-5) + 3)
			var inner := gap + (2 if active else 0)
			var outer := gap + tip
			var x := inner if side > 0 else -outer
			draw_rect(Rect2(x,y,maxi(1,outer-inner),1),shell)
			draw_rect(Rect2(side*outer,y,1,1),ivory)
			var seam := roundi(tip * 0.45)
			if outer - inner > 3:
				draw_rect(Rect2(side*(outer-2),y,1,1),Color("#ab6b67") if opened else Color("#78526a"))
				draw_rect(Rect2(side*(outer-seam),y,1,1),Color("#d99672") if opened else Color("#34253f"))
			if posmod(y,5) == 0:
				draw_rect(Rect2(side*(outer-1),y,1,1),ivory)
	draw_rect(Rect2(-2,h-3,4,2),GOLD if opened else ivory)
	if opened:
		draw_rect(Rect2(-1,-3,2,6),PEAK)
	if flash > 0.0:
		for i in 32:
			var ray := Vector2.from_angle(i * TAU / 32)
			var p := (ray * (w+22-flash*72)).round()
			draw_rect(Rect2(p,Vector2(2,2)),Color(GOLD if i%2 else MINT,flash/0.28))
	sparks()
