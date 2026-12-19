extends Node2D
const TILESET := preload("res://assets/environment/tilesets/wall_2x2_tileset.tres")
const ACT_WALL_SHEETS := {
	1: preload("res://assets/environment/tilesets/wall_2x2_act1_sheet.png"),
	2: preload("res://assets/environment/tilesets/wall_2x2_act2_sheet.png"),
	3: preload("res://assets/environment/tilesets/wall_2x2_act3_sheet.png"),
	4: preload("res://assets/environment/tilesets/wall_2x2_act4_sheet.png"),
}
static var _act_wall_tilesets: Dictionary = {}
static var _midground_struct_shader: Shader = null
static var _midground_struct_mat: ShaderMaterial = null
const MIDGROUND_STRUCT_ONLY_CODE := """
shader_type canvas_item;
void fragment() {
	vec2 cell = floor(UV * vec2(20.0, 20.0));
	bool keep_prop = (cell.y >= 7.5 && cell.y < 8.5 && cell.x >= 5.5 && cell.x < 8.5);
	COLOR = keep_prop ? COLOR : vec4(0.0);
}
"""
const PATTERN := preload("res://assets/shaders/colorblind_pattern_overlay.gdshader")
const FX := preload("res://scripts/pixel_fx.gd")
const ArchLayer := preload("res://scripts/cavern_tile_variants.gd")
const Act5DualArchFX := preload("res://scripts/act5_dual_arch_fx.gd")
const GROUPS := ["","hard_bone","brittle_rock","soft_flesh","mucus","one_way","exit_teeth","hard_smooth_wall","one_way"]
const MATERIALS := ["","hard_rough","hard_smooth","soft_rough","soft_smooth","hard_rough","hard_rough","hard_smooth","hard_rough"]
const OFFSETS := [Vector2i.UP,Vector2i(1,-1),Vector2i.RIGHT,Vector2i(1,1),
	Vector2i.DOWN,Vector2i(-1,1),Vector2i.LEFT,Vector2i(-1,-1)]
const BITS := [TileSet.CELL_NEIGHBOR_TOP_SIDE,TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_RIGHT_SIDE,TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_BOTTOM_SIDE,TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER,
	TileSet.CELL_NEIGHBOR_LEFT_SIDE,TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER]
