extends Node2D
## 第五幕·鲸脑「镜花水月」专属意境生态层（z=1，100% 纯像素 ImageTexture + 1px 像素点，零矢量抗锯齿）：
## 彻底取代胃袋钟乳石/海草/蘑菇，呈现：
## 1. 虚实双生彼岸花（实界：绯红曼珠沙华；mirror_y 倒影虚界：冷月幻白彼岸花），走过/开炮时轻柔摇曳；
## 2. 洞檐斜探墨枝残樱 & 寒晶冰棱（按房间气候自动切换「落樱镜庭」或「寒渊雪殿」）；
## 3. 极克制的呼吸感落樱花瓣 / 寂静微雪粒子，触碰 mirror_y 水月镜线时漾开 1px 银红水月涟漪。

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

static func lily_tex(moon_ghost := false, tall := true) -> ImageTexture:
	var key := "lily_%d_%d" % [int(moon_ghost), int(tall)]
	if _tex_cache.has(key):
		return _tex_cache[key]
	# 17x15 像素曼珠沙华（彼岸花）：修长舒卷的放射状凤凰花丝与反卷绯红花瓣
	var rows := [
		"...t....t....t...",
		".t..r..rWr..r..t.",
		"..r..RRHBHRR..r..",
		"r..rRBBBBBBBRr..r",
		".oo.oRRHBHRRo.oo.",
		".....ooRdRoo.....",
		".......oso.......",
		".......oSo.......",
		".......oso.......",
		".......oSo.......",
		".......oso.......",
		".......oSo.......",
		"......oosoo......",
	] if tall else [
		"....t...t...t....",
		"..r..r.rWr.r..r..",
		".r..oRRHBHRRo..r.",
		"..oo.RBBBBBR.oo..",
		"......oRdRo......",
		".......oso.......",
		".......oSo.......",
		".......oso.......",
		"......oosoo......",
	]
	var pal := {
		".": Color(0, 0, 0, 0),
		"o": Color("#0b1326") if moon_ghost else Color("#1c0712"),
		"t": Color("#e8f7ff") if moon_ghost else Color("#ffdce6"),
		"W": Color("#ffffff") if moon_ghost else Color("#fff0f5"),
		"H": Color("#b5dcff") if moon_ghost else Color("#ff88a2"),
		"B": Color("#70a6e8") if moon_ghost else Color("#ed3458"),
		"R": Color("#4672b5") if moon_ghost else Color("#b51d3c"),
		"r": Color("#7fb2f0") if moon_ghost else Color("#ff5474"),
		"d": Color("#253f6e") if moon_ghost else Color("#661124"),
		"s": Color("#1d364d") if moon_ghost else Color("#1c3d3f"),
		"S": Color("#345f82") if moon_ghost else Color("#2f6360"),
	}
	_tex_cache[key] = _bake(rows, pal)
	return _tex_cache[key]

static func sakura_bough_tex(flip_variant := false) -> ImageTexture:
	var key := "bough_%d" % int(flip_variant)
	if _tex_cache.has(key):
		return _tex_cache[key]
	# 32x18 洞顶斜垂苍劲墨樱花枝（从上檐探入夜空留白区，缀满柔粉与月白樱簇）
	var rows := [
		"ooooo...........................",
		".oBBbo....ppp...................",
		"..oBBbbo.pPPPp..................",
		"...obBBbopPWWPp....ppp..........",
		"....obbBoppPPpbo..pPPPp.........",
		".....obBbo.pp.bBboPPWWPp........",
		"....opPPpo.....obBBPPPpo...ppp..",
		"...opPWWPpo.....obBbppbo..pPPPp.",
		"....opPPpo.......obBBbbo.pPWWWPp",
		".....oppo......pp.obBbbo..pPPPp.",
		"..............pPPp.obbo....ppp..",
		".............pPWWPp.oo......p...",
		"..............pPPp..............",
		"...............pp...............",
	]
	var pal := {
		".": Color(0, 0, 0, 0),
		"o": Color("#090a1a"),
		"b": Color("#3b284a"),
		"B": Color("#6e5382"),
		"p": Color("#c95d86"),
		"P": Color("#ffa8c6"),
		"W": Color("#fff2f7"),
	}
	_tex_cache[key] = _bake(rows, pal)
	return _tex_cache[key]

