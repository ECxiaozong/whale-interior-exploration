extends Node
## A3_09 鲸歌长卷的三烛进度：每点亮一根紫烛，壁画旁的供果就实体化三分之一。
## 0/3 只剩骨笼与紫芒虚影；1/3、2/3 从下往上逐段凝出橘肉；3/3 整颗落实并带上暖光。

const KEYS := ["candle_sync:lung_song_1", "candle_sync:lung_song_2", "candle_sync:lung_song_3"]
var room: Node2D
var lit := {}


const FruitArt := preload("res://scripts/special_orange_art.gd")

class SongOrangeArt extends Node2D:
	static var phases := {}
	var stage := 0
	var clock := 0.0

	func _ready() -> void:
		var ink := CanvasItemMaterial.new()
		ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = ink
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func set_stage(value: int) -> void:
		stage = clampi(value, 0, 3)
		set_process(stage == 0)
		queue_redraw()

	func _process(dt: float) -> void:
		clock += dt
		queue_redraw()

	func _draw() -> void:
		if not phases.has(stage):
			var img := FruitArt.texture_for(FruitArt.WHALEWICK).get_image()
			for y in 16:
				if y >= 16 - stage * 4:
					break
				for x in 16:
					var c := img.get_pixel(x, y)
					if c.a == 0:
						continue
					var shade := Color("#745780").lerp(Color("#e6cbfc"), c.v)
					if y < 5:
						shade = Color("#7ecabe")
					shade.a = 0.75 if y < 5 or c == Color("#ffe58a") else 0.38
					img.set_pixel(x, y, shade)
			phases[stage] = ImageTexture.create_from_image(img)
		draw_texture(phases[stage], Vector2(-8, -8))
		if stage == 0:
			var gleam := Color(0.94, 0.86, 1.0, 0.55 + 0.45 * sin(clock * 2.4))
			draw_rect(Rect2(-6, -1, 4, 1), gleam)
			draw_rect(Rect2(-5, -2, 1, 3), gleam)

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
	for fruit in room.by_kind.get("SpecialOrange", []):
		if not fruit.get_meta("fields").get("song_reward", false):
			continue
		if fruit.get_meta("special_claimed", false) or not fruit.visible:
			continue
		var solid := lit.size() == KEYS.size()
		fruit.collision_layer = 4 if solid else 0
		var art := fruit.get_node("Art") as Sprite2D
		art.visible = solid
		fruit.get_node("Glow").visible = solid
		var ghost := fruit.get_node_or_null("SongOrangeArt") as SongOrangeArt
		if ghost == null and not solid:
			ghost = SongOrangeArt.new()
			ghost.name = "SongOrangeArt"
			fruit.add_child(ghost)
		if ghost != null:
			ghost.visible = not solid
			ghost.set_stage(lit.size())