const PANEL := [0,0,0,1,3,0,0,2,0]
# The same atlas cells back the two Tiled plank stamps.
const UPPER_PLANK_ATLAS := Vector2i(7, 4)
const LOWER_PLANK_ATLAS := Vector2i(18, 9)
const ACT_BONE_PALETTES := {
	2: [Color("#081612"), Color("#183a2c"), Color("#346b50"), Color("#84c792")],
	3: [Color("#09141d"), Color("#203c4d"), Color("#497288"), Color("#9cc5d8")],
	4: [Color("#170912"), Color("#44182a"), Color("#7a2c48"), Color("#c86b88")],
	5: [Color("#0c091c"), Color("#271d52"), Color("#4b3b8c"), Color("#9a8ce0")],
	6: [Color("#15100a"), Color("#3e2f1e"), Color("#735837"), Color("#c8a56e")],
}
const BONE_PALETTE_CODE := """
shader_type canvas_item;

uniform vec4 seam : source_color;
uniform vec4 brick_dark : source_color;
uniform vec4 brick_light : source_color;
uniform vec4 rim : source_color;
uniform bool pearl_inlay = false;
uniform bool direct_act_art = false;
varying vec4 canvas_tint;

void vertex() {
	canvas_tint = COLOR;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	if (direct_act_art && !pearl_inlay && float(textureSize(TEXTURE, 0).x) >= 300.0) {
		COLOR = texel * canvas_tint;
	} else {
		float luma = dot(texel.rgb, vec3(0.2126, 0.7152, 0.0722));

		// 蓝在绿之上的比例区分骨砖和翡翠黏液，绿低于红的像素保留软肉原色。
		float blue_chroma = texel.b - texel.r;
		float blue_over_green = texel.b - texel.g;
		float cool_bone = smoothstep(0.22, 0.36, blue_over_green / max(blue_chroma, 0.001));
		// 低色度的亮青骨檐与骨台高光也随幕换色。
		float pale_rim = smoothstep(0.45, 0.72, luma) * step(0.0, blue_over_green);
		float mask = smoothstep(0.012, 0.045, blue_chroma)
			* smoothstep(-0.01, 0.0, texel.g - texel.r) * max(cool_bone, pale_rim);

		// 明度锚点对齐源图集的深缝、深砖、亮砖和高光。
		vec3 bone = mix(seam.rgb, brick_dark.rgb, smoothstep(0.04, 0.12, luma));
		bone = mix(bone, brick_light.rgb, smoothstep(0.12, 0.30, luma));
		bone = mix(bone, rim.rgb, smoothstep(0.30, 0.90, luma));
		vec3 base = mix(texel.rgb, bone, mask);
		// 四面板图集下半部为光滑硬壁和黏液。保留原图的釉面斜纹和湿润颗粒。
		if (pearl_inlay && UV.y >= 0.5) {
			bool enamel = UV.x < 0.5;
			// 从图集取格内像素，扣掉 Godot 给每块瓦片加的防渗色留边。
			vec2 stride = round(1.0 / (TEXTURE_PIXEL_SIZE * vec2(20.0, 10.0)));
			vec2 px = mod(floor(UV / TEXTURE_PIXEL_SIZE), stride) - (stride - 16.0) * 0.5;
			vec3 dark = enamel ? vec3(0.86, 0.83, 0.76) : vec3(0.05, 0.39, 0.50);
			vec3 light = enamel ? vec3(1.35, 1.23, 1.04) : vec3(0.32, 0.96, 1.05);
			base = mix(dark, light, smoothstep(0.04, 0.44, luma));
			if (luma > 0.50) base = mix(base, vec3(1.24, 1.42, 1.48), 0.36);
			// 浅色顶面、侧面倒角、深色底缝。台面与相邻砖仍逐格分开。
			if (px.y < 2.0 || px.x < 1.0) base = light;
			if (px.y < 1.0) base *= 1.25;
			if (px.y >= 13.0 || px.x >= 14.0) base *= 0.69;
			if (px.y >= 15.0 || px.x >= 15.0) base = dark * 0.36;
		}
		COLOR = vec4(base, texel.a) * canvas_tint;
	}
}
"""
const UPPER_SHEET := preload("res://assets/environment/act5_temple/act5_upper_materials.png")
const LOWER_SHEET := preload("res://assets/environment/act5_temple/act5_lower_materials.png")
const UPPER_DEEP_SHEET := preload("res://assets/environment/act5_temple/act5_upper_deep_rock.png")
const LOWER_DEEP_SHEET := preload("res://assets/environment/act5_temple/act5_lower_deep_rock.png")
const UPPER_PLANK_SHEET := preload("res://assets/environment/act5_temple/act5_upper_platform.png")
const LOWER_PLANK_SHEET := preload("res://assets/environment/act5_temple/act5_lower_platform.png")
const ACT5_TEMPLE_CELL_CODE := """
shader_type canvas_item;
uniform sampler2D terrain_cells : filter_nearest, repeat_disable;
uniform sampler2D upper_sheet : filter_nearest, repeat_enable;
uniform sampler2D lower_sheet : filter_nearest, repeat_enable;
uniform sampler2D upper_deep_sheet : filter_nearest, repeat_enable;
uniform sampler2D lower_deep_sheet : filter_nearest, repeat_enable;
uniform vec2 cell_origin;
uniform float mirror_px;
varying vec2 world_pixel;

void vertex() {
	world_pixel = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy - cell_origin;
}

float kind_at(vec2 cell) {
	vec2 dims = vec2(textureSize(terrain_cells, 0));
	if (any(lessThan(cell, vec2(0.0))) || any(greaterThanEqual(cell, dims))) {
		return 1.0;
	}
	return round(texelFetch(terrain_cells, ivec2(cell), 0).r * 255.0);
}

bool is_solid(float k) {
	return k == 1.0 || k == 2.0 || k == 3.0 || k == 4.0 || k == 6.0 || k == 7.0;
}

float px_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 px = floor(world_pixel);
	vec2 cell = floor(px / 16.0);
	vec2 p = mod(px, 16.0);
	float k = kind_at(cell);
	if (!is_solid(k)) {
		COLOR = vec4(0.0);
	} else {
		bool upper = px.y < mirror_px;
		float slot = (k == 3.0) ? 1.0 : ((k == 7.0) ? 2.0 : ((k == 4.0) ? 3.0 : 0.0));
		bool air_up = !is_solid(kind_at(cell + vec2(0.0, -1.0)));
		bool air_dn = !is_solid(kind_at(cell + vec2(0.0, 1.0)));
		bool air_lt = !is_solid(kind_at(cell + vec2(-1.0, 0.0)));
		bool air_rt = !is_solid(kind_at(cell + vec2(1.0, 0.0)));
		bool air_tl = !is_solid(kind_at(cell + vec2(-1.0, -1.0)));
		bool air_tr = !is_solid(kind_at(cell + vec2(1.0, -1.0)));
		bool air_bl = !is_solid(kind_at(cell + vec2(-1.0, 1.0)));
		bool air_br = !is_solid(kind_at(cell + vec2(1.0, 1.0)));
		bool is_deep_brick = (slot == 0.0) && !air_up && !air_dn && !air_lt && !air_rt && !air_tl && !air_tr && !air_bl && !air_br;

		vec3 rgb;
		if (is_deep_brick) {
			vec2 duv = vec2((mod(px.x, 128.0) + 0.5) / 128.0, (mod(px.y, 64.0) + 0.5) / 64.0);
			rgb = upper ? texture(upper_deep_sheet, duv).rgb : texture(lower_deep_sheet, duv).rgb;
		} else {
			vec2 suv = vec2((slot * 128.0 + mod(px.x, 128.0) + 0.5) / 512.0, (mod(px.y, 64.0) + 0.5) / 64.0);
			rgb = upper ? texture(upper_sheet, suv).rgb : texture(lower_sheet, suv).rgb;
		}

		// 复用地形采样计算距开放空间的距离。两格以内完成过渡，薄台从两侧受光。
		float min_d2 = 32.0 * 32.0;
		for (int dy = -2; dy <= 2; dy++) {
			for (int dx = -2; dx <= 2; dx++) {
				vec2 nc = cell + vec2(float(dx), float(dy));
				if (!is_solid(kind_at(nc))) {
					vec2 cmin = nc * 16.0;
					vec2 diff = (px + vec2(0.5)) - clamp(px + vec2(0.5), cmin, cmin + vec2(16.0));
					min_d2 = min(min_d2, dot(diff, diff));
				}
			}
		}

		if (k == 3.0 && !upper) {
			rgb *= 0.92 + 0.08 * sin(TIME * 1.8 + cell.x * 0.7 + cell.y * 0.4);
		} else if (k == 4.0) {
			vec3 slime = upper ? vec3(0.62, 0.92, 0.82) : vec3(0.55, 0.85, 0.55);
			rgb = mix(rgb, slime, 0.35) + step(0.92, fract((px.x + px.y) * 0.06 - TIME * 0.25)) * vec3(0.18);
		} else if (k == 2.0) {
			float split = abs(p.x - (13.0 - floor(p.y * 0.75) + mod(cell.x, 3.0)));
			if (split < 1.0 || (p.y > 6.0 && p.y < 12.0 && p.x == p.y + 1.0)) {
				rgb = upper ? vec3(0.388, 0.427, 0.702) : vec3(0.035, 0.008, 0.016);
			}
		}

		bool walk_open = upper ? air_up : air_dn;
		bool back_open = upper ? air_dn : air_up;
		float wrow = upper ? p.y : (15.0 - p.y);
		if (slot == 0.0) {
			vec3 out_col = upper ? vec3(0.388, 0.427, 0.702) : vec3(0.035, 0.008, 0.016);
			vec3 hi_col = upper ? vec3(0.984, 0.988, 1.0) : vec3(0.361, 0.239, 0.275);
			vec3 gold_col = vec3(0.910, 0.839, 0.643);
			vec3 blood_col = vec3(0.678, 0.090, 0.149);
			if (air_lt) {
				if (p.x == 0.0) { rgb = out_col; }
				else if (p.x == 1.0) { rgb = mix(rgb, hi_col, 0.55); }
			}
			if (air_rt) {
				if (p.x == 15.0) { rgb = out_col; }
			}
			if (air_up) {
				if (p.y == 0.0) { rgb = out_col; }
				else if (p.y == 1.0) {
					rgb = (upper && mod(px.x, 8.0) >= 3.0 && mod(px.x, 8.0) < 5.0) ? gold_col : hi_col;
				}
			}
			if (air_dn) {
				if (p.y == 15.0) { rgb = out_col; }
				else if (!upper && p.y == 14.0 && mod(px.x, 7.0) < 2.0) { rgb = blood_col; }
			}
			if (!is_deep_brick) {
				if (!air_lt && !air_up && air_tl && p.x < 2.0 && p.y < 2.0) { rgb = out_col; }
				if (!air_rt && !air_up && air_tr && p.x > 13.0 && p.y < 2.0) { rgb = out_col; }
				if (!air_lt && !air_dn && air_bl && p.x < 2.0 && p.y > 13.0) { rgb = out_col; }
				if (!air_rt && !air_dn && air_br && p.x > 13.0 && p.y > 13.0) { rgb = out_col; }
			}
		} else {
			vec3 walk_hi = (k == 3.0) ? (upper ? vec3(1.0, 0.89, 0.925) : vec3(1.0, 0.541, 0.596)) : (upper ? vec3(1.0, 0.97, 0.91) : vec3(0.88, 0.36, 0.42));
			vec3 walk_face = (k == 3.0) ? (upper ? vec3(0.949, 0.655, 0.753) : vec3(0.761, 0.227, 0.322)) : (upper ? vec3(0.91, 0.85, 0.76) : vec3(0.62, 0.14, 0.24));
			vec3 walk_line = (k == 3.0) ? (upper ? vec3(0.541, 0.290, 0.361) : vec3(0.227, 0.031, 0.082)) : (upper ? vec3(0.43, 0.37, 0.31) : vec3(0.16, 0.03, 0.07));
			vec3 back_out = upper ? vec3(0.30, 0.25, 0.22) : vec3(0.09, 0.02, 0.04);
			vec3 back_sof = upper ? vec3(0.55, 0.48, 0.42) : vec3(0.20, 0.04, 0.09);
			if (air_lt) {
				if (p.x == 0.0) { rgb = back_out; }
				else if (p.x == 1.0) { rgb = mix(rgb, walk_hi, 0.45); }
			}
			if (air_rt) {
				if (p.x == 15.0) { rgb = back_out; }
				else if (p.x == 14.0) { rgb = mix(rgb, back_out, 0.45); }
			}
			if (back_open) {
				if (wrow == 15.0) { rgb = back_out; }
				else if (wrow == 14.0) { rgb = back_sof; }
			}
			if (walk_open) {
				if (wrow == 0.0) { rgb = walk_hi; }
				else if (wrow == 1.0 || wrow == 2.0) { rgb = walk_face; }
				else if (wrow == 3.0) { rgb = walk_line; }
			}
		}
		// 白石只在受光面露出原色。按相邻空气格塑造明暗，走面留一线高光。
		if (upper) {
			float top = walk_open ? 1.0 - smoothstep(1.0, 16.0, wrow) : 0.0;
			float side = max(air_lt ? 1.0 - smoothstep(0.0, 13.0, p.x) : 0.0,
				air_rt ? 0.65 * smoothstep(2.0, 15.0, p.x) : 0.0);
			float bounce = back_open ? 0.38 * smoothstep(5.0, 15.0, wrow) : 0.0;
			float exposure = max(top, max(side * 0.58, bounce));
			vec3 shade = mix(vec3(0.32, 0.36, 0.51), vec3(1.0, 0.98, 1.0), exposure);
			rgb *= shade;
			if (k == 1.0) {
				float gild = max(top * top, 0.38 * side);
				rgb += vec3(0.20, 0.12, 0.025) * gild;
			}
		}
		// 深处只留蓝紫与酒红的微弱色差。保留脆岩裂缝、单向台和镜面边缘。
		if (k != 2.0) {
			float dist = sqrt(min_d2) + (px_hash(px) - 0.5) * 1.5;
			float shade = smoothstep(4.0, 27.0, dist);
			vec3 core = upper ? vec3(0.016, 0.020, 0.058) : vec3(0.047, 0.008, 0.022);
			rgb = mix(rgb, core, shade * 0.975);
		}
		COLOR = vec4(clamp(rgb, 0.0, 1.0), 1.0);
	}
}
"""
static var _act5_plank_cache := {}
static var _temple_shader: Shader
static var atlas_masks := {}
static var _bone_palette_shader: Shader
static var _core_textures := {}
static var _brittle_tex: Array[ImageTexture] = []
static var _smooth_tex: ImageTexture = null
static var _oneway_tex: ImageTexture = null
static var _oneway_low_tex: ImageTexture = null
static var _open_ribs: ImageTexture = null

