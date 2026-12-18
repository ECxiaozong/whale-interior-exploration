extends Node2D
## 上下半区月白花与血棘独立自然分布，微尘沿各自重力显露桥面。

var preview_time := -1.0
var _hero: Node2D
var _mirror_y := -1.0
var _snow_mode := false
var _time := 0.0
var _lilies: Array[Dictionary] = []
var _boughs: Array[Dictionary] = []
var _petals: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []
var _bounds := Rect2(0, 0, 512, 288)

var _room: Node
var _providers: Array[Callable] = []
var _rng := RandomNumberGenerator.new()
var _spawn_cells := {1.0: [], -1.0: []}

static var _tex_cache := {}

static func _bake(rows: Array, pal: Dictionary) -> ImageTexture:
	var h := rows.size()
	var w := String(rows[0]).length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in h:
		var r: String = rows[y]
		for x in mini(w, r.length()):
			var ch := r[x]
			if pal.has(ch):
				img.set_pixel(x, y, pal[ch])
	return ImageTexture.create_from_image(img)

static func lily_tex(moon_ghost := false, tall := true, bend := 0) -> ImageTexture:
	var key := "lily_%d_%d_%d" % [int(moon_ghost), int(tall), bend]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var rows := [
		"......w...w........",
		".....wyg.wyg.......",
		"......w...w..w.....",
		"......s...s.wyg....",
		"......s..ls..w.....",
		".....ls..s...s.....",
		"......s..s..ls.....",
		".....ls.ls..s......",
		"......s..s..s......",
		".....ll.sls.ll.....",
		"......llsdsl.......",
		".......lsdl........",
		"........sdl........",
		".......dsds........",
	] if (moon_ghost and tall) else ([
		"........h..........",
		".......hbh.........",
		"......bhwbh........",
		"......hbhbh...h....",
		".......bhb...hbh...",
		"......bhwbh.bhwbh..",
		".......hbh...hbh...",
		"......ls.s..ls.s...",
		".....ll..s.ll..s...",
		"......llsdsl.......",
		".......lsdl........",
		"........sdl........",
		".......dsds........",
	] if moon_ghost else [
		"...t.........t.....",
		"....h.......h...t..",
		"..h..r..t...r..h...",
		"..r..r..h..r...r...",
		"...rh.r.r.rr.hr....",
		"....dr.hrrh.rd.....",
		"...hr.rhrhrr..rh...",
		"..h....rsr.....r...",
		".......ds..........",
		"........sr.........",
		".........s.........",
		".........s.........",
		"........ds.........",
		"........rs.........",
		".......dsds........",
	])
	var pal := {
		"d": Color("#385c4e"), "s": Color("#558c6e"), "l": Color("#82ba8e"),
		"w": Color("#ffffff"), "y": Color("#f5d76e"), "g": Color("#e0a838"),
		"h": Color("#8e9be8"), "b": Color("#6472cc"),
	} if moon_ghost else {"d": Color("#1f060e"), "s": Color("#5e1123"), "r": Color("#a81c36"), "h": Color("#e03854"), "t": Color("#ff8095")}
	if not tall and not moon_ghost:
		# Short tufts keep their crown and foot, with three fewer stem rows.
		rows = rows.slice(0, 8) + rows.slice(11)
	for y in rows.size():
		var t := 1.0 - float(y) / (rows.size() - 1)
		var shift := roundi(bend * t * t)
		var padded := ".".repeat(4) + String(rows[y]) + ".".repeat(4)
		rows[y] = padded.substr(4 - clampi(shift, -4, 4), 19)
	_tex_cache[key] = _bake(rows, pal)
	return _tex_cache[key]