static func frost_prism_tex() -> ImageTexture:
	if _tex_cache.has("prism"):
		return _tex_cache["prism"]
	var rows := [
		".ooooo.",
		".oCWWCo",
		"..oCWCo",
		"..oCCo.",
		"..oWCo.",
		"...oCo.",
		"...oWo.",
		"...oo..",
	]
	var pal := {".": Color(0, 0, 0, 0), "o": Color("#0b162e"), "C": Color("#5c93c9"), "W": Color("#e3f7ff")}
	_tex_cache["prism"] = _bake(rows, pal)
	return _tex_cache["prism"]

static func petal_tex(snow := false, small := false) -> ImageTexture:
	var key := "pt_%d_%d" % [int(snow), int(small)]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var rows := (["W"] if small else [".W.", "WCW", ".W."]) if snow else ([".p", "PW"] if small else [".pp.", "pPWp", ".oo."])
	var pal := {
		".": Color(0, 0, 0, 0), "o": Color("#361326"),
		"p": Color("#e87a9f"), "P": Color("#ffb8d0"), "W": Color("#eef9ff"), "C": Color("#94ccf2"),
	}
	_tex_cache[key] = _bake(rows, pal)
	return _tex_cache[key]

func _cell(w: int, h: int, raw: PackedInt32Array, x: int, y: int) -> int:
	if x < 0 or x >= w or y < 0 or y >= h:
		return 1
	return raw[y * w + x]

