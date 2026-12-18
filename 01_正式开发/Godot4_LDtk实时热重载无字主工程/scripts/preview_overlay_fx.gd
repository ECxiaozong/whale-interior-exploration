extends Node2D
## 影子沙盒专用的新增素材摆拍层：仅在工程根目录存在 .preview_overlays.json 时生效，正式运行零开销。

var _animated: Array[Dictionary] = []
static var _glow_tex: ImageTexture = null


static func _radial_glow() -> ImageTexture:
	if _glow_tex != null:
		return _glow_tex
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center := Vector2(sz - 1, sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var d := Vector2(x, y).distance_to(center) / (sz * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_glow_tex = ImageTexture.create_from_image(img)
	return _glow_tex


static func attach(room: Node2D, room_id: String) -> Node2D:
	if preload("res://scripts/ldtk_world_loader.gd").player_build():
		return null
	var cfg_path := ProjectSettings.globalize_path("res://").path_join(".preview_overlays.json")
	if not FileAccess.file_exists(cfg_path):
		return null
	var raw := FileAccess.get_file_as_string(cfg_path)
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Array:
		return null
	var items := []
	for entry in parsed:
		if entry is Dictionary and str(entry.get("room", "")) in [room_id, "*"]:
			items.append(entry)
	if items.is_empty():
		return null
	var host := preload("res://scripts/preview_overlay_fx.gd").new()
	host.name = "PreviewOverlayHost"
	room.add_child(host)
	for entry: Dictionary in items:
		host._add_item(entry)
	return host


func _add_item(entry: Dictionary) -> void:
	var img_path := str(entry.get("image", ""))
	if img_path.is_empty() or not FileAccess.file_exists(img_path):
		return
	var bytes := FileAccess.get_file_as_bytes(img_path)
	if bytes.is_empty():
		return
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty():
		return
	var tex := ImageTexture.create_from_image(img)
	var frames := maxi(1, int(entry.get("frames", 1)))
	var fw := maxi(1, int(floor(float(img.get_width()) / float(frames))))
	var fh := img.get_height()
	var sc := maxf(0.1, float(entry.get("scale", 1.0)))

	var spr := Sprite2D.new()
	spr.texture = tex
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.position = Vector2(float(entry.get("x", 256.0)), float(entry.get("y", 144.0)))
	spr.scale = Vector2(sc, sc)
	spr.z_index = int(entry.get("z_index", -1))
	spr.offset = Vector2(0.0, -float(fh) * 0.5)
	spr.region_enabled = true
	spr.region_rect = Rect2(0, 0, fw, fh)
	add_child(spr)

	if frames > 1:
		_animated.append({
			"sprite": spr, "frames": frames, "fw": fw, "fh": fh,
			"fps": maxf(0.5, float(entry.get("fps", 6.0))), "time": 0.0,
		})

	var glow_hex := str(entry.get("glow_hex", "")).strip_edges()
	if not glow_hex.is_empty():
		var light := PointLight2D.new()
		light.texture = _radial_glow()
		light.color = Color.from_string(glow_hex, Color("#66e8ff"))
		light.energy = float(entry.get("glow_energy", 0.55))
		light.texture_scale = maxf(0.6, float(maxi(fw, fh)) * sc / 20.0)
		light.position = Vector2(0.0, -float(fh) * 0.5)
		spr.add_child(light)


func _process(delta: float) -> void:
	for anim in _animated:
		var spr := anim.sprite as Sprite2D
		if not is_instance_valid(spr):
			continue
		anim.time += delta
		var idx := int(floor(anim.time * anim.fps)) % int(anim.frames)
		spr.region_rect = Rect2(idx * int(anim.fw), 0, int(anim.fw), int(anim.fh))
