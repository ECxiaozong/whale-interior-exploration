extends Node2D
## 圣井西门。两颗紫灯对应两根烛，金色鹈鹕与拾取物、状态栏用同一张图。
const Store := preload("res://scripts/save_store.gd")
const Art := preload("res://scripts/pelican_boss_art.gd")
var badge := Art.badge_tex()
var candles: Array
var has_badge := false
var lights := -1

static func setup(game: Node, previous_id: String) -> void:
	var room = game.room
	if room.badges_owned.has("pelican"):
		room.channels["pelican_badge"] = true
	if previous_id == "A3_01" or _crossed_before(game):
		room.channels["a2_lung_passage"] = true
	for gate in room.by_kind.get("Gate", []):
		if gate.get_meta("fields").channel != "a2_lung_passage":
			continue
		var seal := new()
		seal.candles = room.by_kind.get("PurpleCandle", [])
		seal.has_badge = room.badges_owned.has("pelican")
		seal.z_index = 8
		var ink := CanvasItemMaterial.new()
		ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		seal.material = ink
		seal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		gate.add_child(seal)
	room.update_gates(0.0, false)

static func _crossed_before(game: Node) -> bool:
	# 深胃西口能踏进 A3_07 东侧门斗，只有这格地图不能证明进过肺腔。
	for id: String in game.minimap._visited.keys() + game.minimap._altars.keys() + [game.checkpoint_room]:
		if id == "A3_07" and id != game.checkpoint_room and not game.minimap._altars.has(id):
			continue
		if game.rooms.has(id) and Store.infer_act_from_room(id, game.rooms) >= 3:
			return true
	return false

func _process(_dt: float) -> void:
	var mask := 0
	for i in candles.size():
		if candles[i].get_meta("lit", false):
			mask |= 1 << i
	if lights != mask:
		lights = mask
		queue_redraw()

func _draw() -> void:
	draw_texture_rect(badge, Rect2(-14, -12, 28, 24), false)
	for i in 2:
		var p := Vector2(0, -17 if i == 0 else 17)
		draw_circle(p, 5, Color("#090e1c"))
		draw_circle(p, 4, Color("#b787fc"))
		draw_circle(p, 3, Color("#fff1ff") if lights & (1 << i) else Color("#231636"))
	if not has_badge:
		# 锁扣压在徽章左下角，区别于能捡起的掉落物。
		draw_rect(Rect2(-14, 2, 9, 8), Color("#090e1c"))
		draw_rect(Rect2(-13, 3, 7, 7), Color("#ffebb0"), false, 2)
		draw_rect(Rect2(-17, 6, 15, 10), Color("#090e1c"))
		draw_rect(Rect2(-16, 7, 13, 8), Color("#ffbc55"))
		draw_rect(Rect2(-11, 9, 3, 4), Color("#27152a"))