func _hits_rect(pt: Vector2, rects: Array[Rect2], pad: float) -> bool:
	for r in rects:
		if r.grow(pad).has_point(pt):
			return true
	return false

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
	_hero = hero
	_bounds = Rect2(offset, Vector2(float(w) * 16.0, float(h) * 16.0))
	_mirror_y = room.mirror_y_px() if (room != null and room.has_method("mirror_y_px")) else -1.0
	var rid := str(room.level.get("identifier", "")) if (room != null and ("level" in room)) else ""
	# 按房间记忆意境区分「彼岸落樱镜庭」(如 A5_18/A5_06/A5_19/A5_22) 与「寒渊飞雪圣殿」(如 A5_02/A5_03/A5_04/A5_20)
	_snow_mode = rid in ["A5_02", "A5_03", "A5_04", "A5_07", "A5_16", "A5_20", "A5_21"]
	_lilies.clear()
	_boughs.clear()
	_petals.clear()
	_ripples.clear()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded

	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if raw[y * w + x] != 0:
				continue
			var hv := absi(x * 73856093 ^ y * 19349663 ^ (w * 83492791))
			var up := _cell(w, h, raw, x, y - 1)
			var down := _cell(w, h, raw, x, y + 1)
			var left := _cell(w, h, raw, x - 1, y)
			var right := _cell(w, h, raw, x + 1, y)
			var wx := offset.x + float(x) * 16.0
			var wy := offset.y + float(y) * 16.0
			var center := Vector2(wx + 8.0, wy + 8.0)
			if _hits_rect(center, blocked_rects, 12.0) or _hits_rect(center, water_rects, 2.0):
				continue

			var in_mirror := (_mirror_y > 0.0 and center.y > _mirror_y + 2.0)
			# 1. 实界石台生长绯红彼岸花（稀疏留白 ~26% 密度，偶有高低双株相伴）
			if not in_mirror and down == 1 and up == 0 and (hv % 7 in [0, 1]):
				var lx := wx + 5.0 + float(hv % 6)
				_lilies.append({
					"pos": Vector2(lx, wy + 16.0), "ghost": false, "inv": false,
					"tall": (hv % 3 != 0), "lean": 0.0, "vel": 0.0, "phase": float(hv % 628) * 0.01,
				})
				if hv % 14 == 0 and right == 0:
					_lilies.append({
						"pos": Vector2(lx + 9.0, wy + 16.0), "ghost": false, "inv": false,
						"tall": false, "lean": 0.0, "vel": 0.0, "phase": float((hv + 90) % 628) * 0.01,
					})
			# 2. 水月虚界（mirror_y 下方）：倒悬或台面绽放冷月幻白彼岸花（虚实红白对映！）
			elif in_mirror and up == 1 and down == 0 and (hv % 8 in [0, 1]):
				_lilies.append({
					"pos": Vector2(wx + 5.0 + float(hv % 6), wy), "ghost": true, "inv": true,
					"tall": (hv % 2 == 0), "lean": 0.0, "vel": 0.0, "phase": float(hv % 628) * 0.01,
				})
			elif in_mirror and down == 1 and up == 0 and (hv % 9 == 0):
				_lilies.append({
					"pos": Vector2(wx + 6.0 + float(hv % 5), wy + 16.0), "ghost": true, "inv": false,
					"tall": false, "lean": 0.0, "vel": 0.0, "phase": float(hv % 628) * 0.01,
				})

			# 3. 实境上层洞顶斜垂墨枝残樱（落樱庭，每房克制点缀 2~4 枝）或寒渊冰棱（飞雪殿）
			if not in_mirror and up == 1 and down == 0 and _cell(w, h, raw, x, y + 2) == 0:
				if not _snow_mode and _boughs.size() < 4 and ((left == 1 or right == 1) or (hv % 8 == 0)) and _cell(w, h, raw, x + 1, y + 1) == 0:
					var too_near := false
					for eb in _boughs:
						if absf(float(eb.pos.x) - wx) < 72.0:
							too_near = true
							break
					if not too_near:
						var do_flip := (right == 1) or (left != 1 and (hv % 2 == 1))
						_boughs.append({"pos": Vector2(wx + (16.0 if do_flip else 0.0), wy), "flip": do_flip, "prism": false})
				elif _snow_mode and (hv % 6 == 0):
					_boughs.append({"pos": Vector2(wx + 5.0 + float(hv % 6), wy), "flip": false, "prism": true})

	# 4. 22 枚慢速呼吸感落樱 / 寂雪微粒（分层景深，触碰水月镜线化作涟漪）
	var count := 24 if _snow_mode else 20
	for i in count:
		var px := _bounds.position.x + 18.0 + fmod(float(i) * 41.0 + float((i % 5) * 13), maxf(32.0, _bounds.size.x - 36.0))
		var py := _bounds.position.y + 16.0 + fmod(float(i) * 29.0 + float((i % 3) * 17), maxf(32.0, _bounds.size.y - 32.0))
		_petals.append({
			"pos": Vector2(px, py), "small": (i % 3 == 0),
			"spd": (11.0 + float(i % 4) * 3.5) if _snow_mode else (13.0 + float(i % 3) * 4.0),
			"drift": (-8.5 - float(i % 3) * 3.0) if not _snow_mode else (sin(float(i)) * 3.5),
			"phase": float(i) * 1.37,
		})

func disturb(world_pos: Vector2, radius := 46.0, impulse := 64.0) -> void:
	for l in _lilies:
		var d: float = (l.pos as Vector2).distance_to(world_pos)
		if d < radius:
			var dir := signf(float(l.pos.x) - world_pos.x)
			l.vel = float(l.vel) + (dir if dir != 0.0 else 1.0) * (impulse * 0.035) * (1.0 - d / radius)

