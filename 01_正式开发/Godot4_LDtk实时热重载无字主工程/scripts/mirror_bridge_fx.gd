extends Node2D

# 第五幕鲸脑「镜中隐形桥」叠加渲染层：
# - 空中本体保持完全隐形且单向可踩（脚踩时仅在脚底漾出极淡紫光涟漪）
# - 水面以下沿 mirror_y 轴对称位置常显带水波纹的淡紫骨弓倒影

var host: Node = null
var _clock := 0.0

func setup(main_node: Node) -> void:
	host = main_node
	name = "MirrorBridgeOverlay"
	z_index = 0

func _process(dt: float) -> void:
	_clock += dt
	if host == null:
		return
	var r: Variant = host.get("room")
	if r == null or not is_instance_valid(r) or r.brain_mirror != null:
		if visible:
			visible = false
		return
	var bridges: Array = r.by_kind.get("MirrorBridge", [])
	if bridges.is_empty() and r.by_kind.get("ShyGate", []).is_empty():
		if visible:
			visible = false
		return
	visible = true
	queue_redraw()

func _world_to_screen(pt: Vector2, source: SubViewport, pic_rect: Rect2) -> Vector2:
	var vp_pt: Vector2 = source.canvas_transform * pt
	var uv := Vector2(vp_pt.x / maxf(1.0, float(source.size.x)), vp_pt.y / maxf(1.0, float(source.size.y)))
	return pic_rect.position + Vector2(uv.x * pic_rect.size.x, uv.y * pic_rect.size.y)

