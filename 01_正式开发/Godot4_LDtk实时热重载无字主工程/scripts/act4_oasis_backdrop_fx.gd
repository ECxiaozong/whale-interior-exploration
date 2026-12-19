extends Node2D
## 远处的鲸肋和近处可拨动的珊瑚弦分别遮在中景墙后、前。
const Instruments := preload("res://scripts/act4_multi_instrument_fx.gd")
const SKY := [Color("#0a2138"), Color("#103552"), Color("#184c6b"), Color("#113854")]
const RIB := Color("#245675")
const EDGE := Color("#3e7d9b")
const RIM := Color("#85cadb")
const MOON := Color("#9ef4ff")
var extent: Vector2i
var clock := 0.0

func _ready() -> void:
	name = "Act4OasisBackdropFX"
	z_index = -35
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink
	var harp := CoralHarp.new()
	harp.name = "CoralHarp"
	harp.use_parent_material = true
	harp.z_as_relative = false
	harp.z_index = -1
	harp.extent = extent
	add_child(harp)

func _physics_process(dt: float) -> void:
	var frame := int(clock * 12)
	clock += dt
	if frame != int(clock * 12):
		queue_redraw()

func _arch(x: int, top: int) -> void:
	for side: int in [-1, 1]:
		var column := x + side*80
		var base := top + 92
		for j in 46:
			var t := j / 46.0
			var rib_x := x + side * roundi(80 * sqrt(t*(2.0-t)))
			var y := top + 2*j
			var width := 9 + roundi(12 * pow(1-t, 8))
			draw_rect(Rect2(rib_x-width, y, width*2, 2), RIB)
			draw_rect(Rect2(rib_x-4, y, 9, 2), EDGE)
			draw_rect(Rect2(rib_x-side*4, y, 1, 2), RIM)
			if j%8 == 7:
				draw_rect(Rect2(rib_x-7, y, 15, 1), RIB)
		if base < extent.y:
			draw_rect(Rect2(column-9, base, 18, extent.y-base), RIB)
			draw_rect(Rect2(column-4, base, 9, extent.y-base), EDGE)
			draw_rect(Rect2(column-4, base, 1, extent.y-base), RIM)
			for y in range(base, extent.y, 48):
				draw_rect(Rect2(column-12, y, 24, 5), EDGE)
				draw_rect(Rect2(column-9, y, 18, 1), RIM)
	for i in range(-5, 6):
		var w := 6-absi(i)
		draw_rect(Rect2(x-w, top+i, 2*w, 1), RIM if w < 3 else EDGE)

func _draw() -> void:
	for y in range(0, extent.y, 4):
		var t := 3.0*y / extent.y
		var i := floori(t)
		draw_rect(Rect2(0, y, extent.x, 4), SKY[i].lerp(SKY[i+1], t-i))
	for x in range(96, extent.x+80, 160):
		_arch(x, 32)
	for x in range(60, extent.x+extent.y/3, 126):
		var tint := Color(MOON, 0.10 + 0.03*sin(clock*0.65+x))
		for y in range(0, extent.y, 4):
			var start := x - floori(y*0.32) + roundi(3*sin(clock*0.35+x))
			draw_rect(Rect2(start, y, 19+floori(y*0.04), 4), tint)
			draw_rect(Rect2(start-7, y, 3, 4), tint)

