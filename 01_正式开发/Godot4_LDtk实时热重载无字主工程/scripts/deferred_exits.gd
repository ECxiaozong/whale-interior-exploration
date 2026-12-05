extends RefCounted
## 联调前临时封闭跨幕口。仅改运行副本，热重载关闭开关即可恢复原出口。
const Format := preload("res://scripts/world_room_format.gd")

static func apply(rooms: Dictionary) -> void:
	var acts := {}
	var deferred := {}
	for id in rooms:
		var props := Format.fields(rooms[id].fieldInstances)
		acts[id] = props.get("act", 0)
		if props.get("defer_cross_act", false):
			deferred[id] = true
	if deferred.is_empty():
		return
	for id in rooms:
		var closed := {}
		for layer in rooms[id].layerInstances:
			for e in layer.get("entityInstances", []):
				if e.__identifier != "ExitDoor":
					continue
				var target: String = Format.fields(e.fieldInstances).target_room
				if acts.get(target) != acts[id] and (deferred.has(id) or deferred.has(target)):
					var size := Vector2(e.width, e.height)
					var pos := Vector2(e.px[0] + layer.get("__pxTotalOffsetX", 0), e.px[1] + layer.get("__pxTotalOffsetY", 0))
					closed[e.iid] = Rect2(pos - size * Vector2(e.__pivot[0], e.__pivot[1]), size)
		if closed.is_empty():
			continue
		rooms[id] = rooms[id].duplicate(true)
		for layer in rooms[id].layerInstances:
			if layer.__identifier == "Entities":
				layer.entityInstances = layer.entityInstances.filter(func(e): return not closed.has(e.iid))
			elif layer.__identifier == "Terrain":
				var offset := Vector2(layer.get("__pxTotalOffsetX", 0), layer.get("__pxTotalOffsetY", 0))
				for rect: Rect2 in closed.values():
					var start := ((rect.position - offset) / 16).floor()
					var end := ((rect.end - offset) / 16).ceil()
					for y in range(maxi(0, int(start.y)), mini(layer.__cHei, int(end.y))):
						for x in range(maxi(0, int(start.x)), mini(layer.__cWid, int(end.x))):
							layer.intGridCsv[y * int(layer.__cWid) + x] = 1
