extends RefCounted
const GameKeys := preload("res://scripts/gameplay_keys.gd")
## 纯像素键盘键帽绘制与缓存模块（零可见文字控件）。
## 支持 E / J / K / F / R / M / Q / W / A / S / D / ESC / SHIFT / SPACE / UP / DOWN / LEFT / RIGHT / + / - / HOME。

const GLYPHS := {
	"_": ["000", "000", "000", "000", "111"],
	"U": ["1001", "1001", "1001", "1001", "0110"],
	"Y": ["10001", "01010", "00100", "00100", "00100"],
	"Z": ["1111", "0001", "0010", "0100", "1111"],
	"E": ["1111", "1000", "1110", "1000", "1111"],
	"J": ["0011", "0001", "0001", "1001", "0110"],
	"K": ["1001", "1010", "1100", "1010", "1001"],
	"F": ["1111", "1000", "1110", "1000", "1000"],
	"R": ["1110", "1001", "1110", "1010", "1001"],
	"M": ["10001", "11011", "10101", "10001", "10001"],
	"Q": ["0110", "1001", "1001", "1011", "0111"],
	"X": ["10001", "01010", "00100", "01010", "10001"],
	"W": ["10001", "10001", "10101", "11011", "10001"],
	"A": ["0110", "1001", "1111", "1001", "1001"],
	"S": ["0111", "1000", "0110", "0001", "1110"],
	"D": ["1110", "1001", "1001", "1001", "1110"],
	"C": ["0111", "1000", "1000", "1000", "0111"],
	"H": ["1001", "1001", "1111", "1001", "1001"],
	"I": ["111", "010", "010", "010", "111"],
	"O": ["0110", "1001", "1001", "1001", "0110"],
	"P": ["1110", "1001", "1110", "1000", "1000"],
	"T": ["111", "010", "010", "010", "010"],
	"N": ["1001", "1101", "1011", "1001", "1001"],
	"B": ["1110", "1001", "1110", "1001", "1110"],
	"G": ["0111", "1000", "1011", "1001", "0111"],
	"V": ["1001", "1001", "1001", "0110", "0110"],
	"L": ["1000", "1000", "1000", "1000", "1111"],
	"+": ["000", "010", "111", "010", "000"],
	"-": ["000", "000", "111", "000", "000"],
	"UP": ["00100", "01110", "10101", "00100", "00100"],
	"DOWN": ["00100", "00100", "10101", "01110", "00100"],
	"LEFT": ["00100", "01000", "11111", "01000", "00100"],
	"RIGHT": ["00100", "00010", "11111", "00010", "00100"],
	"GEAR": ["10101", "01110", "11011", "01110", "10101"],
	"PLAY": ["1000", "1100", "1110", "1100", "1000"],
	"RESET": ["01110", "10001", "10111", "10000", "01110"],
	"ALTAR": ["01110", "11111", "01010", "01010", "11111"],
	"SPK": ["01000", "11010", "11101", "11010", "01000"],
	"NOTE": ["0011", "0010", "0110", "1110", "0100"],
	"CRT": ["11111", "10001", "10101", "10001", "11111"],
	"HOME": ["00100", "01110", "11111", "10101", "11111"],
	"PWR": ["01010", "10101", "10101", "10001", "01110"],
	"TRASH": ["01110", "11111", "01010", "01010", "01110"],
	"SKIP": ["10010", "11011", "11111", "11011", "10010"],
	"STAR": ["00100", "11111", "01110", "01010", "10001"],
	"0": ["111", "101", "101", "101", "111"],
	"1": ["010", "110", "010", "010", "111"],
	"2": ["111", "001", "111", "100", "111"],
	"3": ["111", "001", "011", "001", "111"],
	"4": ["101", "101", "111", "001", "001"],
	"5": ["111", "100", "111", "001", "111"],
	"6": ["111", "100", "111", "101", "111"],
	"7": ["111", "001", "010", "010", "010"],
	"8": ["111", "101", "111", "101", "111"],
	"9": ["111", "101", "111", "001", "111"],
	"SPACE": ["00000000", "00000000", "10000001", "11111111", "00000000"],
}

static func _glyph_rows(key: String) -> Array:
	if key == "SHIFT_FULL":
		key = GameKeys.hint("SHIFT")
		if key == "SH":
			return _merge_chars(["S", "H", "I", "F", "T"], 1)
		return _glyph_rows("SHIFT")
	if key == "WASD":
		var parts := []
		for code in ["W", "A", "S", "D"]:
			var glyph := GameKeys.hint(code)
			if glyph in ["SH","ALT"]:
				parts.append_array(glyph.split(""))
			else:
				parts.append(glyph)
		return _merge_chars(parts,1)
	if key in ["E", "J", "F", "A", "D", "W", "S", "Q", "M", "SHIFT", "SH", "SPACE", "ALT"]:
		key = GameKeys.hint(key)
	if key == "ALT":
		return _merge_chars(["A", "L", "T"], 1)
	if GLYPHS.has(key):
		return GLYPHS[key]
	if key == "ESC":
		return _merge_chars(["E", "S", "C"], 1)
	if key == "SHIFT":
		return _merge_chars(["S", "H", "I", "F", "T"], 1)
	if key == "SH":
		return _merge_chars(["S", "H"], 1)
	if key == "BGM":
		return _merge_chars(["B", "G", "M"], 1)
	if key == "SFX":
		return _merge_chars(["S", "F", "X"], 1)
	return GLYPHS["E"]

