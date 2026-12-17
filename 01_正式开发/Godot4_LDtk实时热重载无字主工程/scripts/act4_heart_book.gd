extends RefCounted
## 暂停时从当前世界读取乐师和果实。只展示已完成的小节，没见过的声部不泄题。
const Recital := preload("res://scripts/act4_recital.gd")
const Pulse := preload("res://scripts/act4_pulse_fx.gd")
const Format := preload("res://scripts/world_room_format.gd")
const Fruit := preload("res://scripts/special_orange_art.gd")
const Keys := preload("res://scripts/pixel_keycap_fx.gd")
const GOLD := Color("#ffd679")
const TEAL := Color("#7bffe5")
const DIM := Color("#365066")
var remix := false
var can_flip := false
var flips: Array[bool] = []
var conductor
var songs: Array[Dictionary] = []
var oranges: Array[int] = []
var collected: Dictionary

func _init(game: Node) -> void:
	collected = game.saved_special_oranges
	for flip in Recital.FLIPS:
		flips.append(Recital.unlocked(game.saved_unlocked_channels, flip))
	can_flip = not flips.has(false) or Recital.unlocked(game.saved_unlocked_channels,"perm_maestro") or Recital.unlocked(game.temp_unlocked_channels,"perm_maestro")
	if game.room.by_kind.has("Act4Pulse"):
		conductor = game.room.by_kind.Act4Pulse[0]
		remix = can_flip and conductor.remix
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
					var grades := [Recital.best(game.saved_unlocked_channels,id,f.score,false),
						Recital.best(game.saved_unlocked_channels,id,f.score,true)]
					songs.append({"grades":grades, "here": id == game.current, "score": f.score,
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

func can_replay() -> bool:
	return is_instance_valid(conductor) and (conductor.cleared or conductor.replaying)

func _draw_controls(c: CanvasItem, pos: Vector2) -> void:
	for i in 3:
		var dot := pos + Vector2(11*i,4)
		c.draw_rect(Rect2(dot, Vector2(8,8)), Recital.COLORS[i] if flips[i] else DIM)
		c.draw_rect(Rect2(dot+Vector2(2,2),Vector2(4,4)),Color("#050f19"))
	if can_flip:
		Keys.draw_glyph(c,pos+Vector2(36,5),"LEFT",1,TEAL)
		Keys.draw_glyph(c,pos+Vector2(46,3),"B" if remix else "A",2,GOLD)
		Keys.draw_glyph(c,pos+Vector2(59,5),"RIGHT",1,TEAL)
	if can_replay():
		Keys.draw_keycap(c,pos+Vector2(76,1),"E",1.2,TEAL)
		Keys.draw_glyph(c,pos+Vector2(92,3),"RESET",2,TEAL)
		if conductor.replaying:
			Keys.draw_keycap(c,pos+Vector2(113,1),"R",1.2,GOLD)
			Keys.draw_glyph(c,pos+Vector2(130,3),"X",2,GOLD)

func draw_page(c: CanvasItem, panel: Rect2) -> void:
	var area := panel.grow(-10)
	var step := floorf((area.size.x - 28) / 8)
	var row_count := 0
	for song in songs:
		row_count += Pulse.SCORES[song.score].size()
	var stride := floorf((area.size.y - 48) / maxi(1, row_count))
	var px := 2 if stride >= 14 else 1
	_draw_controls(c,area.position)
	var top := area.position.y+20
	for song in songs:
		var lines: Array = (Pulse.REMIX if remix else Pulse.SCORES)[song.score]
		var grade: int = song.grades[int(remix)]
		var reveal: bool = grade > 0 if remix else song.done
		var height := stride * lines.size()
		var strip := Rect2(area.position.x, top, area.size.x, height - 4)
		c.draw_rect(strip, Color("#102c3e") if reveal else Color("#0b1929"))
		if song.here:
			c.draw_rect(strip, GOLD, false, 1)
		if grade > 0:
			Recital.draw_stars(c, Vector2(strip.position.x+2, floorf(strip.get_center().y)-3), grade, GOLD if remix else TEAL, 8)
		else:
			heart(c, Vector2(strip.position.x+5, floorf(strip.get_center().y)-7), TEAL if reveal else DIM)
		for i in lines.size():
			var y := floorf(top + (i+0.5)*stride) - 2
			var x := strip.position.x + 26 + floorf(step*0.5)
			var color := GOLD
			if song.score == "boss":
				color = [GOLD, TEAL, Color("#ff899a")][Pulse.FACES[i]]
			c.draw_rect(Rect2(x, y, step*7, 1), DIM)
			for beat in 8:
				var mark := Vector2(x+step*beat, y)
				if reveal and beat in lines[i]:
					if song.score == "rest":
						var side: int = (Pulse.REMIX_SIDES if remix else Pulse.SIDES)[i][lines[i].find(beat)]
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