func _draw() -> void:
	if host == null:
		return
	var r: Variant = host.get("room")
	var source: SubViewport = host.get("source")
	var picture: TextureRect = host.get("picture")
	if r == null or not is_instance_valid(r) or r.brain_mirror != null or source == null or picture == null:
		return
	if not source.is_inside_tree():
		return
	var bridges: Array = r.by_kind.get("MirrorBridge", [])
	var pic_rect := picture.get_global_rect()
	if pic_rect.size.x <= 1.0 or pic_rect.size.y <= 1.0:
		return
	var my_px: float = r.mirror_y_px()
	if my_px < 0.0:
		my_px = float(r.level.get("pxHei", 288)) * 0.59
	var p0 := _world_to_screen(Vector2.ZERO, source, pic_rect)
	var p1 := _world_to_screen(Vector2(1.0, 1.0), source, pic_rect)
	var px_scale := Vector2(maxf(0.5, absf(p1.x - p0.x)), maxf(0.5, absf(p1.y - p0.y)))
	var water_screen_y := _world_to_screen(Vector2(0.0, my_px), source, pic_rect).y
	var shimmer := 0.5 + 0.5 * sin(_clock * 2.4)

	# 镜面以倒影替换下半屏，门仍需留在玩家实际会碰到的位置。
	var shy_gates: Array = r.by_kind.get("ShyGate", [])
	var mat := picture.material as ShaderMaterial
	if not shy_gates.is_empty() and mat != null and mat.shader != null and mat.shader.resource_path.ends_with("05_brain_mirror_water_reflection.gdshader"):
		var uniform_value: Variant = mat.get_shader_parameter("waterline")
		var waterline := float(uniform_value) if uniform_value != null else 0.59
		var mirror_y := pic_rect.position.y + floorf(source.size.y * waterline) * pic_rect.size.y / source.size.y
		for gate in shy_gates:
			var center := _world_to_screen(gate.global_position, source, pic_rect)
			if center.y + gate.box_size.y * px_scale.y * 0.5 > mirror_y:
				gate.draw_mirror_foreground(self, center.round(), px_scale)

	for node in bridges:
		if not is_instance_valid(node):
			continue
		var size: Vector2 = node.get_meta("size", Vector2(32, 5))
		var pos: Vector2 = node.position
		var left_x := pos.x - size.x * 0.5
		var top_y := pos.y - size.y * 0.5
		var pulse := clampf(float(node.get_meta("step_pulse", 0.0)), 0.0, 1.0)
		var foot_x: float = float(node.get_meta("step_foot_x", pos.x))

		# 1. 水下轴对称发光骨弓倒影（始终可见）
		var dist_above := my_px - top_y
		var refl_top_y := my_px + maxf(2.0, dist_above)
		var ripple_dx := roundf(sin(floorf(maxf(1.0, dist_above) * 0.5) * 0.49 - _clock * 2.1) * 1.35)
		var refl_tl := _world_to_screen(Vector2(left_x + ripple_dx, refl_top_y), source, pic_rect)
		var rw := size.x * px_scale.x
		var rh_bar := maxf(1.5, 2.0 * px_scale.y)
		var rh_arch := maxf(4.0, 6.0 * px_scale.y)
		if refl_tl.y >= water_screen_y - 2.0 and refl_tl.y < pic_rect.end.y + 24.0:
			# 按 16px 格切分倒挂骨弓（对标概念图里的发光紫骨浮台）
			var tiles := maxi(1, int(roundf(size.x / 16.0)))
			var seg_w := rw / float(tiles)
			var glow_a := 0.11 + shimmer * 0.04 + pulse * 0.15
			for i in range(tiles):
				var sx := refl_tl.x + float(i) * seg_w
				var pad := maxf(1.0, 1.0 * px_scale.x)
				var bw := maxf(2.0, seg_w - pad * 2.0)
				# 每段独立柔和紫光羽化外晕（避免整块方框感）
				draw_rect(
					Rect2(sx + pad - px_scale.x, refl_tl.y - px_scale.y, bw + 2.0 * px_scale.x, rh_arch + 2.0 * px_scale.y),
					Color(0.58, 0.30, 0.98, glow_a)
				)
				draw_rect(
					Rect2(sx + pad, refl_tl.y - 0.5 * px_scale.y, bw, rh_arch + px_scale.y),
					Color(0.72, 0.44, 1.0, glow_a * 0.9)
				)
				# 顶部平直亮白紫光边（玩家视线直接按此水平线轴对称起跳）
				draw_rect(
					Rect2(sx + pad, refl_tl.y, bw, rh_bar),
					Color(0.93, 0.87, 1.0, 0.88 + pulse * 0.12)
				)
				# 下挂浅紫骨弓主体 + 中央镂空槽
				var body_y := refl_tl.y + rh_bar
				var body_h := maxf(2.0, 2.5 * px_scale.y)
				draw_rect(
					Rect2(sx + pad + px_scale.x, body_y, maxf(1.0, bw - 2.0 * px_scale.x), body_h),
					Color(0.68, 0.45, 0.96, 0.72 + pulse * 0.18)
				)
				draw_rect(
					Rect2(sx + pad + bw * 0.30, body_y + px_scale.y * 0.4, maxf(1.0, bw * 0.40), maxf(1.0, body_h * 0.65)),
					Color(0.24, 0.14, 0.46, 0.65)
				)
				# 底部收尖小骨托
				draw_rect(
					Rect2(sx + pad + bw * 0.22, body_y + body_h, maxf(1.0, bw * 0.56), maxf(1.5, 1.8 * px_scale.y)),
					Color(0.78, 0.58, 1.0, 0.62 + pulse * 0.22)
				)
			# 踩踏时水下倒影向外荡开一圈紫光水纹
			if pulse > 0.05:
				var ring_y := refl_tl.y + rh_bar * 0.5
				var ring_expand := (1.0 - pulse) * 8.0 * px_scale.x
				draw_line(
					Vector2(refl_tl.x - ring_expand, ring_y),
					Vector2(refl_tl.x + rw + ring_expand, ring_y),
					Color(0.95, 0.86, 1.0, pulse * 0.65),
					maxf(1.0, px_scale.y * 0.9)
				)

		# 2. 空中踩实时的极淡脚底涟漪（平时 0 透明度，绝不暴露平台）
		if pulse > 0.02:
			var air_foot := _world_to_screen(Vector2(clampf(foot_x, left_x + 3.0, left_x + size.x - 3.0), top_y), source, pic_rect)
			var half_span := (6.0 + (1.0 - pulse) * 7.0) * px_scale.x
			var a := pulse * 0.48
			draw_line(
				Vector2(air_foot.x - half_span, air_foot.y),
				Vector2(air_foot.x + half_span, air_foot.y),
				Color(0.86, 0.72, 1.0, a),
				maxf(1.0, 1.2 * px_scale.y)
			)
			draw_circle(air_foot, maxf(1.2, 1.6 * px_scale.x), Color(0.96, 0.92, 1.0, a * 0.9))