static func sakura_bough_tex(corrupt := false) -> ImageTexture:
	var key := "bough_%d" % int(corrupt)
	if _tex_cache.has(key):
		return _tex_cache[key]
	var rows := [
		"..oobrbooooo......obro......",
		"....obrrbbo....obrb.........",
		".....obrb..ooobro...........",
		"..t..bro..obrrb.............",
		"..rbobr...brbo.r............",
		"...obo...bro...brt..........",
		"....br..bro.....b...........",
		".....brbro......b..r........",
		"....obrr.......br.br........",
		".....bro........bbr.........",
		".....br..r.......b..........",
		"..t..obrb.......br..........",
		"..r..bro.......br...........",
		"...rbro.........r...........",
		"....br...........rt.........",
		".....r......................",
		".....br.....................",
		"......t.....................",
	] if corrupt else [
		"osls........................",
		".osllso.....os..............",
		"...oslglso..osl.............",
		".....osllglgslo.............",
		".......oslso..osll..........",
		"......ls...ll...osllgso.....",
		".....glw...slo......osllgs..",
		"....lgwl...ls..gl.....l..ss.",
		".....ll....l..glwg....s...l.",
		".....g....lgw..ll....glw..lg",
		"..........wgl...g....ll...l.",
		"..........ls....l....g......",
		"...........g....l....l......",
		"...........l........gl......",
		"...........g.........l......",
		".....................l......",
		".....................g......",
		".....................w......",
	]
	var pal := {"o": Color("#220710"), "b": Color("#5c1324"), "r": Color("#9e2039"), "t": Color("#db3d5a")} if corrupt else {"o": Color("#385c4e"), "s": Color("#558c6e"), "l": Color("#82ba8e"), "g": Color("#e8cf7a"), "w": Color("#ffffff")}
	_tex_cache[key] = _bake(rows, pal)
	return _tex_cache[key]

static func frost_prism_tex(corrupt := false) -> ImageTexture:
	var key := "prism_%d" % int(corrupt)
	if _tex_cache.has(key):
		return _tex_cache[key]
	var rows := [
		".obrbboo.",
		"..brbo...",
		"..obro.r.",
		"...brbr..",
		"..r.bo...",
		"...br....",
		"...bro...",
		"....br.t.",
		".....br..",
		".....r...",
		"....t....",
	] if corrupt else [
		"..ocwho..",
		".c.owho.c",
		".h.owhc.h",
		".c.ohhc.c",
		"..c.ohc.c",
		"..c.ohc..",
		"....ohc..",
		"....och..",
		".....oc..",
		".....ch..",
		".....c...",
	]
	var pal := {"o": Color("#220710"), "b": Color("#5c1324"), "r": Color("#912138"), "t": Color("#c43850")} if corrupt else {"o": Color("#425b78"), "c": Color("#98bede"), "h": Color("#dff3ff"), "w": Color("#ffffff")}
	_tex_cache[key] = _bake(rows, pal)
	return _tex_cache[key]

static func petal_tex(snow := false, small := false, corrupt := false) -> ImageTexture:
	var key := "pt_%d_%d_%d" % [int(snow), int(small), int(corrupt)]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var rows := ["p", "m"] if small else [".p", "pm"]
	var pal := {"p": Color("#fff8e0"), "m": Color("#e8d48c")}
	if corrupt:
		rows = ["r"] if small else ["rv"]
		pal = {"r": Color("#d42c49c0"), "v": Color("#9142b8b8")}
	elif snow:
		rows = ["p", "m"]
		pal = {"p": Color("#fff8e0"), "m": Color("#c8cff8")}
	_tex_cache[key] = _bake(rows, pal)
	return _tex_cache[key]

func _cell(w: int, h: int, raw: PackedInt32Array, x: int, y: int) -> int:
	if x < 0 or x >= w or y < 0 or y >= h:
		return 1
	return raw[y * w + x]

func drip_anchors() -> Array[Vector2]:
	return []

func sample_kelp_pos() -> Vector2:
	return _boughs[0].pos if not _boughs.is_empty() else Vector2.ZERO

func max_kelp_deflection() -> float:
	return 1.2

func sample_tuft_pos() -> Vector2:
	return _lilies[0].pos if not _lilies.is_empty() else Vector2.ZERO

func max_tuft_lean() -> float:
	var best := 0.0
	for l in _lilies:
		best = maxf(best, absf(float(l.lean)))
	return best