## 上方骨架能站立，下面的交替块才负责遮光。骨片间留出贯穿整张贴图的空隙。
static func bone_palette_material(act: int) -> ShaderMaterial:
	if not ACT_BONE_PALETTES.has(act):
		return null
	if _bone_palette_shader == null:
		_bone_palette_shader = Shader.new()
		_bone_palette_shader.code = BONE_PALETTE_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _bone_palette_shader
	var palette: Array = ACT_BONE_PALETTES[act]
	mat.set_shader_parameter("seam", palette[0])
	mat.set_shader_parameter("brick_dark", palette[1])
	mat.set_shader_parameter("brick_light", palette[2])
	mat.set_shader_parameter("rim", palette[3])
	return mat

static func open_rib_texture() -> ImageTexture:
	if _open_ribs == null:
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color.TRANSPARENT)
		for x in [1, 9]:
			img.fill_rect(Rect2i(x, 0, 5, 1), Color("#8dc1d6"))
			img.fill_rect(Rect2i(x + 1, 0, 3, 1), Color("#c4e9e7"))
			img.fill_rect(Rect2i(x, 1, 5, 1), Color("#5486aa"))
			img.fill_rect(Rect2i(x + 1, 2, 3, 1), Color("#36537c"))
			img.set_pixel(x + 2, 3, Color("#283d60"))
		_open_ribs = ImageTexture.create_from_image(img)
	return _open_ribs

## 只替换与遮板上沿完整贴合的单向台。位置由 Tiled 决定，碰撞体保持连续。
func reveal_sight_grates(blocks: Array) -> void:
	for body in get_children():
		if not body.is_in_group("one_way"):
			continue
		var plank := body.get_node("OneWayPlank") as Sprite2D
		if plank.texture != one_way_plank_texture():
			continue
		var bounds: Rect2 = body.get_meta("bounds")
		for block in blocks:
			var size: Vector2 = block.get_meta("size")
			var top := Vector2(block.position) - size * 0.5
			if size.x > size.y and size.x == bounds.size.x and top == Vector2(bounds.position.x, bounds.end.y):
				plank.texture = open_rib_texture()
				break

static func one_way_plank_texture(bottom := false) -> ImageTexture:
	if bottom and _oneway_low_tex != null:
		return _oneway_low_tex
	if not bottom and _oneway_tex != null:
		return _oneway_tex
	var atlas := TILESET.get_source(0) as TileSetAtlasSource
	var cell := LOWER_PLANK_ATLAS if bottom else UPPER_PLANK_ATLAS
	# Keep a standalone 16px texture so a long platform repeats only this cell.
	var image := atlas.texture.get_image().get_region(Rect2i(cell * 16, Vector2i(16, 16)))
	var tex := ImageTexture.create_from_image(image)
	if bottom:
		_oneway_low_tex = tex
	else:
		_oneway_tex = tex
	return tex

static func act5_plank_strip_texture(tiles_w: int, lower_realm: bool, low_align: bool) -> ImageTexture:
	var w := maxi(1, tiles_w)
	var key := [w, lower_realm, low_align]
	if _act5_plank_cache.has(key):
		return _act5_plank_cache[key]
	var src_tex: Texture2D = LOWER_PLANK_SHEET if lower_realm else UPPER_PLANK_SHEET
	var src := src_tex.get_image()
	var img := Image.create(w * 16, 16, false, Image.FORMAT_RGBA8)
	var dy := 6 if low_align else 0
	var copy_h := 16 - dy
	if w == 1:
		img.blit_rect(src, Rect2i(0, 0, 8, copy_h), Vector2i(0, dy))
		img.blit_rect(src, Rect2i(40, 0, 8, copy_h), Vector2i(8, dy))
	else:
		img.blit_rect(src, Rect2i(0, 0, 16, copy_h), Vector2i(0, dy))
		for i in range(1, w - 1):
			img.blit_rect(src, Rect2i(16, 0, 16, copy_h), Vector2i(i * 16, dy))
		img.blit_rect(src, Rect2i(32, 0, 16, copy_h), Vector2i((w - 1) * 16, dy))
	var out := ImageTexture.create_from_image(img)
	_act5_plank_cache[key] = out
	return out

static func brittle_overlay_texture(variant := 0) -> ImageTexture:
	if _brittle_tex.is_empty():
		# 「在明显之中又有那么不明显」的隐蔽裂纹骨墙：
		# 同色系深海蓝灰骨裂，无刺眼黄闪电；扫视融于骨壁，细看或近光立刻露出断裂细缝与碎屑缺口。
		var crack := Color("#02040b")
		var deep := Color(0.05, 0.10, 0.20, 0.90)
		var rim := Color(0.62, 0.86, 1.0, 0.72)
		var fleck := Color(0.82, 0.96, 1.0, 0.64)
		var variants := [
			[
				"................",
				"......cd........",
				".....cr.........",
				".....c..........",
				"....cf..........",
				"....cd..........",
				".....c..........",
				"......cr........",
				".......c...d....",
				".......cd.c.....",
				"........ccr.....",
				".........c......",
				"........cr......",
				"........d.......",
				"................",
				"................"
			],
			[
				"................",
				"..........d.....",
				".........cr.....",
				"........cd......",
				"........c.......",
				".......cf.......",
				"......cd.c......",
				".....cr..d......",
				".....c..........",
				"......d.........",
				".......c........",
				".......cr.......",
				"........cd......",
				".........c......",
				"................",
				"................"
			],
			[
				"................",
				"....d...........",
				"....cr..........",
				".....c..........",
				".....cd.........",
				"......cf........",
				"......c..d......",
				".......ccr......",
				"........c.......",
				".......cr.......",
				"......cd........",
				"......c.........",
				".....cr.........",
				".....d..........",
				"................",
				"................"
			],
			[
				"................",
				"........d.......",
				".......cr.......",
				".......c........",
				"......cf........",
				".....cd.........",
				".....c...d......",
				"......ccc.......",
				".........cr.....",
				".........c......",
				"........cd......",
				".......cr.......",
				".......c........",
				"......d.........",
				"................",
				"................"
			]
		]
		for rows in variants:
			var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
			# 轻微凹陷暗调（仅 16% 暗沉，不突兀但比周围完整骨砖略显风化）
			img.fill(Color(0.02, 0.05, 0.12, 0.16))
			for y in 16:
				var row: String = rows[y]
				for x in 16:
					var ch := row[x]
					if ch == "c":
						img.set_pixel(x, y, crack)
					elif ch == "d":
						img.set_pixel(x, y, deep)
					elif ch == "r":
						img.set_pixel(x, y, rim)
					elif ch == "f":
						img.set_pixel(x, y, fleck)
			_brittle_tex.append(ImageTexture.create_from_image(img))
	return _brittle_tex[posmod(variant, _brittle_tex.size())]

