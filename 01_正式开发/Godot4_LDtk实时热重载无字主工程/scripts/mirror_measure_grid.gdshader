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
	// Preserve the 16 px measuring grid. The two tones repeat in both lanes
	// so matching columns can be read even while the camera is scrolling.
	float phase = mod(dot(floor(pixel / 16.0), vec2(1.0)), 2.0);
	vec3 face = solid_wall
		? mix(vec3(0.29, 0.49, 0.55), vec3(0.37, 0.41, 0.61), phase)
		: mix(vec3(0.105, 0.175, 0.25), vec3(0.14, 0.16, 0.265), phase);
	if (edge.x == 1.0 || edge.y == 1.0) {
		face += solid_wall ? 0.085 : 0.018;
	}
	if (edge.x == 15.0 || edge.y == 15.0) {
		face *= solid_wall ? 0.85 : 0.96;
	}
	if (edge.x == 0.0 || edge.y == 0.0) {
		face *= (block.x == 0.0 || block.y == 0.0) ? 0.52 : 0.78;
	}
	COLOR = vec4(face, COLOR.a);
}
