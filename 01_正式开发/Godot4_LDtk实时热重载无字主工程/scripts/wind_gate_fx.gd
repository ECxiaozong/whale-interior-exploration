extends Node2D
## 专用挡风挡板（频道 wind_gate）：只负责挡风，不处理海胆/风口。
## 挡板竖起（handle phase 1）时，关闭 wind_block 指定矩形内的风区与气流特效；横放时恢复。
## 海胆循环仍由 brain_vent 控制器负责，两者互不干扰。

const CHANNEL := "wind_gate"

var room: Node2D
var player: CharacterBody2D
var handle: Node2D
var wind_block_rect := Rect2()
var _zones: Array[Area2D] = []
var _streaks: Array[Node2D] = []
var _blocked := false

func setup(owner_room: Node2D, hero: CharacterBody2D) -> void:
	room = owner_room
	player = hero
	for sw in room.by_kind.get("ToggleSwitch", []):
		if str(sw.get_meta("fields").get("channel", "")) == CHANNEL:
			handle = sw
	for blk in room.by_kind.get("ToggleBlock", []):
		var bf: Dictionary = blk.get_meta("fields")
		if str(bf.get("channel", "")) != CHANNEL or int(bf.get("phase", 0)) != 1:
			continue
		wind_block_rect = _parse_rect(str(bf.get("wind_block", "")))
	_cache_wind()
	_apply(false)

func _parse_rect(text: String) -> Rect2:
	var parts := text.split(",", false)
	if parts.size() == 4:
		return Rect2(float(parts[0]), float(parts[1]), float(parts[2]), float(parts[3]))
	return Rect2()

func _cache_wind() -> void:
	if wind_block_rect.size == Vector2.ZERO:
		return
	var grid: Node = room.get("grid")
	if grid == null:
		return
	for child in grid.get_children():
		if child is Area2D and (child as Area2D).is_in_group("wind"):
			if wind_block_rect.has_point((child as Node2D).position):
				_zones.append(child)
	var fluids: Node = grid.get_node_or_null("Fluids")
	if fluids == null:
		return
	for fx in fluids.get_children():
		if fx is Node2D and wind_block_rect.has_point((fx as Node2D).position):
			_streaks.append(fx)

func _apply(blocked: bool) -> void:
	_blocked = blocked
	for zone in _zones:
		if is_instance_valid(zone):
			zone.collision_layer = 0 if blocked else 32
	for fx in _streaks:
		if is_instance_valid(fx):
			fx.visible = not blocked

func _physics_process(_dt: float) -> void:
	if room == null or room.exiting or handle == null or _zones.is_empty():
		return
	_apply(int(handle.get("phase")) == 1)
