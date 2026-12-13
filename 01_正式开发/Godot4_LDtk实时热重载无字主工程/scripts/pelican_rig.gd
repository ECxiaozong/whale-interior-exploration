extends Node2D
## 白鹈鹕部件骨架（由 pelican_boss_fx.gd 每帧写入姿态）：
## 本节点用 CLIP_CHILDREN_ONLY 充当水线遮罩，身体在水线处被裁切，形成半浮水中；
## 羽颈由像素圆盘沿贝塞尔曲线两遍盖章（先轮廓后填色），无接缝、根粗头细；
## 头部铰链挂上喙、喉囊、瞳孔、眼睑；出击时绘制头部残影，水下另画抖动倒影。

const Art := preload("res://scripts/pelican_boss_art.gd")
const OUT := Color("#060e1a")

# ---- 姿态（世界坐标，由控制器写入）----
var anchor := Vector2.ZERO        # 身体水线中心
var body_shift := Vector2.ZERO
var body_scale := Vector2.ONE     # 挤压拉伸
var body_rot := 0.0
var head_joint := Vector2.ZERO    # 颅底关节
var head_rot := 0.0
var jaw := 0.0                    # 下颌张开弧度
var pouch_stage := 0
var neck_bulge := -1.0            # 吞咽鼓包位置 0=颈根 1=颅底，<0 关闭
var eye_closed := false
var eye_glint := false
var gaze := Vector2.RIGHT
var smear: Array[Vector2] = []    # 出击残影（旧的颅底位置）
var water_y := 0.0
var body_tex: Texture2D
var neck_base_local := Vector2(34, -40)  # 颈根相对身体水线中心
var body_origin := Vector2(-64, -54)     # 身体贴图左上角相对水线中心

var _nest_back: Sprite2D
var _nest_front: Sprite2D
var _body: Sprite2D
var _neck: Node2D
var _head: Node2D
var _pouch: Sprite2D
var _upper: Sprite2D
var _pupil: Sprite2D
var _lid: Sprite2D
var _discs := {}

class NeckDraw extends Node2D:
	var rig
	func _draw() -> void:
		rig.draw_neck(self)

func setup(tex: Texture2D, tint: Color) -> void:
	body_tex = tex
	clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var nest_origin := Vector2(body_origin.x - 6, -36)
	_nest_back = _spr(self, Art.nest_tex(false), nest_origin)
	_body = _spr(self, body_tex, body_origin)
	_nest_front = _spr(self, Art.nest_tex(true), nest_origin)
	_neck = NeckDraw.new()
	_neck.rig = self
	add_child(_neck)
	_head = Node2D.new()
	add_child(_head)
	_pouch = _spr(_head, Art.pouch_jaw_tex(0), Vector2(-6, -4))
	_pouch.position = Vector2(10, 0)
	_upper = _spr(_head, Art.upper_head_tex(), Vector2(-16, -19))
	_pupil = _spr(_head, Art.eye_pupil_tex(false), Vector2(-2, -2))
	_lid = _spr(_head, Art.eyelid_tex(), Vector2(-3, -2))
	_lid.position = Vector2(6, -6)
	modulate = tint

