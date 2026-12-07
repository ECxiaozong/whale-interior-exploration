extends Node2D

const PropGlow := preload("res://scripts/prop_glow_fx.gd")
const Atmosphere := preload("res://scripts/atmosphere_fx.gd")
const BiolumArt := preload("res://scripts/biolum_art.gd")

var stalk_px := 28.0
var angle := 0.0
var ang_vel := 0.0
var phase := 0.0
var bulb: Sprite2D

func configure(length_px: float, glow_tex: ImageTexture, add_mat: CanvasItemMaterial, in_stomach: bool) -> void:
	stalk_px = clampf(length_px, 12.0, 72.0)
	phase = fmod(position.x * 0.07 + position.y * 0.03, TAU)
	z_index = 2
	var glow := PropGlow.new()
	glow.name = "Glow"
	glow.texture = glow_tex
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	glow.material = add_mat
	var glow_color := Atmosphere.STOMACH_LURE_LIGHT if in_stomach else Color(0.45, 1.0, 0.90)
	glow.self_modulate = Color(glow_color, 0.62)
	glow.scale = Vector2(36.0, 36.0) / glow_tex.get_size()
	add_child(glow)
	bulb = Sprite2D.new()
	bulb.name = "Art"
	bulb.texture = BiolumArt.lure_texture()
	bulb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if in_stomach:
		bulb.self_modulate = Color("#d5ffac")
	add_child(bulb)
	_sync_bulb()

func kick(impulse: float) -> void:
	ang_vel = clampf(ang_vel + impulse, -3.5, 3.5)

func bulb_world_pos() -> Vector2:
	return position + Vector2(sin(angle) * stalk_px, cos(angle) * stalk_px)

func _sync_bulb() -> void:
	var tip := Vector2(roundf(sin(angle) * stalk_px), roundf(cos(angle) * stalk_px))
	if bulb != null:
		bulb.position = tip
	var glow := get_node_or_null("Glow") as Sprite2D
	if glow != null:
		glow.position = tip

func _process(dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var sway := sin(t * 1.35 + phase) * 0.08
	ang_vel += (-11.0 * (angle - sway) - 2.6 * ang_vel) * dt
	angle = clampf(angle + ang_vel * dt, -0.75, 0.75)
	_sync_bulb()
	queue_redraw()

func _draw() -> void:
	var tip := Vector2(sin(angle) * stalk_px, cos(angle) * stalk_px)
	var steps := maxi(4, int(ceilf(stalk_px / 2.0)))
	for i in steps:
		var u := float(i) / float(steps)
		var bend := sin(u * PI) * angle * stalk_px * 0.22
		var pt := Vector2(roundf(tip.x * u + bend), roundf(tip.y * u))
		draw_rect(Rect2(pt, Vector2(1, 2)), Color("#1e4e59") if i < steps - 3 else Color("#4ec9bd"))
