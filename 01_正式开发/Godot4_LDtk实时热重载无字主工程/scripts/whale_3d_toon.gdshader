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
		// A short continuous curtain, tucked under the lip as the jaws close.
		if (!wraith && stage == 3) {
			p.y -= 4.1 * COLOR.a * smoothstep(0.08,0.65,gape);
		}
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
	float gum = tissue.a;
	float throat = tissue.b;
	if (oral > 0.57) { lightness = -0.82 + 0.11*lightness; }
	// Broad variation follows the skin, not the screen. No per-pixel noise.
	float ripple = 0.024*sin(0.27*rest.x+0.61*rest.y) + 0.016*sin(0.48*rest.x-0.31*rest.z);
	float l = lightness + ripple - 0.4*tissue.g - turn * 0.34*smoothstep(-6.0,6.0,rest.x) + 0.1 * min(n.y,0.0);
	if (turn > 0.5 && stage==3 && rest.y>2.0 && rest.x < -17.0 && abs(l-0.82)<0.021) {
		vec2 cell = mod(floor(FRAGCOORD.xy),2.0);
		l += (cell.x==cell.y ? -0.019 : 0.019);
	}
	float value = l < -0.23 ? 1.0 : (l < 0.39 ? 2.0 : (l < 0.82 ? 3.0 : (l < 1.035 ? 4.0 : 5.0)));
	if (stage == 3) {
		if (gape > 0.08 && gum > 0.085 && oral > 0.07 && !bone && !wraith) {
			// Keep the comb continuous across the lip, with square, dark ends.
			float plate = -rest.x - 0.52*abs(rest.z) + 2.5*gum;
			// At the fixed close camera, snap the short filaments to logical columns.
			float bar = turn>0.5 ? mod(floor(FRAGCOORD.x),3.0) : fract(plate*0.47)*3.0;
			value = bar<1.0 ? 0.0 : 2.0;
			if (gum<0.15 || gum>0.87 || rest.x < -43.5) { value = 1.0; }
			if (rest.x > -13.5) { value = fract(rest.z*0.36) < 0.45 ? 0.0 : 1.0; }
		} else if (oral > 0.51) {
			value = 0.0;
			if (gape>0.08 && turn>0.5) {
				float radius = length(vec2((rest.x+12.5)*0.88,rest.z));
				float band = abs(fract(radius/4.5)-0.5);
				if (radius>9.0 && radius<22.0 && band<0.11 && rest.z > -4.0+0.45*(radius-13.0)) { value = 1.0; }
			}
		} else if (abs(rest.z) > 10.0 && socket < 1.58) {
			value = socket < 0.79 ? 0.0 : 1.0;
		} else if (throat > 0.34) {
			float lon = atan(abs(rest.z), max(0.05,-rest.y+0.4)) / (PI*0.5);
			float fold = lon*6.4 + 0.33*sin(0.125*rest.x+0.6);
			value = min(value,2.0);
			if (lon < 0.60 + 0.21*throat && throat > 0.65) { value = 1.0; }
			if (fold>1.5 && fold<6.5 && rest.x > -39.0 && rest.x < -5.0) {
				value = abs(fold-round(fold))<0.19 ? 1.0 : 2.0;
			}
		}
	}
	if (stage == 3 && rest.y < 1.0 && oral < 0.51) {
		if (n.y < -0.34 && throat < 0.6) { value = 1.0; }
		if (n.y < -0.1 && n.z < 0.24 && tissue.g < 0.05) { value = 1.0; }
		if (throat > 0.22 && rest.x < 2.0) { value = min(value,2.0); }
	}
	if (stage == 3 && oral < 0.51 && gum<0.085) {
		if (oral > 0.075) { value = min(value,2.0); }
		if (abs(rest.z)>11.0 && rest.x > -13.0 && rest.x < 8.0 && rest.y < 5.6 - 0.055*(rest.x+9.0)*(rest.x+9.0)) {
			value = min(value,2.0);
		}
	}
	if (stage==3 && abs(rest.z)>11.0 && oral<0.05 && throat<0.2) {
		float suture = rest.y-9.0+0.043*pow(abs(rest.x+17.0),2.0);
		if (rest.x < -11.5 && rest.x > -29.0 && abs(suture)<0.57) { value = 3.0; }
	}
	// Two small worn patches on the melon, fixed to the original skin.
	if (stage==3 && turn>0.5 && rest.x < -27.0 && rest.z < -3.0 && rest.y>3.0) {
		vec2 a = (rest.xy+vec2(34.0,-10.0))*vec2(1.0,1.55);
		vec2 b = (rest.xy+vec2(39.0,-6.0))*vec2(1.3,1.9);
		float fleck = min(min(length(a),length(a+vec2(1.4,1.0))),length(b));
		if (fleck<0.64) { value = 2.0; }
		else if (fleck<1.04 && a.y>0.0) { value = 4.0; }
	}
	float ember = smoothstep(0.0,0.68,tissue.g);
	ember = max(ember,smoothstep(6.0,10.0,rest.y+0.44*rest.x-9.0)*smoothstep(-14.0,-7.0,rest.x)*(1.0-smoothstep(27.0,35.0,rest.x)));
	ember = max(ember,smoothstep(10.5,17.5,-rest.y)*smoothstep(-16.0,0.0,rest.x)*(1.0-throat));
	if(stage==3 && throat < 0.1 && oral<0.1 && rest.y > 6.0 && rest.x > 43.0) {
		value = max(value,rest.y > 0.56*(rest.x-48.0)+12.0 ? 3.0 : 2.0);
	}
	if (stage==3 && throat>0.56 && rest.x < -10.0 && oral < 0.4) {
		if (rest.y > -7.0 && n.y > -0.14) { value = 1.0; }
		if (turn>0.5 && rest.x>-36.0) {
			// Measure the folds down from the arched edge of the mandible.
			float lip = 1.0-6.5*smoothstep(18.0,38.0,-rest.x);
			float longitude = atan(lip-rest.y,max(0.5,abs(rest.z)));
			float groove = longitude*7.4;
			if (groove>0.15 && groove<4.45) {
				value = abs(groove-round(groove))<0.21 ? 1.0 : 2.0;
				if (groove<0.65 && rest.x > -33.0) { value = 3.0; }
			}
		}
	}
	ember = max(ember,smoothstep(30.0,38.0,rest.y)*smoothstep(42.0,46.0,rest.x));
	float key = stage == 1 ? lightness*0.5+0.5 : value/8.0;
	float depth = fog*mix(0.84, smoothstep(5.0,185.0,-VERTEX.z-focus_depth),turn);
	float dorsal = n.y > 0.25 && rest.y > 0.0 && throat < 0.1 && oral < 0.1 ? n.y+0.35*n.x : 0.0;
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
