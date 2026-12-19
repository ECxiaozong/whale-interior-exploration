shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Compatibility viewport channels: R ramp index, G optical depth, B wraith glow.
uniform bool bone;
uniform bool wraith;
uniform float phase;
uniform float arch = 1.0;
uniform float gape;
uniform float turn;
uniform float fog;
uniform float focus_depth;
uniform int stage = 3;
uniform vec2 eye_center;
varying vec3 rest;
varying vec4 tissue;

vec3 spine(vec3 p) {
	if (!wraith && !bone) {
		float t = smoothstep(-3.0,52.0,p.x);
		float w = phase + 4.8*(1.0-t);
		float curl = smoothstep(26.0,53.0,p.x);
		float fluke = max(0.0,p.x-50.0);
		p.y += (arch-1.0)*10.0*t + (3.8-2.2*turn)*t*t*sin(w);
		p.z += (4.5-2.0*turn)*t*t*sin(w);
		p.x -= turn*(6.0*curl + 1.19*fluke);
		p.z += turn*(-6.0*t + 42.0*curl + 0.89*fluke);
		p.y += turn*(20.0*t + 12.0*curl - 0.27*max(p.y-6.0,0.0)*curl);
		return p;
	}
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

// The breach banks to port. Evaluate the bend at each fin root, so the
// blades rotate with the shoulder instead of following the tail stroke.
vec3 lunge(vec3 p, vec3 origin, vec2 weights, float sweep) {
	float fin = weights.x;
	float shoulder = origin.x-sweep;
	float lift = gape*(1.0-weights.y)*(1.0-smoothstep(-45.0,-24.0,origin.x));
	p.xy += vec2(-5.5,5.0)*lift;
	p.y -= turn*max(0.0,p.y-8.0)*0.30*(1.0-smoothstep(-16.0,-2.0,shoulder));
	p.z *= 1.0-0.28*turn*smoothstep(4.0,18.0,origin.y);

	float side = sign(p.z);
	p.x += turn*fin*(3.0-4.0*side);
	p.z *= 1.0-0.245*turn*fin;
	p.y += turn*(smoothstep(-8.0,8.0,shoulder)*(1.0-fin) + 3.4*fin*fin);
	float bank = smoothstep(-26.0,4.0,shoulder)*(1.0-smoothstep(8.0,39.0,shoulder));
	p.z += turn*bank*(12.0+0.76*clamp(p.y,-6.0,20.0))*(1.0-fin);
	p.y += turn*fin*(22.0-2.2*side+1.6*(1.0-fin));

	float ridge = smoothstep(6.0,22.0,origin.y);
	p.y += turn*ridge*((1.60-0.086*sweep)*sweep-3.0*smoothstep(-13.0,2.0,shoulder));
	float crest = turn*smoothstep(8.0,26.0,origin.y)*smoothstep(-38.0,-15.0,shoulder);
	crest *= 1.0-smoothstep(0.0,14.0,shoulder);
	p.xy -= vec2(10.0,3.5)*crest;
	p.x -= 0.22*turn*ridge*sweep;
	p.y -= turn*0.32*max(0.0,p.y-11.0)*smoothstep(-8.0,12.0,p.x)*(1.0-smoothstep(24.0,41.0,p.x));
	return p;
}

void vertex() {
	rest = VERTEX;
	tissue = COLOR;
	vec3 p = bone ? VERTEX : mix(VERTEX, CUSTOM0.xyz, gape);
	vec3 n = bone ? NORMAL : normalize(mix(NORMAL, CUSTOM1.xyz, gape));
	// Circular easing of the bite, anchored at the cheek.
	vec2 d = p.xy - (wraith || bone ? vec2(-2.0,0.0) : vec2(-8.0,-9.0));
	p.xy += d * (0.45*gape*(1.0-gape)*COLOR.b);
	if (!bone) {
		if (wraith) {
			p.y -= turn*0.7*max(0.0,p.y-11.0)*smoothstep(-8.0,12.0,p.x)*(1.0-smoothstep(24.0,41.0,p.x));
			p.y += COLOR.g * (turn * (5.0+2.0*sign(p.z)) + 3.4*sin(phase+0.22*sign(p.z)));
		} else {
			p = lunge(p, VERTEX, COLOR.gb, UV.x);
			p.y += COLOR.g * 3.4*sin(phase+0.22*sign(p.z));
		}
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
		// Large unbroken planes. Ink follows rest space even through the turn.
		vec2 eye = (rest.xy-eye_center)/vec2(2.82-0.27*turn,2.95-0.53*turn);
		float radius = length(eye);
		float pupil = max(0.077,0.65*max(fwidth(eye.y),fwidth(eye.x)));
		float side = (VIEW_MATRIX*MODEL_MATRIX*vec4(0.0,0.0,rest.z,0.0)).z;
		value = 4.0;
		if (UV.y > 1.5) {
			float arc = rest.x + 2.1*sin(throat*3.14159) - 8.5*throat;
			value = 0.0;
			if (gape > 0.22) {
				if (arc < -32.4) { value = 1.0; }
				if (arc < -37.4) { value = 2.0; }
				if (arc < -39.0) { value = 1.0; }
				if (arc < -42.8) { value = 2.0; }
			}
		} else if (UV.y > 0.5) {
			// The far row sits behind the stretched cheek in profile.
			if (side < -1.0) { discard; }
			value = 6.0;
		} else if (oral > 0.38) {
			value = 1.0;
		} else if (abs(rest.z)>13.0 && radius < 1.26) {
			float angle = atan(eye.y,eye.x);
			float ring = radius + 0.036*sin(5.0*angle+radius*13.0);
			if (length(eye+vec2(0.12,0.10)) < pupil) { value = 7.0; }
			else if (radius < 0.93) { value = 0.0; }
			else if (ring < 1.02 || abs(ring-1.12)<0.032) { value = 2.0; }
			else { value = 3.0; }
		} else if (tissue.g > 0.15 && side < 0.0) {
			value = 1.0;
		} else {
			if (n.y < -0.9 && rest.y < -10.0) { value = 3.0; }
			vec2 a = rest.xy;
			if (tissue.g>0.08) {
				a = vec2(rest.x+0.19*rest.y+6.1,rest.y+14.0);
			} else if (rest.x > 47.0) {
				a = vec2(rest.x-0.32*rest.y-52.0,rest.y-8.0);
			} else {
				a = vec2(rest.y+0.58*rest.x-15.5,rest.x-0.6);
				a = mix(a,vec2(rest.y+0.35*rest.x-13.5,rest.x+9.5),turn);
				if (rest.x>24.0) {
					a = vec2((rest.y-0.1*rest.x+4.8)*2.0,(rest.x-42.0)*0.72);
				}
			}
			if (dot(a*a,vec2(0.14,0.058)) < 1.0 && cos(a.x*4.7+0.024*a.y*a.y)>0.62+0.064*abs(a.y)) { value = 2.0; }
		}
	}
	float ember = smoothstep(0.0,0.68,tissue.g);
	ember = max(ember,smoothstep(6.0,10.0,rest.y+0.44*rest.x-9.0)*smoothstep(-14.0,-7.0,rest.x)*(1.0-smoothstep(27.0,35.0,rest.x)));
	ember = max(ember,smoothstep(10.5,17.5,-rest.y)*smoothstep(-16.0,0.0,rest.x)*(1.0-throat));
	ember = max(ember,smoothstep(30.0,38.0,rest.y)*smoothstep(42.0,46.0,rest.x));
	float key = stage == 1 ? lightness*0.5+0.5 : value/8.0;
	float persp = step(0.1, abs(focus_depth - 160.0));
	float depth = fog * mix(0.84, clamp(0.16 + 0.84 * smoothstep(-8.0, 96.0, -VERTEX.z - focus_depth), 0.0, 1.0), max(turn, persp));
	ALBEDO = vec3(key,depth,0.03125);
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