func _spr(parent: Node, tex: Texture2D, off: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.offset = off
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	parent.add_child(s)
	return s

func _draw() -> void:
	# 遮罩：只保留水线以上（+1px 让羽毛压在水面上）
	draw_rect(Rect2(anchor.x - 400.0, water_y - 600.0, 1200.0, 601.0), Color.WHITE)

func neck_base() -> Vector2:
	return (anchor + body_shift + (neck_base_local * body_scale).rotated(body_rot)).round()

func apply() -> void:
	var b := (anchor + body_shift).round()
	_nest_back.position = anchor
	_nest_front.position = anchor
	_body.position = b
	_body.rotation = body_rot
	_body.scale = body_scale
	_head.position = head_joint.round()
	_head.rotation = head_rot
	_pouch.texture = Art.pouch_jaw_tex(pouch_stage)
	_pouch.rotation = jaw
	_pupil.texture = Art.eye_pupil_tex(eye_glint)
	var local_gaze := gaze.normalized().rotated(-head_rot)
	_pupil.position = Vector2(6, -6) + (local_gaze * 1.4).round()
	_lid.visible = eye_closed
	queue_redraw()
	_neck.queue_redraw()

# ---------------- 羽颈：像素圆盘两遍盖章 ----------------
func _disc(r: int, outline: bool) -> ImageTexture:
	var key := "%d_%d" % [r, int(outline)]
	if _discs.has(key):
		return _discs[key]
	var rr := r + 1 if outline else r
	var size := rr * 2 + 1
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in size:
		for x in size:
			var dx := float(x - rr)
			var dy := float(y - rr)
			if dx * dx + dy * dy > (float(rr) + 0.4) * (float(rr) + 0.4):
				continue
			if outline:
				img.set_pixel(x, y, OUT)
				continue
			var v := dy / float(r)
			var col := Art.C_RIM
			if v < -0.62:
				col = Art.C_SPEC
			elif v < 0.20:
				col = Art.C_RIM
			elif v < 0.62:
				col = Art.C_LIT
			else:
				col = Art.C_MID
			img.set_pixel(x, y, col)
	_discs[key] = ImageTexture.create_from_image(img)
	return _discs[key]

func _bez(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3

## 颈根先昂起，颅底顺喙角探出。远扑仍保留一道拱弯，回收时重新叠成 S 形。
func neck_points() -> Array:
	var p0 := neck_base()
	var p3 := head_joint.round() + Vector2(-6, 3).rotated(head_rot)
	var d := p3 - p0
	var span := d.length()
	var perp := Vector2(-d.y, d.x).normalized()
	var reach := smoothstep(40.0, 135.0, span)
	var bend := perp * minf(span * 0.52, 30.0)
	var fold := p0 + d * 0.33 - bend
	var arch := p0 + Vector2(d.x * 0.24, minf(d.y * 0.85, 0.0) - 42.0)
	var nape := p3 - Vector2.RIGHT.rotated(head_rot + 0.12) * span * 0.24
	return [p0, fold.lerp(arch, reach), (p3 - d * 0.28 + bend * 0.77).lerp(nape, reach), p3]

func draw_neck(ci: CanvasItem) -> void:
	var pts := neck_points()
	var approx := 0.0
	var prev: Vector2 = pts[0]
	for i in range(1, 17):
		var q := _bez(pts[0], pts[1], pts[2], pts[3], float(i) / 16.0)
		approx += prev.distance_to(q)
		prev = q
	var n := maxi(14, int(approx / 1.5))
	var samples: Array = []
	for i in n + 1:
		var t := float(i) / float(n)
		var r := 8.0 + 7.0 * pow(1.0 - t, 2.4) + smoothstep(0.74, 1.0, t)
		if neck_bulge >= 0.0:
			r += 5.0 * exp(-pow((t - neck_bulge) / 0.12, 2.0))
		samples.append([_bez(pts[0], pts[1], pts[2], pts[3], t).round(), int(round(r)), t])
	# 颈根一段埋进胸羽里：不描轮廓，避免一圈深色接缝
	for s in samples:
		if float(s[2]) < 0.2:
			continue
		var ri: int = s[1]
		ci.draw_texture(_disc(ri, true), s[0] - Vector2(ri + 1, ri + 1))
	for s in samples:
		var ri: int = s[1]
		ci.draw_texture(_disc(ri, false), s[0] - Vector2(ri, ri))
	# 羽片沿颈部切线生长，伸展时增加能看见的层数。
	for i in range(3, n-2, 4):
		var tangent: Vector2 = (samples[i+1][0] - samples[i-1][0]).normalized()
		var normal := Vector2(tangent.y, -tangent.x)
		var center: Vector2 = samples[i][0]
		for k in 3:
			var root := center + normal * ((0.58 - 0.47*k) * float(samples[i][1]))
			var tip := root - tangent * (3 + (i+k)%3) - normal * 1.6
			ci.draw_line(root.round(), tip.round(), Color(0.15,0.30,0.39,0.40), 1.0)
			ci.draw_line((root+normal).round(), (tip+normal).round(), Color(0.94,1.0,1.0,0.47), 1.0)
	# 出击残影：旧颅底位置上的半透明头骨
	var a := 0.34
	for p in smear:
		ci.draw_set_transform(p.round(), head_rot, Vector2.ONE)
		ci.draw_texture(Art.upper_head_tex(), Vector2(-16, -19), Color(0.85, 0.95, 1.0, a))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		a *= 0.5

## 水下倒影：把身体贴图水线以上部分按 2px 条带上下翻转、逐行抖动、随深度变淡，并裁切到池塘水平边界内
func draw_reflection(ci: CanvasItem, pool: Rect2, t: float) -> void:
	if body_tex == null:
		return
	var w := float(body_tex.get_width())
	var hw := int(-body_origin.y)
	var b := (anchor + body_shift).round() + body_origin
	for sy in range(0, hw, 2):
		var depth := float(hw - sy)
		var dy := water_y + depth
		if dy + 2.0 > pool.end.y:
			continue
		var wob := roundf(sin(t * 3.1 + float(sy) * 0.37) * 1.5)
		var draw_x := b.x + wob
		var rx0 := maxf(draw_x, pool.position.x)
		var rx1 := minf(draw_x + w, pool.end.x)
		if rx1 <= rx0:
			continue
		var alpha := 0.30 * (1.0 - depth / float(hw))
		ci.draw_texture_rect_region(body_tex, Rect2(rx0, dy, rx1 - rx0, 2.0), Rect2(rx0 - draw_x, sy, rx1 - rx0, 2.0), Color(0.55, 0.78, 0.9, alpha))
