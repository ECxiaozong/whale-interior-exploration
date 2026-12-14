extends Node
const KEYS := ["candle_sync:lung_song_1", "candle_sync:lung_song_2", "candle_sync:lung_song_3"]
var room: Node2D
var lit := {}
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
		var art := fruit.get_node("Art") as Sprite2D
		if solid:
			art.material = null
		elif art.material == null:
			var shader := Shader.new()
			shader.code = "shader_type canvas_item; void fragment(){ vec4 t = texture(TEXTURE, UV); float v = max(t.r,max(t.g,t.b)); COLOR = vec4(vec3(0.72,0.42,1.0)*v,t.a*0.55); }"
			var ghost := ShaderMaterial.new()
			ghost.shader = shader
			art.material = ghost