static func smooth_enamel_texture() -> ImageTexture:
	if _smooth_tex != null:
		return _smooth_tex
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	# 冰青瓷釉冷调，零裂纹 + 斜向高光釉条，一眼识别为不碎光滑硬壁。
	img.fill(Color(0.30, 0.82, 0.95, 0.16))
	var rim := Color(0.07, 0.17, 0.24, 0.42)
	var sheen := Color(0.88, 0.99, 1.0, 0.46)
	var soft := Color(0.68, 0.94, 1.0, 0.26)
	for i in 16:
		img.set_pixel(i, 0, rim)
		img.set_pixel(i, 15, rim)
		img.set_pixel(0, i, rim)
		img.set_pixel(15, i, rim)
	var rows := [
		"................",
		"................",
		"...ss...........",
		"..ssg...........",
		".ssg............",
		".sg.............",
		"................",
		".......sg.......",
		"......ssg.......",
		".....ssg........",
		"....ssg.........",
		"............sg..",
		"...........ssg..",
		"..........ssg...",
		"................",
		"................"
	]
	for y in 16:
		var row: String = rows[y]
		for x in 16:
			if row[x] == "s":
				img.set_pixel(x, y, sheen)
			elif row[x] == "g":
				img.set_pixel(x, y, soft)
	_smooth_tex = ImageTexture.create_from_image(img)
	return _smooth_tex

static func index_tiles() -> void:
	if not atlas_masks.is_empty():
		return
	var atlas := TILESET.get_source(0) as TileSetAtlasSource
	for i in atlas.get_tiles_count():
		var coord := atlas.get_tile_id(i)
		# 47-tile 面板右下角 (7..9, 4) 留给兼容图块，严禁覆盖 (1,1) 实心内砖！
		if (coord.x % 10) >= 7 and (coord.y % 5) == 4:
			continue
		var data := atlas.get_tile_data(coord,0)
		var mask := 0
		for k in 8:
			if data.get_terrain_peering_bit(BITS[k]) >= 0:
				mask |= 1 << k
		var panel := int(coord.x >= 10) + 2*int(coord.y >= 5)
		var key := panel * 256 + mask
		if not atlas_masks.has(key):
			atlas_masks[key] = coord

static func wall_tile(grid: PackedInt32Array, width: int, cell: Vector2i, kind: int) -> Vector2i:
	var mask := 0
	var height := int(ceil(float(grid.size()) / float(maxi(1, width))))
	for k in 8:
		var near: Vector2i = cell + OFFSETS[k]
		if near.x < 0 or near.x >= width or near.y < 0 or near.y >= height:
			# 房间外缘视作实心岩体延续，避免屏幕最外圈出现一圈亮边“外墙壳”
			mask |= 1 << k
			continue
		var i := near.x+width*near.y
		if i >= 0 and i < grid.size():
			var nk := grid[i]
			if nk == kind or (kind in [1, 2] and nk in [1, 2]):
				mask |= 1 << k
	for k in [1,3,5,7]:
		if (mask & (1 << (k-1))) == 0 or (mask & (1 << ((k+1)%8))) == 0:
			mask &= ~(1 << k)
	return atlas_masks[int(PANEL[kind])*256+mask]

var terrain := TileMapLayer.new()
var terrain_arch: TileMapLayer = null
var midground: TileMapLayer = null
var trim_layer: TileMapLayer = null
var fluids := TileMapLayer.new()
var fake_walls: TileMapLayer = null
var fake_cells: Dictionary = {}
var _fake_raw: PackedInt32Array = PackedInt32Array()
var _fake_w := 0
var patterns: Dictionary = {}
var solids: Array[Rect2] = []
var acid_bounds: Array[Rect2] = []
var water_pools: Array[Dictionary] = []
var _terrain_raw: PackedInt32Array = PackedInt32Array()
var broken_cells: Dictionary = {}
var _terrain_w := 0
var _terrain_h := 0
var _cavern_core: Sprite2D = null
var _act5_dual_arch: Node2D = null
var _act_theme := 1
var _temple_axis := -1.0
var custom_wall_sheet_path := ""
static var _custom_tilesets := {}
var aero_tier := 0
var _aero_cells: ImageTexture
static var _aero_shader: Shader

const AERO_TILE_CODE := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D terrain_cells : filter_nearest, repeat_disable;
uniform vec2 cell_origin;
uniform bool glass_plank = false;
uniform bool lawn_edges = false;
varying vec2 world_pixel;

void vertex() {
	world_pixel = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy - cell_origin;
}

float material_at(vec2 cell) {
	vec2 dims = vec2(textureSize(terrain_cells, 0));
	if (any(lessThan(cell, vec2(0.0))) || any(greaterThanEqual(cell, dims))) {
		return 1.0;
	}
	return round(texelFetch(terrain_cells, ivec2(cell), 0).r * 255.0);
}

