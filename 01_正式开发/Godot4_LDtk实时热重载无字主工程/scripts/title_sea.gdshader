shader_type canvas_item;

uniform float sea_height;
uniform float waterline;
uniform float seconds;
uniform float dread = 0.0;

void fragment() {
	vec2 p = floor(UV * vec2(528.0, sea_height)) - vec2(8.0, 0.0);
	float y = p.y;
	float crest = 1.6 * sin(p.x * 0.068 + seconds * 1.7) + 0.9 * sin(p.x * 0.19 - seconds * 2.3);
	float surface_y = waterline + crest;
	vec3 col;
	if (y < surface_y) {
		float h = floor(32.0*y/waterline)/32.0;
		col = mix(vec3(18,54,105), vec3(100,182,204),h);
		col = mix(col, vec3(255,198,154), smoothstep(0.52,1.0,h));
		float sun = length(p-vec2(125,119));
		col += vec3(75,44,20)*floor(9.0*exp(-sun/63.0))/9.0;
		if (sun < 22.0) { col = vec3(255,246,202); }
		vec2 cloud = vec2(p.x + seconds*1.8, floor(y/2.0));
		float mist = sin(cloud.x*0.035+cloud.y*0.47)+0.58*sin(cloud.x*0.08-cloud.y*0.56)
			+0.34*sin(cloud.x*0.17+cloud.y*0.18);
		if (mist > 1.13 && y>40.0 && y<151.0) {
			col = mix(col,vec3(255,237,208),0.25+0.28*h);
		}
		// Two rows of sea stacks behind the luminous surf.
		for (int i=0; i<2; i++) {
			float x = p.x+87.0*float(i);
			float ridge = sin(x*0.034)+0.47*cos(x*0.083)+0.16*sin(x*0.28);
			float edge = 166.0+float(i)*12.0+floor(ridge*10.0);
			if (y>edge) { col = mix(col,vec3(33,73,117),0.46+float(i)*0.32); }
		}
	} else {
		float x = p.x + (y - waterline) * 0.43;
		float sun = exp(-pow(abs(x - 285.0) / 148.0, 2.0)) * (1.0 - 0.55 * dread);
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