func _physics_process(dt: float) -> void:
	_time += dt
	var hpos := _hero.position if is_instance_valid(_hero) else Vector2(-9999.0, -9999.0)
	var hvel_x := float(_hero.velocity.x) if (is_instance_valid(_hero) and ("velocity" in _hero)) else 0.0
	for l in _lilies:
		if (l.pos as Vector2).distance_to(hpos) < 16.0 and absf(hvel_x) > 8.0:
			l.vel = float(l.vel) + clampf(hvel_x * 0.018, -2.2, 2.2)
		var target_lean := sin(_time * 1.4 + float(l.phase)) * 0.10
		l.vel = (float(l.vel) + (target_lean - float(l.lean)) * 18.0 * dt) * exp(-5.0 * dt)
		l.lean = clampf(float(l.lean) + float(l.vel) * dt * 8.0, -0.45, 0.45)

	for pt in _petals:
		var prev_y := float(pt.pos.y)
		var sway := sin(_time * (1.6 if _snow_mode else 2.2) + float(pt.phase)) * (5.5 if _snow_mode else 11.0)
		pt.pos.x = float(pt.pos.x) + (float(pt.drift) + sway) * dt
		pt.pos.y = prev_y + float(pt.spd) * dt
		# 镜花水月点睛：花瓣/雪晶触碰 mirror_y 水月镜线瞬间，漾开一圈微光涟漪！
		if _mirror_y > 0.0 and prev_y < _mirror_y and float(pt.pos.y) >= _mirror_y and _ripples.size() < 6:
			_ripples.append({"x": float(pt.pos.x), "life": 0.65, "max_life": 0.65})
		if float(pt.pos.y) > _bounds.end.y - 12.0:
			pt.pos.y = _bounds.position.y + 14.0
		if float(pt.pos.x) < _bounds.position.x + 12.0:
			pt.pos.x = _bounds.end.x - 14.0
		elif float(pt.pos.x) > _bounds.end.x - 12.0:
			pt.pos.x = _bounds.position.x + 14.0

	var r_idx := _ripples.size() - 1
	while r_idx >= 0:
		_ripples[r_idx].life = float(_ripples[r_idx].life) - dt
		if float(_ripples[r_idx].life) <= 0.0:
			_ripples.remove_at(r_idx)
		r_idx -= 1
	queue_redraw()

func _draw() -> void:
	for b in _boughs:
		if bool(b.prism):
			draw_texture(frost_prism_tex(), (b.pos as Vector2).round() - Vector2(3.0, 0.0), Color(0.88, 0.94, 1.0, 0.88))
		else:
			var btex := sakura_bough_tex(bool(b.flip))
			var sx := -1.0 if bool(b.flip) else 1.0
			draw_set_transform((b.pos as Vector2).round(), 0.0, Vector2(sx, 1.0))
			draw_texture(btex, Vector2.ZERO, Color(0.92, 0.88, 0.95, 0.90))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for l in _lilies:
		var ltex := lily_tex(bool(l.ghost), bool(l.tall))
		var sy := -1.0 if bool(l.inv) else 1.0
		var rot := float(l.lean) * sy
		draw_set_transform((l.pos as Vector2).round(), rot, Vector2(1.0, sy))
		var l_col := Color(0.76, 0.86, 1.0, 0.72) if bool(l.ghost) else Color(0.95, 0.88, 0.92, 0.92)
		draw_texture(ltex, Vector2(-8.0, -float(ltex.get_height())), l_col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for pt in _petals:
		var ppos := (pt.pos as Vector2).round()
		var in_mirror := (_mirror_y > 0.0 and ppos.y > _mirror_y)
		var ptex := petal_tex(_snow_mode, bool(pt.small))
		var tint := Color(0.68, 0.80, 1.0, 0.55) if in_mirror else Color(1.0, 1.0, 1.0, 0.86)
		draw_texture(ptex, ppos, tint)

	# mirror_y 镜花水月触水微光波纹（1px 纯像素涟漪线）
	if _mirror_y > 0.0:
		for rp in _ripples:
			var u := 1.0 - float(rp.life) / float(rp.max_life)
			var half_w := roundf(2.0 + u * 9.0)
			var a := (1.0 - u) * 0.65
			var col := Color("#dceeff", a) if _snow_mode else Color("#ffb8cc", a)
			draw_rect(Rect2(roundf(float(rp.x) - half_w), roundf(_mirror_y - 1.0), half_w * 2.0, 1.0), col)
			draw_rect(Rect2(roundf(float(rp.x) - half_w * 0.6), roundf(_mirror_y + 1.0), half_w * 1.2, 1.0), Color("#9cc4ff", a * 0.7))
