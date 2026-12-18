extends Node
## A3_09 鲸歌长卷的三烛进度：每点亮一根紫烛，壁画旁的供果就实体化三分之一。
## 0/3 只剩骨笼与紫芒虚影；1/3、2/3 从下往上逐段凝出橘肉；3/3 整颗落实并带上暖光。

const KEYS := ["candle_sync:lung_song_1", "candle_sync:lung_song_2", "candle_sync:lung_song_3"]
var room: Node2D
var lit := {}


class SongOrangeArt extends Node2D:
	# 三节骨笼供橘：两道骨肋把果实切成三段，每点一根烛就从下往上凝实一段。
	const R := 6.0
	const BONE := Color("#d8c9ab")
	const BONE_D := Color("#8d7f68")
	const GHOST := Color(0.24, 0.16, 0.36, 0.50)
	const GHOST_RIM := Color(0.62, 0.40, 0.92, 0.42)
	const FLESH := Color("#e0762c")
	const FLESH_HI := Color("#ffb45c")
	const FLESH_D := Color("#8f3f16")
	const LEAF := Color("#7fc08a")

	var stage := 0
	var clock := 0.0

	func _ready() -> void:
		var ink := CanvasItemMaterial.new()
		ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = ink

	func set_stage(value: int) -> void:
		var next := clampi(value, 0, 3)
		if next == stage:
			return
		stage = next
		queue_redraw()

	func _process(delta: float) -> void:
		clock += delta
		queue_redraw()

	func _draw() -> void:
		var seg := (R * 2.0) / 3.0
		var pulse := 0.5 + 0.5 * sin(clock * 2.4)
		# 逐行像素铺果：未凝的段画紫影，已凝的段盖橘肉。像素行最贴合本作画风。
		for py in range(-int(R), int(R) + 1):
			var y := float(py)
			var half := sqrt(maxf(R * R - y * y, 0.0))
			if half <= 0.0:
				continue
			var band := clampi(int(floor((y + R) / seg)), 0, 2)
			var solid := band >= 3 - stage
			var x0 := roundf(-half)
			var w := roundf(half * 2.0)
			if solid:
				var c := FLESH
				if py == int(-R + seg * band):
					c = FLESH_HI
				elif py >= int(R) - 1:
					c = FLESH_D
				draw_rect(Rect2(x0, y, w, 1.0), c)
				draw_rect(Rect2(x0, y, 1.0, 1.0), c.darkened(0.18))
				draw_rect(Rect2(x0 + w - 1.0, y, 1.0, 1.0), c.darkened(0.26))
			else:
				draw_rect(Rect2(x0, y, w, 1.0), GHOST)
				draw_rect(Rect2(x0, y, 1.0, 1.0), GHOST_RIM)
				draw_rect(Rect2(x0 + w - 1.0, y, 1.0, 1.0), GHOST_RIM)
				if (py + int(clock * 4.0)) % 3 == 0:
					draw_rect(Rect2(roundf(-half * 0.45), y, 1.0, 1.0),
						Color(0.78, 0.58, 1.0, 0.28 + 0.20 * pulse))
		if stage == 0:
			# Cold reflected light picks out the shell while its center stays translucent.
			draw_rect(Rect2(-4, -5, 3, 1), Color("#c8a9f0"))
			draw_rect(Rect2(-5, -4, 2, 1), Color("#f2e4ff"))
			draw_rect(Rect2(-6, -3, 1, 3), Color("#cab2ed"))
			draw_rect(Rect2(3, 4, 2, 1), Color("#9b80c5"))
			var gleam := clampf((pulse - 0.65) / 0.35, 0.0, 1.0)
			draw_rect(Rect2(-7, -4, 5, 1), Color(0.90, 0.80, 1.0, gleam))
			draw_rect(Rect2(-5, -6, 1, 5), Color(0.90, 0.80, 1.0, gleam))
		# 骨肋：虚段用暗骨色，已经凝实的段用亮骨色，边界就是"进度线"。
		for i: int in [1, 2]:
			var ry := -R + seg * float(i)
			var half := sqrt(maxf(R * R - ry * ry, 0.0))
			var reached: bool = i >= 3 - stage
			var rib := BONE if reached else BONE_D
			draw_line(Vector2(roundf(-half), roundf(ry)), Vector2(roundf(half), roundf(ry)),
				Color(rib, 0.92 if reached else 0.40), 1.0)
		# 三烛齐亮才长出蒂叶；在此之前顶上留一颗随进度变亮的紫芒。
		if stage >= 3:
			draw_rect(Rect2(-1, -R - 3, 2, 3), Color("#6b4a2b"))
			draw_rect(Rect2(1, -R - 3, 2, 1), LEAF)
			draw_rect(Rect2(2, -R - 2, 1, 1), LEAF.darkened(0.2))
			draw_circle(Vector2(0, 0), R + 3.0 + pulse * 0.8,
				Color(1.0, 0.66, 0.26, 0.055 + 0.02 * pulse))
		else:
			draw_rect(Rect2(-1, -R - 3, 2, 1),
				Color(0.70, 0.48, 1.0, 0.16 + 0.16 * pulse))


func setup(owner_room: Node2D) -> void:
	room = owner_room
	room.channel_unlocked.connect(_on_channel)
	_refresh()


func restore(unlocked: Dictionary) -> void:
	for key in KEYS:
		if unlocked.get(key, false):
			lit[key] = true
	_refresh()


func _on_channel(key: String) -> void:
	if key in KEYS:
		lit[key] = true
		_refresh()


func _refresh() -> void:
	for candle in room.by_kind.get("PurpleCandle", []):
		if candle.has_node("SongGallery"):
			candle.get_node("SongGallery").set_bubbles(lit.size())
	for fruit in room.by_kind.get("Orange", []):
		if not fruit.get_meta("fields").get("song_reward", false):
			continue
		if fruit.get_meta("song_collected", false) or not fruit.visible:
			continue
		var solid := lit.size() == KEYS.size()
		fruit.collision_layer = 4 if solid else 0
		_dress(fruit, lit.size())


func _dress(fruit: Node2D, stage: int) -> void:
	# 供果换成三节骨笼造型：原图集只留空壳（贴图清空），进度全由 SongOrangeArt 画。
	var art := fruit.get_node_or_null("Art") as Sprite2D
	if art != null:
		art.texture = null
		art.material = null
	var cage := fruit.get_node_or_null("SongOrangeArt") as SongOrangeArt
	if cage == null:
		cage = SongOrangeArt.new()
		cage.name = "SongOrangeArt"
		fruit.add_child(cage)
	cage.set_stage(stage)