func configure(
	w: int, h: int, raw: PackedInt32Array, offset: Vector2,
	_pal: Dictionary, hero: Node2D,
	blocked_rects: Array[Rect2], water_rects: Array[Rect2],
	room: Node = null
) -> void:
	_room = room
	_hero = hero
	process_physics_priority = 1
	for cells in _spawn_cells.values():
		cells.clear()
	_bounds = Rect2(offset, Vector2(float(w) * 16.0, float(h) * 16.0))
	_mirror_y = room.mirror_y_px() if (room != null and room.has_method("mirror_y_px")) else -1.0
	# 全第五幕镜像房统一采用「落樱圣堂 × 血肉彼岸」生态，彻底去除雪洞感
	_snow_mode = false
	_lilies.clear()
	_boughs.clear()
	_petals.clear()
	_ripples.clear()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded

	var single_realm := str(room.settings.get("act5_realm", "")) if (room != null and room.get("settings") is Dictionary) else ""
	var exclusions := blocked_rects + water_rects
	var bough_anchors := {false: [] as Array[Vector2], true: [] as Array[Vector2]}
	for y in h:
		for x in w:
			if _cell(w, h, raw, x, y) != 0:
				continue
			var corner := offset + Vector2(x, y) * 16.0
			var cell := Rect2(corner, Vector2(16, 16))
			var lower := (single_realm == "lower") or (single_realm != "upper" and _mirror_y > 0.0 and cell.position.y >= _mirror_y)
			if lower or _mirror_y <= 0.0 or cell.end.y <= _mirror_y:
				_spawn_cells[-1.0 if lower else 1.0].append(corner)
			if _mirror_y > 0.0 and not lower and cell.end.y > _mirror_y:
				continue
			# 上半区重力向下(+y): 地面在 y+1, 天花板在 y-1;
			# 下半区重力向上(-y): 脚下地面在 y-1, 头顶天花板在 y+1.
			var floor_y := y - 1 if lower else y + 1
			var ceil_y := y + 1 if lower else y - 1
			var floor_flower := floor_y >= 0 and floor_y < h and _cell(w, h, raw, x, floor_y) == 1
			var ceiling := ceil_y >= 0 and ceil_y < h and _cell(w, h, raw, x, ceil_y) == 1
			if not floor_flower and not ceiling:
				continue
			# 上下半区使用独立盐值，避免在对称地形上出现轴对称排布
			var side_salt := 50331653 if lower else 12582917
			var hv := absi((x * 73856093) ^ (y * 19349663) ^ (w * 83492791) ^ side_salt)
			if hv % 7 > (1 if floor_flower else 0):
				continue
			var anchor_y := corner.y + (0.0 if (floor_flower == lower) else 16.0)
			if _mirror_y > 0.0 and is_equal_approx(anchor_y, _mirror_y):
				continue
			var anchor := Vector2(corner.x + 8.0, anchor_y)
			var footprint := cell
			if not floor_flower and not _snow_mode:
				var side_boughs: Array[Vector2] = bough_anchors[lower]
				if side_boughs.size() >= 4 or side_boughs.any(func(p): return absf(p.x - corner.x) < 72.0):
					continue
				footprint.size.x = 32
				anchor.x = corner.x
				if x + 1 >= w or _cell(w, h, raw, x + 1, y) != 0:
					continue
			if _excluded(footprint, exclusions):
				continue
			if floor_flower:
				_lilies.append({
					"pos": anchor, "ghost": not lower, "inv": lower, "tall": hv % 3 != 0,
					"phase": float(hv % 628) * 0.01, "lean": 0.0, "vel": 0.0,
				})
			else:
				if not _snow_mode:
					(bough_anchors[lower] as Array[Vector2]).append(anchor)
				_boughs.append({"pos": anchor, "inv": lower, "prism": _snow_mode})

	for i in (24 if _snow_mode else 20):
		var pt := {"side": -1.0 if _mirror_y > 0.0 and i % 2 else 1.0}
		if not _spawn_cells[pt.side].is_empty():
			_respawn(pt)
			_petals.append(pt)

func _excluded(rect: Rect2, exclusions: Array[Rect2]) -> bool:
	for obstacle in exclusions:
		if obstacle.intersects(rect):
			return true
	return false

func disturb(world_pos: Vector2, radius := 46.0, impulse := 64.0) -> void:
	for l in _lilies:
		var d: float = l.pos.distance_to(world_pos)
		if d < radius:
			var dir := signf(float(l.pos.x) - world_pos.x)
			l.vel = float(l.vel) + (dir if dir != 0.0 else 1.0) * impulse * 0.035 * (1.0 - d / radius)

