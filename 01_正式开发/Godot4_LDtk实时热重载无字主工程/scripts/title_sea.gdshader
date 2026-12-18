shader_type canvas_item;

// World coordinates include a small overscan for camera impulses.
uniform float seconds;
void fragment() {
	vec2 p = floor(UV * vec2(528.0, 540.0)) - vec2(8.0, 0.0);
	float y = p.y;
	float x = p.x + y * 0.43;
	float crest = sin(x * 0.073 + seconds) + sin(x * 0.21 - seconds * 1.45);
	float sun = exp(-pow(abs(x - 392.0) / 148.0, 2.0));
	float band = sin(0.064 * x + 0.55 * crest) + 0.5 * sin(0.147 * x - seconds * 0.72);
	float level = y + 34.0 * sin(x * 0.016) - sun * (55.0 + 14.0 * band);
	vec3 water = mix(vec3(22,62,108), vec3(11,33,66), smoothstep(0.0, 244.0, level));
	water = mix(water, vec3(6,17,38), smoothstep(250.0, 474.0, level));
	water = mix(water, vec3(4,7,18), smoothstep(457.0, 540.0, y));
	float light = sun * (1.0 - smoothstep(0.0, 410.0, y));
	water += vec3(8,30,40) * light * (1.1 + 0.34 * band);
	float a = sin(p.x * 0.056 + y * 0.44 + seconds + crest);
	float b = sin(p.x * 0.091 - y * 0.65 - seconds * 0.84);
	float foam = 1.0 - smoothstep(0.04, 0.28, abs(a + b + 0.24 * crest));
	float lip = 1.0 - smoothstep(0.2, 2.5, abs(y - 13.0 - crest));
	water += vec3(54,86,84) * sun * (lip + foam * exp(-abs(y - 12.0) / 17.0));
	COLOR = vec4(floor(water) / 255.0, 1.0);
}
