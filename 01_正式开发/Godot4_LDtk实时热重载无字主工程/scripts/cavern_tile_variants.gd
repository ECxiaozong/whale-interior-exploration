extends RefCounted
## 多材质前景（有机粗骨岩 / 古神白石砖 / 沉船木铁梁 / 异质单向台）与动物井式中景后壁、45° 洞角修饰图层辅助器。

const SHEET := preload("res://assets/environment/tilesets/cavern_arch_midground_sheet.png")
const ACT_SHEETS := {
	1: preload("res://assets/environment/tilesets/cavern_arch_act1_sheet.png"),
	2: preload("res://assets/environment/tilesets/cavern_arch_act2_sheet.png"),
	3: preload("res://assets/environment/tilesets/cavern_arch_act3_sheet.png"),
	4: preload("res://assets/environment/tilesets/cavern_arch_act4_sheet.png"),
}
const OFFSETS := [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]
const ORG_INNER := [Vector2i(1, 1), Vector2i(7, 4), Vector2i(8, 4), Vector2i(9, 4)]
const TMP_INNER := [Vector2i(11, 1), Vector2i(17, 4), Vector2i(18, 4), Vector2i(19, 4)]

static var _tileset: TileSet = null
static var _act_tilesets: Dictionary = {}
static var _sheet_img: Image = null
static var _org_masks: Dictionary = {}
static var _tmp_masks: Dictionary = {}
static var _strip_cache: Dictionary = {}

static func canonical(mask: int) -> int:
	for k in [1, 3, 5, 7]:
		if (mask & (1 << (k - 1))) == 0 or (mask & (1 << ((k + 1) % 8))) == 0:
			mask &= ~(1 << k)
	return mask

static func ensure_indexed() -> TileSet:
	if _tileset != null:
		return _tileset
	_sheet_img = SHEET.get_image()
	var ts := TileSet.new()
	ts.tile_size = Vector2i(16, 16)
	var src := TileSetAtlasSource.new()
	src.texture = SHEET
	src.texture_region_size = Vector2i(16, 16)
	for y in maxi(10, _sheet_img.get_height() / 16):
		for x in 20:
			src.create_tile(Vector2i(x, y))
	ts.add_source(src, 0)

	var places: Array[Vector2i] = []
	for y in 3:
		for x in 3:
			places.append(Vector2i(x, y))
	for y in 5:
		for x in 10:
			var pt := Vector2i(x, y)
			if not places.has(pt):
				places.append(pt)

	var nine: Array[int] = []
	for y in 3:
		for x in 3:
			var m := 0
			for k in 8:
				var nx: int = x + OFFSETS[k].x
				var ny: int = y + OFFSETS[k].y
				if nx >= 0 and nx < 3 and ny >= 0 and ny < 3:
					m |= 1 << k
			nine.append(canonical(m))

	var seen := {}
	for m in nine:
		seen[m] = true
	seen[0] = true
	var rest: Array[int] = []
	for raw_m in 256:
		var cm := canonical(raw_m)
		if not seen.has(cm):
			seen[cm] = true
			rest.append(cm)
	rest.sort()

	var shapes: Array[int] = []
	shapes.append_array(nine)
	shapes.append(0)
	shapes.append_array(rest)
	for i in shapes.size():
		var mask_val: int = shapes[i]
		var p0: Vector2i = places[i]
		_org_masks[mask_val] = p0
		_tmp_masks[mask_val] = Vector2i(p0.x + 10, p0.y)

	_tileset = ts
	return _tileset

static func tileset_for_act(act: int) -> TileSet:
	var base := ensure_indexed()
	if not ACT_SHEETS.has(act):
		return base
	if _act_tilesets.has(act):
		return _act_tilesets[act]
	var tex: Texture2D = ACT_SHEETS[act]
	var img := tex.get_image()
	var ts := TileSet.new()
	ts.tile_size = Vector2i(16, 16)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(16, 16)
	for y in maxi(10, img.get_height() / 16):
		for x in 20:
			src.create_tile(Vector2i(x, y))
	ts.add_source(src, 0)
	_act_tilesets[act] = ts
	return ts

