extends RefCounted
## 暂停时从当前世界读取乐师和果实。只展示已完成的小节，没见过的声部不泄题。
const Pulse := preload("res://scripts/act4_pulse_fx.gd")
const Format := preload("res://scripts/world_room_format.gd")
const Fruit := preload("res://scripts/special_orange_art.gd")
const Keys := preload("res://scripts/pixel_keycap_fx.gd")
const GOLD := Color("#ffd679")
const TEAL := Color("#7bffe5")
const DIM := Color("#365066")
var songs: Array[Dictionary] = []
var oranges: Array[int] = []
var collected: Dictionary

func _init(game: Node) -> void:
	collected = game.saved_special_oranges
	var ids: Array = game.rooms.keys()
	ids.sort()
	for id: String in ids:
		if not id.begins_with("A4_"):
			continue
		for layer: Dictionary in game.rooms[id].layerInstances:
			for entity: Dictionary in layer.get("entityInstances", []):
				if entity.__identifier == "SpecialOrange":
					oranges.append(int(Format.fields(entity.fieldInstances).variant))
				elif entity.__identifier == "Act4Pulse":
					var f := Format.fields(entity.fieldInstances)
					var key: String = id + ":" + f.channel
					songs.append({"here": id == game.current, "score": f.score,
						"done": game.saved_unlocked_channels.has(key) or game.temp_unlocked_channels.has(key)})

func heart(c: CanvasItem, pos: Vector2, color: Color) -> void:
	for y in Pulse.CORE.size():
		for x in 7:
			var value := int(Pulse.CORE[y][x])
			if value > 0:
				c.draw_rect(Rect2(pos + Vector2(x,y)*2, Vector2(2,2)), color.darkened((3-value)*0.28))

func draw_progress(c: CanvasItem, row: Rect2, reading: bool) -> void:
	var x := row.end.x - 12 - 20 * songs.size()
	for song in songs:
		heart(c, Vector2(x, floorf(row.get_center().y)-7), TEAL if song.done else Color("#a95572"))
		x += 20
	if reading:
		c.draw_rect(Rect2(row.end.x - 5, row.position.y+2, 3, row.size.y-4), TEAL)

func draw_page(c: CanvasItem, panel: Rect2) -> void:
	var area := panel.grow(-10)
	var step := floorf((area.size.x - 28) / 8)
	var row_count := 0
	for song in songs:
		row_count += Pulse.SCORES[song.score].size()
	var stride := floorf((area.size.y - 38) / maxi(1, row_count))
	var px := 2 if stride >= 14 else 1
	var top := area.position.y
	for song in songs:
		var lines: Array = Pulse.SCORES[song.score]
		var height := stride * lines.size()
		var strip := Rect2(area.position.x, top, area.size.x, height - 4)
		c.draw_rect(strip, Color("#102c3e") if song.done else Color("#0b1929"))
		if song.here:
			c.draw_rect(strip, GOLD, false, 1)
		heart(c, Vector2(strip.position.x+5, floorf(strip.get_center().y)-7), TEAL if song.done else DIM)
		for i in lines.size():
			var y := floorf(top + (i+0.5)*stride) - 2
			var x := strip.position.x + 26 + floorf(step*0.5)
			var color := GOLD
			if song.score == "boss":
				color = [GOLD, TEAL, Color("#ff899a")][Pulse.FACES[i]]
			c.draw_rect(Rect2(x, y, step*7, 1), DIM)
			for beat in 8:
				var mark := Vector2(x+step*beat, y)
				if song.done and beat in lines[i]:
					if song.score == "rest":
						var side: int = Pulse.SIDES[i][lines[i].find(beat)]
						Keys.draw_glyph(c, mark-Vector2.ONE*floorf(2.5*px), "LEFT" if side < 0 else "RIGHT", px, TEAL)
					else:
						c.draw_rect(Rect2(mark-Vector2(4,4), Vector2(8,8)), color)
						c.draw_rect(Rect2(mark-Vector2(2,2), Vector2(4,4)), Color("#fff5c0"))
				else:
					c.draw_rect(Rect2(mark-Vector2(2,2), Vector2(4,4)), DIM)
		top += height
	var slot := minf(28, floorf(area.size.x / maxi(1, oranges.size())))
	var left := floorf(area.get_center().x - slot*oranges.size()/2)
	for id in oranges:
		var box := Rect2(left, top + 6, slot-2, slot-2)
		var got := collected.has(str(id))
		c.draw_rect(box, TEAL if got else DIM, false, 1)
		c.draw_texture_rect(Fruit.texture_for(id), box.grow(-2), false, Color.WHITE if got else Color("#22364b"))
		left += slot