class CoralHarp extends Node2D:
	const Symphony := preload("res://scripts/act4_symphony_audio.gd")
	const Encore := preload("res://scripts/act4_snow_encore_fx.gd")
	const SECRET_CODE := Encore.SECRET_CODE
	const NOTES := [72, 75, 77, 79, 82, 84, 87, 91]
	const MINT := Color("#8cffea")
	const GOLD := Color("#fff1b0")
	var extent: Vector2i
	var strings: Array[Dictionary] = []
	var _pluck_history: Array[int] = []
	var muted := false
	var motes := PackedVector2Array()
	@onready var voices := Instruments.Voices.new()
	var time := 0.0
	@onready var room = get_parent().get_parent()

	# 固定在格心，最大横振 5px。每个开放区间两端都留出珊瑚芽与弦尾的净空。
	func _spans(col: int) -> Array[Vector2i]:
		var grid = room.grid
		var spans: Array[Vector2i] = []
		var start := -1
		for row in range(grid._terrain_h + 1):
			var y := roundi(grid.terrain.position.y) + row*16
			if grid._is_same_kind_at(col, row, 0):
				if start < 0:
					start = maxi(24, y+4)
			elif start >= 0:
				var end := mini(extent.y-40, y-3)
				if end-start >= 8:
					spans.append(Vector2i(start, end))
				start = -1
		return spans

	func _clear_column(px: int) -> bool:
		for lure in room.by_kind.get("AnglerLure", []):
			if absf(lure.position.x-px) < 12:
				return false
		return room.level.identifier != "A4_19" or absi(px-Encore.VAULT.x) >= 28

	func _ready() -> void:
		add_child(voices)
		var grid = room.grid
		var step := extent.x / 9.0
		# 先从右向左给每根弦预留净空，避免厚墙把第八弦挤出可见区。
		var columns := {}
		var limits: Array[int] = []
		for col in range(grid._terrain_w-1, -1, -1):
			var px := roundi(grid.terrain.position.x) + 16*col + 8
			if not _clear_column(px):
				continue
			var spans := _spans(col)
			if spans.is_empty():
				continue
			columns[px] = spans
			if limits.is_empty() or px <= limits[0]-32:
				limits.push_front(px)
		for i in NOTES.size():
			var x := roundi(step*(i+1))
			var best := 0
			var score := -INF
			var remaining := NOTES.size()-i
			for px: int in columns:
				if limits.size() >= remaining and px > limits[-remaining]:
					continue
				if not strings.is_empty() and px-strings[-1].x < 32:
					continue
				var distance := absf(px-x)/step
				var rank := -distance
				if distance <= 0.34:
					for span: Vector2i in columns[px]:
						rank += (span.y-span.x)/16.0
				if rank > score:
					score = rank
					best = px
			strings.append({"x":best, "spans":columns.get(best, []), "age":1.0, "hit_y":0.0, "inside":false, "glint":false})
		for i in 18:
			var p := Vector2.ZERO
			for j in 40:
				p = Vector2(12+posmod(i*71+j*37, extent.x-24), 24+posmod(i*47+j*29, extent.y-48))
				var cell: Vector2i = grid.terrain.local_to_map(p-grid.terrain.position)
				if grid._is_same_kind_at(cell.x, cell.y, 0):
					break
			motes.append(p)

	func _pluck(idx: int, y: float) -> void:
		var thread := strings[idx]
		thread.age = 0.0
		thread.hit_y = y
		thread.glint = false
		voices.sound("harp", [NOTES[idx]], -13.0)
		var stems := Symphony.unlocked_stems(room.channels)
		if not room.channels.has("perm_symphony_complete") or stems.has("solo") or not stems.has_all(Symphony.MAIN_STEM_IDS):
			return
		if not _pluck_history.is_empty() and _pluck_history[-1] == idx:
			return
		_pluck_history.append(idx)
		if _pluck_history.size() > SECRET_CODE.size():
			_pluck_history.pop_front()
		# 误拨后新起的正确短句也立即给出反馈。
		for n in range(_pluck_history.size(), 0, -1):
			if _pluck_history.slice(-n) == SECRET_CODE.slice(0, n):
				thread.glint = true
				break
		if _pluck_history == SECRET_CODE:
			voices.sound("chime", [75, 82, 79, 87], -4.0, Symphony.BEAT / 4.0)
			room.unlock_channel("perm_stem_solo")

	func _physics_process(dt: float) -> void:
		time += dt
		var hero = room.player
		if not is_instance_valid(hero) or room.exiting:
			return
		var p: Vector2 = hero.body_rect().get_center()
		var moving: bool = absf(hero.velocity.x) > 8.0 or absf(hero.velocity.y) > 12.0
		# 八弦横贯通道。戴章鱼帽可闷弦越过中间音，停在目标弦上松开也能拨响。
		var was_muted := muted
		muted = hero._hat and room.channels.has("perm_symphony_complete") and not room.channels.has("perm_stem_solo")
		for i in strings.size():
			var thread := strings[i]
			thread.age += dt
			var inside := false
			if absf(p.x-thread.x) <= 8:
				for span: Vector2i in thread.spans:
					if p.y >= span.x and p.y <= span.y:
						inside = true
						break
			if inside and not muted and (moving or was_muted) and not thread.inside and thread.age >= 0.55:
				_pluck(i, p.y)
			thread.inside = inside and not muted and (moving or was_muted)
		queue_redraw()

	func _bell_cap(x: int, top: int, idx: int) -> void:
		var ink := Color("#0a1020")
		var coral := Color("#de787c")
		var bead: Color = Encore.PEARLS.get(idx, Color("#98cbd4"))
		# 五列四行的扇贝口，中瓣下垂，珠色与东龛共用。
		draw_rect(Rect2(x-1, top-4, 3, 4), ink)
		draw_rect(Rect2(x-2, top-3, 5, 3), ink)
		draw_rect(Rect2(x, top-4, 1, 3), GOLD)
		draw_rect(Rect2(x-1, top-3, 3, 2), coral)
		draw_rect(Rect2(x-2, top-2, 5, 1), Color("#ffaf92"))
		draw_rect(Rect2(x-1, top-3, 1, 2), Color("#fff6d6"))
		for s: int in [-1, 1]:
			draw_rect(Rect2(x+2*s, top-1, 1, 1), coral)
		draw_rect(Rect2(x, top-1, 1, 1), GOLD)
		draw_rect(Rect2(x-1, top, 3, 2), bead.darkened(0.44))
		draw_rect(Rect2(x-1, top, 2, 1), bead)
		draw_rect(Rect2(x, top, 1, 2), bead)
		draw_rect(Rect2(x-1, top, 1, 1), Color("#fff6d6"))
		draw_rect(Rect2(x, top+2, 1, 1), Color(bead, 0.64))

	func _draw() -> void:
		for idx in strings.size():
			var thread := strings[idx]
			var x: int = thread.x
			var age: float = thread.age
			var tint := Color(MINT.lerp(GOLD, 0.5+0.5*sin(time*1.6+x)), 0.15 if muted else 0.39)
			var power := pow(maxf(0.0, 1.0-age/0.9), 2)
			for span: Vector2i in thread.spans:
				var top := span.x
				var bottom := span.y
				var length := bottom-top
				var fade := minf(12.0, length*0.4)
				var shimmer := floori(fposmod(time*13+x, length))
				for j in range(length+1):
					var wave := sin(37*age - absf(top+j-thread.hit_y)*0.067)
					var dx := roundi(5*power*wave*sin(PI*j/length))
					var color := GOLD if j == shimmer else tint.lerp(MINT, power)
					color.a *= smoothstep(0.0, fade, mini(j, length-j))
					draw_rect(Rect2(x+dx, top+j, 1, 1), color)
				_bell_cap(x, top, idx)
			if age < 0.9:
				for i in range(-1, 2):
					var spark := Vector2(x+i*age*16, thread.hit_y-age*(17-7*absi(i)))
					draw_rect(Rect2(spark.round(), Vector2(2, 2)), Color(GOLD if i == 0 else MINT, power))
				if thread.glint:
					for i in 10:
						var a := TAU*i/10
						var u := x + roundi(cos(a)*age*27)
						var v := roundi(thread.hit_y + sin(a)*age*20 - age*19)
						draw_rect(Rect2(u, v, 1, 2), Color(GOLD if i%2 else Color.WHITE, sqrt(power)))
		for i in motes.size():
			var p := motes[i] + Vector2(sin(time*0.66+i)*7, cos(time*0.5+3*i)*6)
			var tint := Color(GOLD if i%3 == 0 else MINT, 0.68+0.3*sin(time*2+i))
			draw_rect(Rect2(p.round(), Vector2.ONE*(1+i%2)), tint)
