shader_type canvas_item;
render_mode unshaded;
uniform bool solid_wall = false;
varying vec2 map_pixel;

void vertex() {
	map_pixel = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 pixel = floor(map_pixel);
	vec2 edge = mod(pixel, 16.0);
	vec2 block = mod(pixel, 64.0);
	vec3 face = solid_wall ? vec3(0.40, 0.44, 0.58) : vec3(0.22, 0.25, 0.35);
	face += mod(dot(floor(pixel / 16.0), vec2(1.0)), 2.0) * 0.012;
	if (edge.x == 1.0 || edge.y == 1.0) {
		face += solid_wall ? 0.065 : 0.018;
	}
	if (edge.x == 0.0 || edge.y == 0.0) {
		face *= (block.x == 0.0 || block.y == 0.0) ? 0.55 : 0.74;
	}
	COLOR = vec4(face, COLOR.a);
}