func _update_flowers(dt: float) -> void:
	for l in _lilies:
		if is_instance_valid(_hero) and "velocity" in _hero and l.pos.distance_to(_hero.position) < 16.0:
			l.vel = float(l.vel) + clampf(_hero.velocity.x * 0.018, -2.2, 2.2)
		var target := sin(_time * 1.4 + float(l.phase)) * 0.10
		l.vel = (float(l.vel) + (target - float(l.lean)) * 18.0 * dt) * exp(-5.0 * dt)
		l.lean = clampf(float(l.lean) + float(l.vel) * dt * 8.0, -0.45, 0.45)

func register_surface_provider(provider: Callable) -> void:
	if provider.is_valid() and not _providers.has(provider):
		_providers.append(provider)

func _surface(rect: Rect2, node: Node2D) -> Dictionary:
	return {"rect": rect, "node": node, "side": -1.0 if _mirror_y > 0.0 and rect.get_center().y > _mirror_y else 1.0}

# Providers return additional platform nodes. Rectangles use the flora layer's coordinates.
func collect_landing_surfaces(room: Node) -> Array[Dictionary]:
	var surfaces: Array[Dictionary] = []
	if not is_instance_valid(room):
		return surfaces
	for rect: Rect2 in room.grid.solids:
		surfaces.append(_surface(rect, null))
	var nodes := {}
	for kind in ["MirrorBridge", "Act2Platform", "AcidRaft", "ToggleBlock", "Act2PhaseBlock", "Act2Solid"]:
		for node in room.by_kind.get(kind, []):
			nodes[node] = true
	if is_instance_valid(room.brain_mirror):
		for pair in room.brain_mirror.bridges:
			nodes[pair.upper] = true
			nodes[pair.lower] = true
	if room.is_inside_tree():
		for group in ["invisible_platform", "dust_surface"]:
			for node in room.get_tree().get_nodes_in_group(group):
				if room.is_ancestor_of(node):
					nodes[node] = true
	for provider in _providers:
		if provider.is_valid():
			for node in provider.call():
				nodes[node] = true
	for node in nodes:
		if not is_instance_valid(node) or not node is Node2D or node.is_queued_for_deletion():
			continue
		var has_shape := false
		for part in node.get_children():
			if part is CollisionShape2D and part.shape is RectangleShape2D:
				var size: Vector2 = part.shape.size
				var transform_to_layer := global_transform.affine_inverse() * (part as Node2D).global_transform
				surfaces.append(_surface(transform_to_layer * Rect2(-size * 0.5, size), node))
				has_shape = true
		if not has_shape and node.has_meta("size"):
			var size: Vector2 = node.get_meta("size")
			surfaces.append(_surface(Rect2(to_local(node.global_position) - size * 0.5, size), node))
	return surfaces

func _respawn(pt: Dictionary) -> void:
	var cells: Array = _spawn_cells[pt.side]
	var corner: Vector2 = cells[_rng.randi_range(0, cells.size() - 1)]
	pt.pos = corner + Vector2(_rng.randf_range(2, 13), _rng.randf_range(2, 13))
	if is_instance_valid(_room) and is_instance_valid(_room.brain_mirror) and not _room.brain_mirror.bridges.is_empty() and _rng.randf() < 0.28:
		var pairs: Array = _room.brain_mirror.bridges
		var pair = pairs[_rng.randi_range(0, pairs.size() - 1)]
		var face: Vector2 = pair.face(float(pt.side))
		var cand := Vector2(
			face.x + _rng.randf_range(-pair.size.x * 0.42, pair.size.x * 0.42),
			face.y - float(pt.side) * _rng.randf_range(20.0, 52.0)
		)
		if _bounds.has_point(cand) and (_mirror_y <= 0.0 or (_mirror_y - cand.y) * float(pt.side) > 4.0):
			pt.pos = cand
	pt.spd = _rng.randf_range(11, 22)
	pt.drift = _rng.randf_range(-8, 8)
	pt.phase = _rng.randf_range(0, TAU)
	pt.small = _rng.randf() < 0.4
	pt.landed = false
	pt.linger = 0.0
	pt.node = null