static func style_of(arch_id: int) -> int:
	if arch_id <= 0:
		return 0
	var tid := arch_id - 1
	var gx := tid % 20
	var gy := (tid / 20) % 10
	if gy < 5 and gx < 10:
		return 1 # 有机粗骨岩 / 第五幕墨玉冥岩
	if gy < 5 and gx >= 10:
		return 2 # 古神白石砖 / 第五幕水月青白玉砖
	if gy == 5 and gx < 10:
		return 3 # 沉船木铁实梁 / 第五幕朱砂古亭梁与门楣
	if gy == 6 and gx < 10:
		return 10 # 异质单向台
	return 20

static func flip_alt(flip_bits: int) -> int:
	var alt := 0
	if (flip_bits & 4) != 0:
		alt |= TileSetAtlasSource.TRANSFORM_FLIP_H
	if (flip_bits & 2) != 0:
		alt |= TileSetAtlasSource.TRANSFORM_FLIP_V
	if (flip_bits & 1) != 0:
		alt |= TileSetAtlasSource.TRANSFORM_TRANSPOSE
	return alt

static func terrain_arch_coord(grid: PackedInt32Array, arch_csv: PackedInt32Array, width: int, cell: Vector2i, arch_id: int) -> Vector2i:
	ensure_indexed()
	var tid := arch_id - 1
	var gx := tid % 20
	var gy := tid / 20
	var band_off := Vector2i(0, (gy / 10) * 10)
	var ly := gy % 10
	var st := style_of(arch_id)
	if st not in [1, 2]:
		return Vector2i(gx, gy)
	var height := int(ceil(float(grid.size()) / float(maxi(1, width))))
	var mask := 0
	for k in 8:
		var near: Vector2i = cell + OFFSETS[k]
		if near.x < 0 or near.x >= width or near.y < 0 or near.y >= height:
			mask |= 1 << k
			continue
		var idx := near.y * width + near.x
		if idx >= 0 and idx < grid.size():
			if st == 1:
				if grid[idx] in [1, 2, 7]:
					mask |= 1 << k
			else:
				if idx < arch_csv.size() and style_of(arch_csv[idx]) == 2:
					mask |= 1 << k
	mask = canonical(mask)
	if st == 1:
		if mask == 255:
			var h := ((cell.x * 73) ^ (cell.y * 151)) & 3
			return ORG_INNER[h] + band_off
		return _org_masks.get(mask, Vector2i(1, 1)) + band_off
	if mask == 255:
		if ly == 4 and gx >= 17:
			return Vector2i(gx, gy)
		var th := posmod(cell.x * 37 + cell.y * 91, 7)
		return (TMP_INNER[th - 3] if th >= 4 else TMP_INNER[0]) + band_off
	return _tmp_masks.get(mask, Vector2i(11, 1)) + band_off

static func populate_visual_layer(layer: TileMapLayer, arch_csv: PackedInt32Array, flip_csv: PackedInt32Array, width: int) -> void:
	layer.tile_set = ensure_indexed()
	layer.clear()
	for i in arch_csv.size():
		var aid := arch_csv[i]
		if aid <= 0:
			continue
		var tid := aid - 1
		var fbits := flip_csv[i] if i < flip_csv.size() else 0
		var at := Vector2i(i % width, floori(float(i) / float(maxi(1, width))))
		layer.set_cell(at, 0, Vector2i(tid % 20, tid / 20), flip_alt(fbits))

static func plank_strip_texture(arch_csv: PackedInt32Array, start_idx: int, w: int, fallback: ImageTexture) -> ImageTexture:
	ensure_indexed()
	var sig := PackedInt32Array()
	for dx in w:
		sig.append(arch_csv[start_idx + dx] if start_idx + dx < arch_csv.size() else 0)
	if _strip_cache.has(sig):
		return _strip_cache[sig]
	var out := Image.create(w * 16, 16, false, Image.FORMAT_RGBA8)
	out.fill(Color.TRANSPARENT)
	var fb_img := fallback.get_image() if fallback != null else null
	for dx in w:
		var aid := sig[dx]
		if aid > 0:
			var tid := aid - 1
			out.blit_rect(_sheet_img, Rect2i((tid % 20) * 16, (tid / 20) * 16, 16, 16), Vector2i(dx * 16, 0))
		elif fb_img != null:
			out.blit_rect(fb_img, Rect2i(0, 0, 16, 16), Vector2i(dx * 16, 0))
	if _strip_cache.size() >= 64:
		_strip_cache.clear()
	var tex := ImageTexture.create_from_image(out)
	_strip_cache[sig] = tex
	return tex
