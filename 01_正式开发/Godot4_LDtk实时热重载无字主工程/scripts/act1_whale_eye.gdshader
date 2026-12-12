shader_type canvas_item;
render_mode unshaded;

uniform vec2 gaze;
uniform float blink;
uniform float phase;

void fragment() {
	vec2 p = floor(UV * vec2(48.0, 32.0)) - vec2(24.0, 16.0);
	float x = abs(p.x);
	float y = p.y - 0.3 + 0.005 * p.x * p.x;
	// 眼眶贴住岩壁，眼睑在原位合拢，裁住转到边缘的虹膜。
	float lid = 7.0 * max(0.0, 1.0 - pow(x / 17.0, 1.95)) * (1.0 - blink);
	float rim = abs(y) - lid;
	float fold = abs(y + 1.0) - max(0.0, 1.0 - pow(x / 20.0, 1.75)) * 10.0;
	vec3 dark = vec3(0.035, 0.065, 0.139);
	vec4 ink = vec4(0.0);
	if (x < 21.0 && fold < 3.0) {
		vec3 c = vec3(0.060, 0.093, 0.17);
		if (fold < 1.0) c = vec3(0.138, 0.207, 0.28);
		if (fold < 0.0) c = vec3(0.097, 0.136, 0.225);
		if (fold < -1.0) c = dark;
		if (fold >= 0.0 && fold < 1.0 && y < 0.0 && x < 14.0) c = vec3(0.25, 0.37, 0.42);
		if (x < 18.0 && rim < 2.0) {
			c = y > 0.0 ? vec3(0.23, 0.31, 0.39) : vec3(0.19, 0.26, 0.32);
			if (rim < 1.0) c = dark;
		}
		if (rim < 0.0 && x < 17.0) {
			// 角膜保持固定受光，侧望时虹膜略微变窄。
			vec2 q = p / vec2(17.0, 10.0);
			float z = sqrt(max(0.0, 1.0 - dot(q, q)));
			vec3 n = normalize(vec3(q.x, q.y * 1.7, z));
			float l = dot(n, normalize(vec3(-0.52, -0.76, 0.62)));
			c = l < 0.15 ? vec3(0.16, 0.26, 0.36) : (l < 0.51 ? vec3(0.31, 0.44, 0.52) : vec3(0.41, 0.56, 0.58));
			vec2 iris = p - round(gaze * vec2(8.0, 3.0));
			iris.x *= 1.0 + abs(gaze.x) * 0.18;
			float r = length(iris);
			if (r < 6.6) c = dark;
			if (r < 5.6) {
				float stripe = cos(atan(iris.y, iris.x + 0.001) * 13.0);
				c = iris.y < 0.0 ? vec3(0.083, 0.34, 0.39) : vec3(0.15, 0.64, 0.59);
				if (stripe > 0.55) c += vec3(0.11, 0.1, 0.045);
				if (r > 4.6 && iris.y > 0.0) c = vec3(0.48, 0.86, 0.73);
			}
			if (r < 3.4 + 0.42 * sin(phase * 2.0)) c = vec3(0.04, 0.08, 0.165);
			if (y < -lid + 1.4) c *= 0.58;
			if (length(iris + vec2(1.6, 1.5)) < 1.22) c = vec3(0.85, 0.97, 0.91);
			if (length(iris - vec2(2.0)) < 0.7) c = vec3(0.42, 0.77, 0.75);
			if (l > 0.984) c = mix(c, vec3(0.74, 0.83, 0.84), 0.5);
		}
		ink = vec4(c, 1.0);
	}
	COLOR = ink;
}