func _advance(pt: Dictionary, dt: float, surfaces: Array[Dictionary]) -> void:
	var side: float = pt.side
	if pt.landed:
		if is_instance_valid(pt.node):
			var now := to_local(pt.node.global_position)
			pt.pos += now - Vector2(pt.prev_node_pos)
			pt.prev_node_pos = now
		pt.linger -= dt
		if _mirror_y > 0.0 and (_mirror_y - pt.pos.y) * side <= 0.0:
			_hit_axis(pt, pt.pos.x)
		elif pt.linger <= 0.0:
			_respawn(pt)
		return

	var start: Vector2 = pt.pos
	var end := start + Vector2(pt.drift + sin(_time * 1.6 + pt.phase) * 5.5, side * pt.spd) * dt
	var best := INF
	var hit := {}
	var axis_hit := _mirror_y > 0.0 and (_mirror_y - end.y) * side <= 0.0
	if axis_hit:
		best = inverse_lerp(start.y, end.y, _mirror_y)
	for surface in surfaces:
		var rect: Rect2 = surface.rect
		var face := rect.position.y if side > 0 else rect.end.y
		if (face - start.y) * side < 0 or (end.y - face) * side < 0 or end.y == start.y:
			continue
		var fraction := inverse_lerp(start.y, end.y, face)
		var x := lerpf(start.x, end.x, fraction)
		if fraction < best and x >= rect.position.x and x <= rect.end.x:
			best = fraction
			hit = surface
	if not hit.is_empty():
		pt.pos = start.lerp(end, best)
		pt.landed = true
		pt.linger = 1.5
		pt.node = hit.node
		if is_instance_valid(pt.node):
			pt.prev_node_pos = to_local(pt.node.global_position)
	elif axis_hit:
		_hit_axis(pt, lerpf(start.x, end.x, best))
	elif _bounds.has_point(end):
		pt.pos = end
	else:
		_respawn(pt)

func _hit_axis(pt: Dictionary, x: float) -> void:
	_ripples.append({"x": x, "side": pt.side, "life": 0.65})
	_respawn(pt)

func _physics_process(dt: float) -> void:
	_time += dt
	_update_flowers(dt)
	for i in range(_ripples.size() - 1, -1, -1):
		_ripples[i].life -= dt
		if _ripples[i].life <= 0.0:
			_ripples.remove_at(i)
	var surfaces := collect_landing_surfaces(_room)
	for pt in _petals:
		_advance(pt, dt, surfaces)
	queue_redraw()

func _draw() -> void:
	for b in _boughs:
		var tex := frost_prism_tex(b.inv) if b.prism else sakura_bough_tex(b.inv)
		draw_set_transform(b.pos.round(), 0.0, Vector2(1, -1 if b.inv else 1))
		draw_texture(tex, Vector2(-4 if b.prism else 0, 0))
	draw_set_transform(Vector2.ZERO)
	for l in _lilies:
		var tex := lily_tex(l.ghost, l.tall, roundi(l.lean * 8.0))
		var sy := -1.0 if l.inv else 1.0
		draw_set_transform(l.pos.round(), 0.0, Vector2(1, sy))
		draw_texture(tex, Vector2(-9, -tex.get_height()))
	draw_set_transform(Vector2.ZERO)
	for pt in _petals:
		var tex := petal_tex(pt.side > 0 and _snow_mode, pt.small, pt.side < 0)
		var pos: Vector2 = pt.pos.round()
		if pt.side > 0:
			pos.y -= tex.get_height()
		var alpha := clampf(float(pt.linger) / 0.4, 0, 1) if pt.landed else 1.0
		draw_texture(tex, pos, Color(Color.WHITE, alpha))
	for rp in _ripples:
		var remaining := float(rp.life) / 0.65
		# 花瓣触镜后沿两侧各推出一道短波，中间留空让倒影透出。
		var radius := roundf(16.0 - 14.0 * remaining * remaining)
		var tint := Color("#e9fcff") if rp.side > 0 else Color("#ff94b7")
		var y := roundf(_mirror_y)
		var arc := roundf(3.0 * sin(PI * remaining)) * float(rp.side)
		for side in [-1.0, 1.0]:
			var x := roundf(rp.x) + radius * float(side)
			draw_rect(Rect2(x - 2, y - arc, 5, 1), Color(tint, remaining * 0.95))
			draw_rect(Rect2(x - side * 3 - 3, y + arc, 7, 1), Color(tint, remaining * 0.65))