void fragment() {
	vec2 pixel = floor(world_pixel);
	vec2 cell = floor(pixel / 16.0);
	vec2 p = mod(pixel, 16.0);
	float kind = material_at(cell);
	float alpha = 1.0;
	vec3 face = vec3(0.88, 0.96, 0.98);
	vec3 seam = vec3(0.56, 0.78, 0.83);
	vec3 bevel = vec3(0.99, 1.0, 1.0);
	if (kind == 3.0) {
		face = vec3(0.99, 0.72, 0.76);
		seam = vec3(0.80, 0.45, 0.55);
		bevel = vec3(1.0, 0.89, 0.87);
	} else if (kind == 4.0) {
		face = vec3(0.55, 0.83, 0.74);
		seam = vec3(0.32, 0.66, 0.59);
	} else if (kind == 2.0 || kind == 7.0 || glass_plank) {
		face = vec3(0.53, 0.86, 0.95);
		seam = vec3(0.26, 0.64, 0.80);
	}
	vec3 rgb = face - vec3(p.y * 0.003);
	if (p.x == 0.0 || p.y == 15.0) {
		rgb = seam;
	} else if (p.x == 1.0 || p.y == 0.0) {
		rgb = bevel;
	}
	float ripple = sin(pixel.x * 0.23 + pixel.y * 0.37 + TIME * 0.9);
	rgb += vec3(0.040, 0.045, 0.023) * step(0.77, ripple) * (1.0 - p.y / 20.0);
	if (kind == 2.0) {
		float split = abs(p.x - (13.0 - floor(p.y * 0.75) + mod(cell.x, 3.0)));
		if (split < 1.0 || (p.y > 6.0 && p.y < 12.0 && p.x == p.y + 1.0)) {
			rgb = vec3(0.28, 0.56, 0.76);
		} else if (split < 2.0) {
			rgb = bevel;
		}
	}
	if (!glass_plank && material_at(cell - vec2(0.0, 1.0)) == 0.0 && p.y < 3.0 &&
			(kind == 1.0 || kind == 7.0)) {
		if (lawn_edges && kind == 1.0) {
			rgb = p.y == 0.0 ? vec3(0.84, 1.0, 0.61) : vec3(0.36, 0.79, 0.47);
		} else {
			rgb = p.y == 0.0 ? bevel : vec3(0.61, 0.91, 0.97);
		}
	}
	if (!glass_plank && kind != 0.0 && p.y >= 13.0 &&
			material_at(cell + vec2(0.0, 1.0)) == 0.0) {
		if (p.y == 13.0) {
			rgb = mix(rgb, vec3(0.79, 0.99, 1.0), 0.84);
		} else {
			rgb = p.y == 14.0 ? vec3(0.43, 0.84, 0.92) : vec3(0.35, 0.68, 0.81);
		}
	}
	if (glass_plank) {
		vec4 plank = texture(TEXTURE, UV);
		alpha = plank.a * 0.93;
		rgb = mix(seam, bevel, clamp(dot(plank.rgb, vec3(0.38, 0.82, 0.34)), 0.20, 0.92));
	} else if (kind == 0.0) {
		alpha = 0.0;
	}
	COLOR = vec4(clamp(rgb, 0.0, 1.0), alpha);
}
"""
const ACT_SURFACE_TINTS := {
	1: Color(0.92, 0.95, 1.0, 1.0),
	2: Color(0.84, 0.96, 0.86, 1.0),
	3: Color(0.88, 0.95, 1.0, 1.0),
	4: Color(0.98, 0.82, 0.90, 1.0),
	5: Color(0.88, 0.86, 1.0, 1.0),
	6: Color(0.96, 0.90, 0.86, 1.0),
}
const ACT_CORE_DARKS := {
	1: Color(0.016, 0.028, 0.072, 1.0),
	2: Color("#040d0a"),
	3: Color("#040911"),
	4: Color("#10050b"),
	5: Color("#070513"),
	6: Color("#100c07"),
}

static func collision(body: CollisionObject2D, size: Vector2, offset := Vector2.ZERO, one_way := false) -> void:
	var shape := RectangleShape2D.new()
	shape.size = size
	var part := CollisionShape2D.new()
	part.shape = shape
	part.position = offset
	part.one_way_collision = one_way
	body.add_child(part)

func _wall_tileset() -> TileSet:
	if custom_wall_sheet_path.is_empty() or not FileAccess.file_exists(custom_wall_sheet_path):
		return TILESET
	var mtime := FileAccess.get_modified_time(custom_wall_sheet_path)
	var bytes := FileAccess.get_file_as_bytes(custom_wall_sheet_path)
	if bytes.is_empty():
		return TILESET
	var key := [custom_wall_sheet_path, mtime, hash(bytes)]
	if _custom_tilesets.has(key):
		return _custom_tilesets[key]
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty():
		return TILESET
	var ts := TILESET.duplicate(true) as TileSet
	var src := ts.get_source(0) as TileSetAtlasSource
	if src == null:
		return TILESET
	src.texture = ImageTexture.create_from_image(img)
	if _custom_tilesets.size() >= 8:
		_custom_tilesets.erase(_custom_tilesets.keys()[0])
	_custom_tilesets[key] = ts
	return ts


func configure(layer: Dictionary) -> void:
	index_tiles()
	if layer.__identifier in ["Midground", "Trim"]:
		var is_mid: bool = layer.__identifier == "Midground"
		var vlayer := midground if is_mid else trim_layer
		if vlayer == null:
			vlayer = TileMapLayer.new()
			vlayer.name = "Midground" if is_mid else "Trim"
			vlayer.collision_enabled = false
			vlayer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			vlayer.z_index = -2 if is_mid else 1
			add_child(vlayer)
			if is_mid:
				midground = vlayer
			else:
				trim_layer = vlayer
		vlayer.position = Vector2(layer.get("__pxTotalOffsetX", 0), layer.get("__pxTotalOffsetY", 0))
		ArchLayer.populate_visual_layer(
			vlayer,
			PackedInt32Array(layer.get("archCsv", layer.get("intGridCsv", []))),
			PackedInt32Array(layer.get("flipCsv", [])),
			int(layer.__cWid)
		)
		return
	if layer.__identifier == "FakeWall":
		if fake_walls == null:
			fake_walls = TileMapLayer.new()
			fake_walls.name = "FakeWall"
			fake_walls.tile_set = _wall_tileset()
			fake_walls.collision_enabled = false
			fake_walls.z_index = 1
			add_child(fake_walls)
		fake_walls.position = Vector2(layer.get("__pxTotalOffsetX",0), layer.get("__pxTotalOffsetY",0))
		var fw := int(layer.__cWid)
		var fgrid := PackedInt32Array(layer.intGridCsv)
		_fake_raw = fgrid.duplicate()
		_fake_w = fw
		for i in fgrid.size():
			var k := fgrid[i]
			if k == 0:
				continue
			var pos := Vector2i(i % fw, floori(float(i) / fw))
			fake_walls.set_cell(pos, 0, wall_tile(fgrid, fw, pos, k))
			fake_cells[pos] = true
		return
	var ground: bool = layer.__identifier == "Terrain"
	var tiles := terrain if ground else fluids
	tiles.name = "Terrain" if ground else "Fluids"
	tiles.tile_set = _wall_tileset()
	tiles.collision_enabled = false
	tiles.z_index = 0 if ground else -1
	tiles.position = Vector2(layer.get("__pxTotalOffsetX",0), layer.get("__pxTotalOffsetY",0))
	add_child(tiles)
	var width := int(layer.__cWid)
	var grid := PackedInt32Array(layer.intGridCsv)
	var drops: PackedByteArray = layer.get("dropCsv", PackedByteArray())
	var arch_csv := PackedInt32Array(layer.get("archCsv", []))
	var flip_csv := PackedInt32Array(layer.get("flipCsv", []))
	if ground:
		# 仅在运行时副本里挖掉仍是脆岩的格子，贴图、碰撞与光照一起重建。
		for cell: Vector2i in broken_cells.keys():
			var index := cell.y * width + cell.x
			if cell.x >= 0 and cell.x < width and cell.y >= 0 and index < grid.size() and grid[index] == 2:
				grid[index] = 0
				if index < arch_csv.size():
					arch_csv[index] = 0
			else:
				broken_cells.erase(cell)
		_terrain_raw = grid.duplicate()
		_terrain_w = width
		_terrain_h = int(ceil(float(grid.size()) / float(maxi(1, width))))
		if not arch_csv.is_empty() and terrain_arch == null:
			terrain_arch = TileMapLayer.new()
			terrain_arch.name = "TerrainArch"
			terrain_arch.tile_set = ArchLayer.ensure_indexed()
			terrain_arch.collision_enabled = false
			terrain_arch.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			terrain_arch.z_index = 0
			terrain_arch.position = tiles.position
			add_child(terrain_arch)
	for i in grid.size():
		var kind := grid[i]
		if kind == 0:
			continue
		var at := Vector2i(i % width, floori(float(i)/width))
		if ground:
			if kind not in [5, 8]:
				var aid := arch_csv[i] if i < arch_csv.size() else 0
				if aid > 0 and terrain_arch != null:
					var coord := ArchLayer.terrain_arch_coord(grid, arch_csv, width, at, aid)
					var fbits := flip_csv[i] if i < flip_csv.size() else 0
					terrain_arch.set_cell(at, 0, coord, ArchLayer.flip_alt(fbits))
				else:
					tiles.set_cell(at,0,wall_tile(grid,width,at,kind))
		elif kind in [1,2,6]:
			tiles.set_cell(at,1,Vector2i(0,int(kind == 2)))
	if layer.get("visual_only", false):
		return
	# Merge exact rectangles without filling holes. Brittle cells stay independent.
	for i in grid.size():
		var kind := grid[i]
		if kind == 0:
			continue
		var x := i % width
		var w := 1
		var h := 1
		if not (ground and kind == 2):
			while x+w < width and grid[i+w] == kind:
				if not drops.is_empty() and drops[i+w] != drops[i]:
					break
				w += 1
			while not (ground and kind in [5, 8]) and i+(h*width)+w <= grid.size():
				var matches := true
				for dx in w:
					if grid[i+h*width+dx] != kind:
						matches = false
						break
				if not matches:
					break
				h += 1
		for dy in h:
			for dx in w:
				grid[i+dy*width+dx] = 0
		var cell := Vector2i(x, floori(float(i)/width))
		var rect := Rect2(tiles.position + Vector2(cell)*16, Vector2(w,h)*16)
		if ground:
			var body := StaticBody2D.new()
			body.position = rect.get_center()
			body.add_to_group(GROUPS[kind])
			body.set_meta("surface",MATERIALS[kind])
			body.set_meta("cell",cell)
			body.set_meta("bounds",rect)
			if kind != 2:
				body.add_to_group("safe_floor")
			if kind == 2 and aero_tier == 0:
				var crack := Sprite2D.new()
				crack.name = "BrittleCrack"
				crack.texture = brittle_overlay_texture(cell.x * 3 + cell.y * 5)
				crack.flip_h = ((cell.x + cell.y) & 1) == 1
				crack.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				crack.z_index = 1
				body.add_child(crack)
			elif kind in [5, 8]:
				var plank := Sprite2D.new()
				plank.name = "OneWayPlank"
				var has_custom_plank := false
				if kind == 5 and not arch_csv.is_empty():
					for dx_p in w:
						if i + dx_p < arch_csv.size() and arch_csv[i + dx_p] > 0:
							has_custom_plank = true
							break
				if has_custom_plank:
					plank.texture = ArchLayer.plank_strip_texture(arch_csv, i, w, one_way_plank_texture(false))
					plank.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					body.set_meta("custom_arch_plank", true)
				else:
					plank.texture = one_way_plank_texture(kind == 8)
					plank.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					plank.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
					plank.region_enabled = true
					plank.region_rect = Rect2(Vector2.ZERO, rect.size)
				plank.z_index = 1
				body.add_child(plank)
				# LDtk 和动态机关沿用原行为。Tiled 静态平台须显式标出可下穿段。
				if not drops.is_empty():
					var leaf := drops[i] != 0
					body.set_meta("allow_drop", leaf)
					plank.visible = not leaf
					var fx := preload("res://scripts/platform_fx.gd").new()
					fx.setup(w, leaf, kind == 8, get_parent().get("player"))
					body.add_child(fx)
			elif kind == 7 and aero_tier == 0 and custom_wall_sheet_path.is_empty():
				var glaze := Sprite2D.new()
				glaze.name = "SmoothGlaze"
				glaze.texture = smooth_enamel_texture()
				glaze.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				glaze.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
				glaze.region_enabled = true
				glaze.region_rect = Rect2(Vector2.ZERO, rect.size)
				glaze.z_index = 1
				body.add_child(glaze)
			if kind in [5, 8]:
				var py := -rect.size.y * 0.5 + (11.0 if kind == 8 else 2.0)
				collision(body, Vector2(rect.size.x, 4.0), Vector2(0.0, py), true)
				solids.append(Rect2(rect.position + Vector2(0.0, 9.0 if kind == 8 else 0.0), Vector2(rect.size.x, 4.0)))
			else:
				collision(body, rect.size, Vector2.ZERO, false)
				solids.append(rect)
			add_child(body)
		else:
			var zone := Area2D.new()
			zone.position = rect.get_center()
			zone.collision_layer = 32
			zone.collision_mask = 0
			zone.monitoring = false
			if kind in [1,2,6]:
				zone.add_to_group("water")
				zone.set_meta("surface_y",-rect.size.y/2)
				water_pools.append({"rect": rect, "kind": kind})
				if kind != 1:
					zone.add_to_group("acid" if kind == 2 else "mirror_water")
				if kind == 2:
					acid_bounds.append(rect)
			else:
				zone.add_to_group("wind")
				var flow: Vector2 = {3:Vector2(0,-8),4:Vector2(-8,0),5:Vector2(8,0)}[kind]
				zone.set_meta("wind_velocity", flow)
				preload("res://scripts/wind_trails.gd").attach(tiles, zone.position - tiles.position, rect.size, flow)
			collision(zone,rect.size)
			add_child(zone)

func shatter(body: StaticBody2D) -> void:
	var cell: Vector2i = body.get_meta("cell")
	broken_cells[cell] = true
	terrain.erase_cell(cell)
	if terrain_arch != null:
		terrain_arch.erase_cell(cell)
	if _terrain_w > 0:
		var idx := cell.y * _terrain_w + cell.x
		if idx >= 0 and idx < _terrain_raw.size():
			_terrain_raw[idx] = 0
			_rebuild_cavern_core(_temple_axis)
	if patterns.has(2):
		patterns[2].erase_cell(cell)
	solids.erase(body.get_meta("bounds"))
	FX.play(self,&"rock_shatter",body.position)
	body.set_meta("shattered", true)
	body.collision_layer = 0
	body.queue_free()

func show_patterns(enabled: bool) -> void:
	if enabled and patterns.is_empty():
		for cell in terrain.get_used_cells():
			var atlas := terrain.get_cell_atlas_coords(cell)
			var kind := (2 if atlas.y >= 5 else 0) + (1 if atlas.x >= 10 else 0)
			if not patterns.has(kind):
				var layer := TileMapLayer.new()
				layer.tile_set = _wall_tileset()
				layer.collision_enabled = false
				layer.position = terrain.position
				var mat := ShaderMaterial.new()
				mat.shader = PATTERN
				mat.set_shader_parameter("material_kind",kind)
				layer.material = mat
				add_child(layer)
				patterns[kind] = layer
			patterns[kind].set_cell(cell,0,atlas)
	for overlay in patterns.values():
		overlay.visible = enabled

func acid_at(point: Vector2) -> bool:
	for rect in acid_bounds:
		if rect.has_point(point):
			return true
	return false

func remove_teeth(body: StaticBody2D) -> void:
	var rect: Rect2 = body.get_meta("bounds")
	var first: Vector2i = body.get_meta("cell")
	for y in int(rect.size.y/16):
		for x in int(rect.size.x/16):
			var cell := first+Vector2i(x,y)
			terrain.erase_cell(cell)
			if _terrain_w > 0:
				var idx := cell.y * _terrain_w + cell.x
				if idx >= 0 and idx < _terrain_raw.size():
					_terrain_raw[idx] = 0
			if patterns.has(0):
				patterns[0].erase_cell(cell)
	_rebuild_cavern_core(_temple_axis)
	solids.erase(rect)
	body.collision_layer = 0
	body.queue_free()

func apply_aero_palette() -> void:
	if _aero_shader == null:
		_aero_shader = Shader.new()
		_aero_shader.code = AERO_TILE_CODE
	_update_aero_cells()
	var porcelain := ShaderMaterial.new()
	porcelain.shader = _aero_shader
	porcelain.set_shader_parameter("terrain_cells", _aero_cells)
	porcelain.set_shader_parameter("cell_origin", terrain.global_position)
	porcelain.set_shader_parameter("lawn_edges", aero_tier == 1)
	terrain.material = porcelain
	var rail := porcelain.duplicate() as ShaderMaterial
	rail.set_shader_parameter("glass_plank", true)
	for body in get_children():
		if body.is_in_group("one_way"):
			body.get_node("OneWayPlank").material = rail

func _update_aero_cells() -> void:
	var image := Image.create(_terrain_w, _terrain_h, false, Image.FORMAT_R8)
	for y in _terrain_h:
		for x in _terrain_w:
			image.set_pixel(x, y, Color(float(_terrain_raw[y * _terrain_w + x]) / 255.0, 0, 0))
	if _aero_cells == null:
		_aero_cells = ImageTexture.create_from_image(image)
	else:
		_aero_cells.update(image)

static func _wall_tileset_for_act(act: int) -> TileSet:
	if not ACT_WALL_SHEETS.has(act):
		return TILESET
	if _act_wall_tilesets.has(act):
		return _act_wall_tilesets[act]
	var ts := TILESET.duplicate(true) as TileSet
	if ts != null and ts.has_source(0):
		var src := ts.get_source(0) as TileSetAtlasSource
		if src != null:
			src.texture = ACT_WALL_SHEETS[act]
	_act_wall_tilesets[act] = ts
	return ts

func apply_act_cavern_palette(act: int, local_lighting := false, mirror_y := -1.0, act5_realm := "") -> void:
	_act_theme = clampi(act, 1, 6)
	var use_hand_drawn := _act_theme in [1, 2, 3, 4]
	var surf: Color = Color.WHITE if use_hand_drawn else ACT_SURFACE_TINTS[_act_theme]
	var bone_material: ShaderMaterial = null
	var single_realm := act5_realm if (_act_theme == 5 and act5_realm in ["upper", "lower"]) else ""
	_temple_axis = mirror_y if _act_theme == 5 else -1.0
	# 单界在击碎岩石、拔除门牙后也须刷新神殿材质使用的地形采样。
	if not single_realm.is_empty():
		_temple_axis = 1.0
	var temple := _temple_axis > 0.0
	var effective_mirror_px := 99999.0 if single_realm == "upper" else (-99999.0 if single_realm == "lower" else mirror_y - terrain.position.y)
	if temple:
		if _temple_shader == null:
			_temple_shader = Shader.new()
			_temple_shader.code = ACT5_TEMPLE_CELL_CODE
		_update_aero_cells()
		bone_material = ShaderMaterial.new()
		bone_material.shader = _temple_shader
		bone_material.set_shader_parameter("terrain_cells", _aero_cells)
		bone_material.set_shader_parameter("cell_origin", terrain.global_position)
		bone_material.set_shader_parameter("mirror_px", effective_mirror_px)
		bone_material.set_shader_parameter("upper_sheet", UPPER_SHEET)
		bone_material.set_shader_parameter("lower_sheet", LOWER_SHEET)
		bone_material.set_shader_parameter("upper_deep_sheet", UPPER_DEEP_SHEET)
		bone_material.set_shader_parameter("lower_deep_sheet", LOWER_DEEP_SHEET)
		surf = Color.WHITE
	elif _act_theme > 1:
		if _bone_palette_shader == null:
			_bone_palette_shader = Shader.new()
			_bone_palette_shader.code = BONE_PALETTE_CODE
		bone_material = ShaderMaterial.new()
		bone_material.shader = _bone_palette_shader
		var palette: Array = ACT_BONE_PALETTES[_act_theme]
		bone_material.set_shader_parameter("seam", palette[0])
		bone_material.set_shader_parameter("brick_dark", palette[1])
		bone_material.set_shader_parameter("brick_light", palette[2])
		bone_material.set_shader_parameter("rim", palette[3])
		bone_material.set_shader_parameter("direct_act_art", use_hand_drawn)
	terrain.tile_set = _wall_tileset_for_act(_act_theme) if use_hand_drawn else TILESET
	terrain.modulate = surf
	terrain.material = bone_material
	var arch_surf := Color(0.95, 0.96, 1.0, 1.0) if _act_theme == 5 else surf
	if temple:
		arch_surf = Color.WHITE
	var arch_ts := ArchLayer.tileset_for_act(_act_theme) if use_hand_drawn else ArchLayer.ensure_indexed()
	if terrain_arch != null:
		terrain_arch.tile_set = arch_ts
		terrain_arch.modulate = Color.WHITE if (temple or use_hand_drawn) else arch_surf
		terrain_arch.material = bone_material if temple else null
	if trim_layer != null:
		trim_layer.tile_set = arch_ts
		trim_layer.visible = not temple
		trim_layer.modulate = Color.WHITE if use_hand_drawn else arch_surf
		trim_layer.material = null
	if midground != null:
		midground.tile_set = arch_ts
		midground.visible = not temple
		if not temple:
			var keep_full_mid := false
			var parent_room := get_parent()
			if parent_room != null and ("level" in parent_room) and parent_room.level is Dictionary:
				keep_full_mid = str(parent_room.level.get("identifier", "")) == "A2_S1"
			if use_hand_drawn and not keep_full_mid:
				if _midground_struct_shader == null:
					_midground_struct_shader = Shader.new()
					_midground_struct_shader.code = MIDGROUND_STRUCT_ONLY_CODE
					_midground_struct_mat = ShaderMaterial.new()
					_midground_struct_mat.shader = _midground_struct_shader
				midground.modulate = Color(0.88, 0.92, 0.96, 0.95)
				midground.material = _midground_struct_mat
			else:
				midground.modulate = Color(0.76, 0.78, 0.88, 1.0) if _act_theme == 5 else (Color(0.86, 0.90, 0.94, 0.92) if use_hand_drawn else Color(surf.r * 0.72, surf.g * 0.76, surf.b * 0.80, 1.0))
				midground.material = null
	for body in get_children():
		if body.is_in_group("one_way") or body.is_in_group("brittle_rock"):
			var part_name := "OneWayPlank" if body.is_in_group("one_way") else "BrittleCrack"
			var part := body.get_node_or_null(part_name) as Sprite2D
			if part == null:
				continue
			if temple:
				part.material = null
				var lower_part: bool = true if single_realm == "lower" else (false if single_realm == "upper" else (body as Node2D).global_position.y >= global_position.y + mirror_y)
				if body.is_in_group("one_way"):
					var bounds: Rect2 = body.get_meta("bounds", Rect2(0, 0, 16, 16))
					var tiles_w := maxi(1, int(round(bounds.size.x / 16.0)))
					var low_align := part.texture == _oneway_low_tex
					part.texture = act5_plank_strip_texture(tiles_w, lower_part, low_align)
					part.region_enabled = false
					part.modulate = Color.WHITE
					if lower_part and (single_realm == "lower" or get_parent().get("brain_mirror") != null):
						part.flip_v = true
						if not body.get_meta("inverted_one_way", false):
							for child in body.get_children():
								if child is CollisionShape2D:
									child.rotation = PI
									child.position.y = -child.position.y
							body.set_meta("inverted_one_way", true)
					var fx := body.get_node_or_null("PlatformFX")
					if fx != null and not fx.leaf:
						fx.visible = false
				else:
					part.modulate = Color(0.95, 0.50, 0.55) if lower_part else Color(1.0, 0.94, 0.86)
			elif body.is_in_group("one_way") and body.get_meta("custom_arch_plank", false):
				part.modulate = arch_surf
				part.material = null
			else:
				part.modulate = Color.WHITE
				part.material = bone_material
	if fake_walls != null:
		fake_walls.modulate = surf
		fake_walls.material = bone_material
		if not _fake_raw.is_empty() and _fake_w > 0:
			var merged := _fake_raw.duplicate()
			if _terrain_raw.size() == merged.size():
				for mi in merged.size():
					if merged[mi] == 0 and _terrain_raw[mi] in [1, 3, 4, 7]:
						merged[mi] = _terrain_raw[mi]
			for i in _fake_raw.size():
				var k := _fake_raw[i]
				if k != 0:
					var pos := Vector2i(i % _fake_w, floori(float(i) / _fake_w))
					fake_walls.set_cell(pos, 0, wall_tile(merged, _fake_w, pos, k))
	_rebuild_cavern_core(_temple_axis)
	if temple:
		if _act5_dual_arch == null:
			_act5_dual_arch = Act5DualArchFX.new()
			_act5_dual_arch.name = "Act5DualArchFX"
			add_child(_act5_dual_arch)
		_act5_dual_arch.rebuild(_terrain_raw, _terrain_w, _terrain_h, mirror_y - terrain.position.y, terrain.position, single_realm)
	elif _act5_dual_arch != null:
		_act5_dual_arch.visible = false
	if local_lighting and _cavern_core != null:
		_cavern_core.material = null # 深岩与邻近无光的空气共用同一环境底色。


func apply_mirror_grid(room_size: Vector2) -> void:
	var shader := preload("res://scripts/mirror_measure_grid.gdshader")
	var face := ShaderMaterial.new()
	face.shader = shader
	face.set_shader_parameter("solid_wall", true)
	for layer in [terrain, terrain_arch, fake_walls]:
		if is_instance_valid(layer):
			layer.material = face
	for decoration in [midground, trim_layer, _cavern_core]:
		if is_instance_valid(decoration):
			decoration.hide()
	var backing := ColorRect.new()
	backing.name = "MirrorMeasureGrid"
	backing.size = room_size
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backing.z_index = -2
	var surface := ShaderMaterial.new()
	surface.shader = shader
	backing.material = surface
	add_child(backing)

# 只给地形实例换色，单向台、裂纹和其他房间继续使用原材质。
func apply_pearl_inlay() -> void:
	if not terrain.material is ShaderMaterial or terrain.material.shader != _bone_palette_shader or not custom_wall_sheet_path.is_empty():
		return
	var inlay := terrain.material.duplicate() as ShaderMaterial
	inlay.set_shader_parameter("pearl_inlay", true)
	terrain.material = inlay

func _is_bone_core_at(x: int, y: int) -> bool:
	if x < 0 or x >= _terrain_w or y < 0 or y >= _terrain_h:
		return true
	var idx := y * _terrain_w + x
	if idx < 0 or idx >= _terrain_raw.size():
		return true
	return _terrain_raw[idx] == 1

func _is_same_kind_at(x: int, y: int, kind: int) -> bool:
	if x < 0 or x >= _terrain_w or y < 0 or y >= _terrain_h:
		return false
	var idx := y * _terrain_w + x
	if idx < 0 or idx >= _terrain_raw.size():
		return false
	return _terrain_raw[idx] == kind

func _is_solid_core_neighbor(x: int, y: int) -> bool:
	if x < 0 or x >= _terrain_w or y < 0 or y >= _terrain_h:
		return true
	var idx := y * _terrain_w + x
	if idx < 0 or idx >= _terrain_raw.size():
		return true
	return _terrain_raw[idx] in [1, 3, 4, 7]

func _rebuild_cavern_core(mirror_y := -1.0) -> void:
	if aero_tier > 0:
		_update_aero_cells()
		return
	if _act_theme == 5 and mirror_y > 0.0:
		_update_aero_cells()
		if _cavern_core != null:
			_cavern_core.visible = false
		return
	if _terrain_w <= 0 or _terrain_h <= 0 or _terrain_raw.is_empty():
		return
	if _cavern_core != null:
		_cavern_core.visible = true
	if _cavern_core == null:
		_cavern_core = Sprite2D.new()
		_cavern_core.name = "CavernCoreShade"
		_cavern_core.centered = false
		_cavern_core.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var core_mat := CanvasItemMaterial.new()
		core_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_cavern_core.material = core_mat
		_cavern_core.z_index = 2
		add_child(_cavern_core)
	_cavern_core.scale = Vector2(4.0, 4.0)
	_cavern_core.position = terrain.position
	# 距离场沿用地形快照，并按幕缓存染色后的岩芯纹理。
	var axis_in_terrain := mirror_y - terrain.position.y if _act_theme == 5 and mirror_y > 0.0 else -INF
	var key := [_act_theme, axis_in_terrain, _terrain_w, _terrain_h, PackedInt32Array(_terrain_raw)]
	if not _core_textures.has(key):
		if _core_textures.size() >= 16:
			_core_textures.erase(_core_textures.keys()[0])
		_core_textures[key] = _make_core_texture(axis_in_terrain)
	_cavern_core.texture = _core_textures[key]

func _make_core_texture(axis_in_terrain := -INF) -> ImageTexture:
	# 岩芯仅来自真实地形；可通行的暗室和假墙都能接受局部照明。
	var sub := 4
	var sw := _terrain_w * sub
	var sh := _terrain_h * sub
	var img := Image.create(sw, sh, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var air_cells: Array[Vector2i] = []
	for y in range(_terrain_h):
		for x in range(_terrain_w):
			var idx := y * _terrain_w + x
			if _terrain_raw[idx] not in [1, 3, 4, 7]:
				air_cells.append(Vector2i(x, y))

	# 粗筛（只对距可见空气 <= 3 格的近壁做精确欧氏距离，更深处直接归入深海暗影）
	var cell_d2 := PackedInt32Array()
	cell_d2.resize(_terrain_w * _terrain_h)
	cell_d2.fill(999)
	for a in air_cells:
		var y0 := maxi(0, a.y - 3)
		var y1 := mini(_terrain_h - 1, a.y + 3)
		var x0 := maxi(0, a.x - 3)
		var x1 := mini(_terrain_w - 1, a.x + 3)
		for y in range(y0, y1 + 1):
			var dy := y - a.y
			for x in range(x0, x1 + 1):
				var dx := x - a.x
				var d2 := dx * dx + dy * dy
				var idx := y * _terrain_w + x
				if d2 < cell_d2[idx]:
					cell_d2[idx] = d2

	# 房间真实深海暗部色（绝不用纯黑 #000000；深岩压暗至 94% 防止实心厚岩体出现“透光/漏光”感，仅保留近洞壁 1–2 格的厚实雕砖质感）
	var abyss: Color = ACT_CORE_DARKS[_act_theme]
	const MAX_CORE_SHADE := 0.94
	for y in range(_terrain_h):
		for x in range(_terrain_w):
			var idx := y * _terrain_w + x
			if _terrain_raw[idx] not in [1, 3, 4]:
				continue
			var cd2 := cell_d2[idx]
			if cd2 > 9:
				img.fill_rect(Rect2i(x * sub, y * sub, sub, sub), Color(abyss.r, abyss.g, abyss.b, MAX_CORE_SHADE))
				continue
			var near_air: Array[Vector2] = []
			for ay in range(maxi(0, y - 3), mini(_terrain_h, y + 4)):
				for ax in range(maxi(0, x - 3), mini(_terrain_w, x + 4)):
					var aidx := ay * _terrain_w + ax
					if _terrain_raw[aidx] not in [1, 3, 4, 7]:
						near_air.append(Vector2(float(ax) * 16.0, float(ay) * 16.0))
			for sy in range(sub):
				var wy := float(y) * 16.0 + float(sy) * 4.0 + 2.0
				for sx in range(sub):
					var wx := float(x) * 16.0 + float(sx) * 4.0 + 2.0
					var min_d2 := 99999.0
					for ap in near_air:
						var cx := clampf(wx, ap.x, ap.x + 16.0)
						var cy := clampf(wy, ap.y, ap.y + 16.0)
						var dx := wx - cx
						var dy := wy - cy
						var d2 := dx * dx + dy * dy
						if d2 < min_d2:
							min_d2 = d2
					var dist_px := sqrt(min_d2)
					var h := ((x * sub + sx) * 73 ^ (y * sub + sy) * 151) & 31
					var jitter := (float(h) / 31.0 - 0.5) * 3.5
					var t := clampf((dist_px + jitter - 10.0) / 24.0, 0.0, 1.0)
					if t <= 0.02:
						continue
					var alpha := (t * t * (3.0 - 2.0 * t)) * MAX_CORE_SHADE
					var bayer := float((((x * sub + sx) & 1) * 2 + ((y * sub + sy) & 1)) % 4) * 0.035 - 0.052
					alpha = clampf(alpha + bayer, 0.0, MAX_CORE_SHADE)
					if alpha > 0.02:
						img.set_pixel(x * sub + sx, y * sub + sy, Color(abyss.r, abyss.g, abyss.b, alpha))

	if axis_in_terrain != -INF:
		for y in sh:
			var upper_core := y * 4 + 2 < axis_in_terrain
			var tint := Color("#231d21") if upper_core else Color("#14040a")
			for x in sw:
				tint.a = img.get_pixel(x, y).a * (0.82 if upper_core else 1.0)
				img.set_pixel(x, y, tint)
	return ImageTexture.create_from_image(img)