static func _merge_chars(parts: Array, gap: int) -> Array:
	var out := ["", "", "", "", ""]
	for i in parts.size():
		var g: Array = GLYPHS.get(parts[i], GLYPHS["E"])
		for r in 5:
			if i > 0:
				out[r] += "0".repeat(gap)
			out[r] += String(g[r])
	return out

static func keycap_size(key: String, px := 1.0) -> Vector2:
	var rows := _glyph_rows(key)
	var gw := String(rows[0]).length()
	var pad_x := 3 if gw <= 5 else 4
	return Vector2(float(gw + pad_x * 2) * px, 11.0 * px)

static func draw_keycap(canvas: CanvasItem, pos: Vector2, key: String, px := 1.0,
		accent := Color("#7bf4ff"), pressed := false, alpha := 1.0) -> Vector2:
	var rows := _glyph_rows(key)
	var gw := String(rows[0]).length()
	var pad_x := 3 if gw <= 5 else 4
	var w := float(gw + pad_x * 2) * px
	var h := 11.0 * px
	var y_off := px if pressed else 0.0
	var r := Rect2(pos.x, pos.y + y_off, w, h - px)
	var border := Color(accent.r, accent.g, accent.b, 0.92 * alpha)
	var face := Color(0.06, 0.11, 0.21, 0.94 * alpha)
	var bevel := Color(0.02, 0.04, 0.09, 0.96 * alpha)
	var shadow := Color(accent.r * 0.28, accent.g * 0.36, accent.b * 0.45, 0.90 * alpha)
	if not pressed:
		canvas.draw_rect(Rect2(pos.x, pos.y + h - px, w, px), bevel)
		canvas.draw_rect(Rect2(pos.x + px, pos.y + h - 2.0 * px, w - 2.0 * px, px), shadow)
	canvas.draw_rect(r, face)
	canvas.draw_rect(Rect2(r.position.x + px, r.position.y, r.size.x - 2.0 * px, px), border)
	canvas.draw_rect(Rect2(r.position.x + px, r.end.y - px, r.size.x - 2.0 * px, px), border)
	canvas.draw_rect(Rect2(r.position.x, r.position.y + px, px, r.size.y - 2.0 * px), border)
	canvas.draw_rect(Rect2(r.end.x - px, r.position.y + px, px, r.size.y - 2.0 * px), border)
	var ink := Color(1.0, 0.96, 0.80, alpha) if accent == Color("#ffe26d") else Color(0.92, 0.98, 1.0, alpha)
	var gx0 := r.position.x + float(pad_x) * px
	var gy0 := r.position.y + 2.0 * px
	for ry in 5:
		var line := String(rows[ry])
		for rx in line.length():
			if line[rx] == "1":
				canvas.draw_rect(Rect2(gx0 + float(rx) * px, gy0 + float(ry) * px, px, px), ink)
	return Vector2(w, h)

static func draw_glyph(canvas: CanvasItem, pos: Vector2, key: String, px := 1.0,
		color := Color("#e8f4ff")) -> float:
	var rows := _glyph_rows(key)
	var gw := String(rows[0]).length()
	for ry in 5:
		var line := String(rows[ry])
		for rx in line.length():
			if line[rx] == "1":
				canvas.draw_rect(Rect2(pos.x + float(rx) * px, pos.y + float(ry) * px, px, px), color)
	return float(gw) * px

static func make_keycap_texture(key: String, accent := Color("#ffe26d")) -> ImageTexture:
	var rows := _glyph_rows(key)
	var gw := String(rows[0]).length()
	var pad_x := 3 if gw <= 5 else 4
	var w := gw + pad_x * 2
	var h := 11
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var bg := Color("#0e182d")
	var rim := accent
	var bot := Color("#040710")
	var ink := Color("#fff5c2")
	for y in range(1, h - 2):
		for x in range(1, w - 1):
			img.set_pixel(x, y, bg)
	for x in range(1, w - 1):
		img.set_pixel(x, 0, rim)
		img.set_pixel(x, h - 2, rim)
		img.set_pixel(x, h - 1, bot)
	for y in range(1, h - 2):
		img.set_pixel(0, y, rim)
		img.set_pixel(w - 1, y, rim)
	for ry in 5:
		var line := String(rows[ry])
		for rx in line.length():
			if line[rx] == "1":
				img.set_pixel(pad_x + rx, 2 + ry, ink)
	return ImageTexture.create_from_image(img)
