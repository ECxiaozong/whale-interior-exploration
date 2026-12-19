shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Compatibility viewport channels: R ramp index, G optical depth, B dorsal light.
uniform bool bone;
uniform bool wraith;
uniform float phase;
uniform float arch = 1.0;
uniform float gape;
uniform float turn;
uniform float fog;
uniform float focus_depth;
uniform int stage = 3;
varying vec3 rest;
varying vec4 tissue;

vec3 spine(vec3 p) {
	float t = smoothstep(-3.0,51.0,p.x);
	float w = phase + 5.7*(1.0-t);
	p.y += (arch-1.0)*13.0*t + 5.6*t*t*(sin(w)-0.7*sin(5.7*(1.0-t)));
	p.z += 5.0*t*t*sin(w+0.64);
	float b = smoothstep(0.0,27.0,p.x);
	float c = smoothstep(26.0,48.0,p.x);
	p.y += turn*max(0.0,-p.z)*smoothstep(46.0,64.0,p.x)*0.92;
	p.y *= 1.0 + turn * 0.6*b*(1.0-c);
	p.z += turn * (-37.0*b + 64.0*c);
	p.y += turn * (3.0*b + 62.0*c);
	p.x += turn * (50.0*b + 23.0*c);
	return p;
}

void vertex() {
	rest = VERTEX;
	tissue = COLOR;
	vec3 p = bone ? VERTEX : mix(VERTEX, CUSTOM0.xyz, gape);
	vec3 n = bone ? NORMAL : normalize(mix(NORMAL, CUSTOM1.xyz, gape));
	// Circular easing of the 52-degree bite, anchored at the cheek.
	vec2 d = p.xy - vec2(-2.0,0.0);
	p.xy += d * (0.45*gape*(1.0-gape)*COLOR.b);
	if (!bone) {
		p.y -= turn*0.7*max(0.0,p.y-11.0)*smoothstep(-8.0,12.0,p.x)*(1.0-smoothstep(24.0,41.0,p.x));
		p.y += COLOR.g * (turn * (5.0+2.0*sign(p.z)) + 3.4*sin(phase+0.22*sign(p.z)));
		p.z += sign(p.z)*COLOR.g*2.7*sin(phase);
	}
	// Bend each swept appendage with the vertebra at its root.
	float sweep = bone ? 0.0 : UV.x;
	p.x -= sweep;
	vec3 axis = abs(n.y) < 0.95 ? vec3(0,1,0) : vec3(1,0,0);
	vec3 u = normalize(cross(n,axis))*0.05;
	vec3 v = cross(n,u);
	vec3 bent = spine(p);
	NORMAL = normalize(cross(spine(p+u)-bent,spine(p+v)-bent));
	bent.x += sweep;
	VERTEX = bent;
	// Reverse Z. In cutaway mode retain hull coverage at the far plane.
	// The bones still resolve against one another in the real depth buffer.
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(bent,1.0);
	if (wraith) {
		float distance_z = -(MODELVIEW_MATRIX*vec4(bent,1.0)).z;
		POSITION.z = (CLIP_SPACE_FAR + 0.0022 - distance_z*0.000003) * POSITION.w;
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float lightness = dot(n,normalize(vec3(0.39,0.86,0.32)));
	float x = (rest.x+9.0)/3.8;
	float y = (rest.y-5.0+x*0.4)/2.18;
	float socket = abs(x)*0.56 + x*x*0.3 + pow(abs(y + 0.32*x*x),2.0);
	float oral = tissue.r;
	float throat = tissue.b;
	float l = lightness - 0.26*tissue.g + 0.026*sin(rest.x*0.39+rest.y*0.54);
	float value = l < -0.48 ? 1.0 : (l < 0.09 ? 2.0 : (l < 0.86 ? 3.0 : 4.0));
	if (stage == 3 && !bone && !wraith) {
		vec2 eye = (rest.xy-vec2(-24.0,5.5))/vec2(6.65,6.45);
		float radius = length(eye);
		float angle = atan(eye.y,eye.x);
		if (UV.y > 1.5) {
			// The stretched cheek has curved, receding palatal folds.
			float fold = rest.x + 1.4*sin(throat*3.14159);
			value = gape > 0.22 && sin(fold*0.76)>0.48 && fold < -17.0 ? 1.0 : 0.0;
		} else if (UV.y > 0.5) {
			value = 6.0;
		} else if (oral > 0.4) {
			value = oral < 0.85 ? 1.0 : 0.0;
		} else if (abs(rest.z)>11.0 && radius < 1.24) {
			float ring = radius + 0.044*sin(5.0*angle+radius*13.0);
			if (radius < 0.13) { value = 7.0; }
			else if (radius < 0.93) { value = 0.0; }
			else if (ring < 1.02 || (ring > 1.11 && sin(3.0*angle)>0.15)) { value = 1.0; }
			else { value = 3.0; }
		} else if (throat > 0.55) {
			value = n.y < -0.58 ? 1.0 : 2.0;
		} else if (tissue.g > 0.18 || (rest.x>0.0 && rest.x<10.0 && rest.y>11.0)) {
			float scratch = rest.x+rest.y*0.48;
			if (sin(scratch*3.6)>0.42 && tissue.g<0.58) { value = min(value,2.0); }
		}
	}
	float ember = smoothstep(0.0,0.68,tissue.g);
	ember = max(ember,smoothstep(6.0,10.0,rest.y+0.44*rest.x-9.0)*smoothstep(-14.0,-7.0,rest.x)*(1.0-smoothstep(27.0,35.0,rest.x)));
	ember = max(ember,smoothstep(10.5,17.5,-rest.y)*smoothstep(-16.0,0.0,rest.x)*(1.0-throat));
	ember = max(ember,smoothstep(30.0,38.0,rest.y)*smoothstep(42.0,46.0,rest.x));
	float key = stage == 1 ? lightness*0.5+0.5 : value/8.0;
	float persp = step(0.1, abs(focus_depth - 160.0));
	float depth = fog * mix(0.84, clamp(0.16 + 0.84 * smoothstep(-8.0, 96.0, -VERTEX.z - focus_depth), 0.0, 1.0), max(turn, persp));
	float dorsal = UV.y < 0.5 && value < 6.0 && n.y > 0.25 && rest.y > 0.0 && throat < 0.1 && oral < 0.1 ? n.y+0.35*n.x : 0.0;
	ALBEDO = vec3(key,depth,clamp(dorsal,0.03125,1.0));
	if (wraith) { ALBEDO = vec3(0.0,depth,ember); }
	if (bone) {
		float age = UV.y;
		float shade = 0.91 + 0.34*n.y + 0.09*n.z - age;
		if (UV.x < 1.5) {
			// The squamosal shelf undercuts the frontal shield.
			float fossa = length((rest.xy-vec2(-15.0,4.0))*vec2(0.12,0.15));
			shade = 0.63+0.34*n.y + 0.23*smoothstep(16.0,24.0,-rest.x);
			if (fossa < 1.0 && rest.x > -23.0) { shade = 0.39+0.19*n.y; }
			if (rest.y < 1.0) { shade = 0.28; }
			float stitch = rest.x + 20.0 - 0.029*pow(abs(rest.y-10.0),2.0);
			if (stitch < 0.0) { shade = rest.y > -3.0 ? 1.0 : 0.74; }
			if (abs(stitch)<0.61 && rest.y>6.0) { shade=0.47; }
			if (rest.x > -7.0 && rest.y < 6.0) { shade = 0.91; }
			if (socket < 0.92 && abs(rest.z)>4.0) { shade = -1.0; }
		}
		if (UV.x > 2.5 && (VIEW_MATRIX*MODEL_MATRIX*vec4(0.0,0.0,rest.z,0.0)).z < -1.0) { shade -= 0.42; }
		float band = shade < -0.8 ? 1.0 : (shade < 0.02 ? 2.0 : (shade < 0.26 ? 3.0 : (shade < 0.55 ? 4.0 : (shade < 0.85 ? 5.0 : 6.0))));
		ALBEDO = vec3(band/8.0,depth,0.0);
	}
}
