shader_type canvas_item;

// World coordinates (528×540) with split-waterline sunny surface at y≈58 and deep-sea dread shift.
uniform float seconds;
uniform float dread = 0.0;

void fragment() {
	vec2 p = floor(UV * vec2(528.0, 540.0)) - vec2(8.0, 0.0);
	float y = p.y;
	float crest = 1.6 * sin(p.x * 0.068 + seconds * 1.7) + 0.9 * sin(p.x * 0.19 - seconds * 2.3);
	float surface_y = 58.0 + crest;
	vec3 col;
	if (y < surface_y) {
		float sky_t = clamp(y / 58.0, 0.0, 1.0);
		float band_t = floor(sky_t * 7.0) / 7.0;
		col = mix(vec3(54.0, 134.0, 184.0), vec3(164.0, 226.0, 238.0), band_t);
		float sun_glow = exp(-pow(abs(p.x - 392.0) / 118.0, 2.0));
		col += vec3(38.0, 44.0, 30.0) * sun_glow * (0.45 + 0.55 * sky_t);
		float cloud = sin(p.x * 0.032 + seconds * 0.18) + 0.6 * cos(p.x * 0.078 - y * 0.22);
		if (y > 14.0 && y < 38.0 && cloud > 0.95) {
			col = mix(col, vec3(214.0, 244.0, 248.0), 0.45);
		}
		col = mix(col, vec3(18.0, 44.0, 76.0), dread * 0.72);
	} else {
		float x = p.x + (y - 58.0) * 0.43;
		float sun = exp(-pow(abs(x - 392.0) / 148.0, 2.0)) * (1.0 - 0.55 * dread);
		float band = sin(0.064 * x + 0.55 * crest) + 0.5 * sin(0.147 * x - seconds * 0.72);
		float depth_y = y - surface_y;
		float level = depth_y + 28.0 * sin(x * 0.016) - sun * (44.0 + 12.0 * band);
		vec3 shallow = mix(vec3(26.0, 88.0, 138.0), vec3(12.0, 38.0, 74.0), dread * 0.65);
		vec3 mid_sea = mix(vec3(11.0, 33.0, 66.0), vec3(7.0, 19.0, 42.0), dread * 0.75);
		col = mix(shallow, mid_sea, smoothstep(0.0, 195.0, level));
		col = mix(col, vec3(6.0, 15.0, 34.0), smoothstep(190.0, 390.0, level));
		col = mix(col, vec3(4.0, 7.0, 18.0), smoothstep(385.0, 475.0, depth_y));
		float light = sun * (1.0 - smoothstep(0.0, 340.0, depth_y));
		col += vec3(10.0, 34.0, 46.0) * light * (1.05 + 0.32 * band);
		float a = sin(p.x * 0.056 + depth_y * 0.44 + seconds + crest);
		float b = sin(p.x * 0.091 - depth_y * 0.65 - seconds * 0.84);
		float foam = 1.0 - smoothstep(0.04, 0.26, abs(a + b + 0.24 * crest));
		float lip = 1.0 - smoothstep(0.0, 2.2, depth_y);
		col += vec3(78.0, 118.0, 120.0) * (0.45 + 0.55 * sun) * (lip * 1.15 + foam * exp(-depth_y / 14.0));
	}
	COLOR = vec4(max(vec3(4.0, 7.0, 18.0), floor(col)) / 255.0, 1.0);
}
