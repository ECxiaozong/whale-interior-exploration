extends Node2D

const FIRST_GUST := 5.0
const PERIOD := 11.4
const GUST := 6.4
const NEAR_RADIUS := 3.0 * 16.0
const FAR_RADIUS := 8.0 * 16.0
const VEIL := """
shader_type canvas_item;
render_mode unshaded;
uniform vec2 extent;
uniform vec2 eye;
uniform float radius;
uniform vec2 source;
uniform float wave;
uniform float breath;
uniform vec4 soot : source_color = vec4(0.02353, 0.03529, 0.06275, 1.0);

void fragment() {
	vec2 p = floor(UV * extent);
	float reach = 1.0 - smoothstep(wave, wave + 48.0, distance(p, source));
	float r = mix(48.0, radius, reach);
	float cover = smoothstep(r - 16.0, r + 16.0, distance(p, eye));
	float plume = (1.0 - smoothstep(8.0, 40.0, distance(p, source))) * breath;
	float streak = step(0.96, fract(p.y * 0.137)) * step(0.94, fract((p.x - wave * 0.4 + p.y * 17.0) / 76.0));
	COLOR = vec4(soot.rgb + vec3(0.12,0.19,0.2) * streak * breath, cover * (0.91 - 0.12 * plume));
}
"""

var hero: Node2D
var veil := ShaderMaterial.new()
var extent: Vector2
var elapsed := 0.0
var cleared := false
var panel := ColorRect.new()
static func configure(_pos: Vector2, size: Vector2, _fields: Dictionary, player: Node2D, _room: Node2D) -> Node2D:
	var fog := new()
	fog.hero = player
	fog.extent = size
	fog.z_index = 90
	var shader := Shader.new()
	shader.code = VEIL
	fog.veil.shader = shader
	fog.veil.set_shader_parameter("source", Vector2(0, size.y * 0.45))
	fog.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog.panel.position = -size * 0.5
	fog.panel.size = size
	fog.panel.material = fog.veil
	fog.add_child(fog.panel)
	fog.veil.set_shader_parameter("extent", size)
	fog.veil.set_shader_parameter("radius", NEAR_RADIUS)
	return fog

func is_wind_gust_active() -> bool:
	return not cleared and elapsed >= FIRST_GUST and fposmod(elapsed - FIRST_GUST, PERIOD) < GUST

func _breath() -> float:
	if not is_wind_gust_active():
		return 0.0
	var age := fposmod(elapsed - FIRST_GUST, PERIOD)
	return smoothstep(0.0, 2.0, age) * (1.0 - smoothstep(4.0, GUST, age))

func fog_reveal_radius_px() -> float:
	return lerpf(NEAR_RADIUS, FAR_RADIUS, _breath())

func _physics_process(delta: float) -> void:
	if not cleared and get_parent().channels.get("lung_breath_mural", false):
		cleared = true
		if elapsed == 0.0:
			panel.hide()
		else:
			create_tween().tween_property(panel, "modulate:a", 0.0, 1.2).set_trans(Tween.TRANS_SINE)
	if cleared:
		set_physics_process(false)
		return
	elapsed += delta
	var age := fposmod(elapsed - FIRST_GUST, PERIOD)
	var center: Vector2 = hero.body_rect().get_center()
	veil.set_shader_parameter("eye", to_local(center) + extent * 0.5)
	veil.set_shader_parameter("radius", fog_reveal_radius_px())
	veil.set_shader_parameter("wave", age * 220.0)
	veil.set_shader_parameter("breath", _breath())
