extends Node2D

const PERIOD := 2.6
const GUST := 2.4
const NEAR_RADIUS := 28.0
const VEIL := """
shader_type canvas_item;
render_mode unshaded;
uniform vec2 extent;
uniform vec2 eye;
uniform float radius;
uniform float phase;
uniform float breath;
uniform vec4 soot : source_color = vec4(0.02353, 0.03529, 0.06275, 1.0);

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
void fragment() {
	vec2 p = floor(UV * extent);
	float wisp = sin(p.y * 0.095 + sin(p.x * 0.032 - phase * 4.0));
	float edge = length(p - eye) + wisp * 2.0;
	float cover = smoothstep(radius - 4.0, radius + 5.0, edge);
	float front = phase * (extent.x + 160.0) - 80.0;
	float sweep = 1.0 - smoothstep(8.0, 92.0, abs(p.x - front));
	vec2 stream = vec2(p.x - front, p.y + floor(wisp * 2.0));
	float row = floor(stream.y / 9.0);
	float dash = step(mod(stream.x + grain(vec2(row, 1.0)) * 91.0, 61.0), 11.0);
	dash *= step(mod(stream.y, 9.0), 0.1) * breath;
	float puff = sweep * breath * (0.06 + 0.10 * grain(floor(p / 5.0)));
	vec3 ink = soot.rgb * (1.0 + 0.12 * wisp);
	float mist = cover * (0.991 - 0.20 * breath);
	float light = clamp(dash * (0.14 + sweep * 0.45) + puff, 0.0, 1.0);
	COLOR = vec4(mix(ink, vec3(0.33, 0.63, 0.65), light / max(0.001, mist + light)), max(mist, light));
}
"""

var hero: Node2D
var veil := ShaderMaterial.new()
var extent: Vector2
var elapsed := 0.0

static func configure(_pos: Vector2, size: Vector2, _fields: Dictionary, player: Node2D, _room: Node2D) -> Node2D:
	var fog := new()
	fog.hero = player
	fog.extent = size
	fog.z_index = 90
	var shader := Shader.new()
	shader.code = VEIL
	fog.veil.shader = shader
	var panel := ColorRect.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = -size * 0.5
	panel.size = size
	panel.material = fog.veil
	fog.add_child(panel)
	fog.veil.set_shader_parameter("extent", size)
	fog.veil.set_shader_parameter("radius", NEAR_RADIUS)
	return fog

func is_wind_gust_active() -> bool:
	return elapsed >= PERIOD and fposmod(elapsed - PERIOD, PERIOD) < GUST

func _breath() -> float:
	if not is_wind_gust_active():
		return 0.0
	var age := fposmod(elapsed - PERIOD, PERIOD)
	return smoothstep(0.0, 0.70, age) * (1.0 - smoothstep(1.70, GUST, age))

func fog_reveal_radius_px() -> float:
	return lerpf(NEAR_RADIUS, maxf(NEAR_RADIUS, extent.length() * 0.60), _breath())

func _physics_process(delta: float) -> void:
	elapsed += delta
	var center: Vector2 = hero.body_rect().get_center()
	veil.set_shader_parameter("eye", to_local(center) + extent * 0.5)
	veil.set_shader_parameter("radius", fog_reveal_radius_px())
	veil.set_shader_parameter("phase", fposmod(elapsed - PERIOD, PERIOD) / GUST)
	veil.set_shader_parameter("breath", _breath())
