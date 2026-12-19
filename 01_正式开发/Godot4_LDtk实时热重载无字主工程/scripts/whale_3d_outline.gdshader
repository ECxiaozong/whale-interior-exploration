shader_type canvas_item;
render_mode unshaded;

uniform bool wraith;
uniform float phase;
uniform int stage = 3;
uniform vec4 outline_col : source_color;
uniform vec4 deep_shade : source_color;
uniform vec4 body_dark : source_color;
uniform vec4 body_mid : source_color;
uniform vec4 body_lit : source_color;
uniform vec4 rim_light : source_color;

vec3 ramp(int k) {
	if (k == 0) { return vec3(4.0, 7.0, 18.0) / 255.0; }
	if (k == 1) { return deep_shade.rgb; }
	if (k == 2) { return body_dark.rgb; }
	if (k == 3) { return body_mid.rgb; }
	if (k == 4) { return body_lit.rgb; }
	if (k == 6) { return vec3(118,145,176)/255.0; }
	if (k == 7) { return vec3(183,23,30)/255.0; }
	return rim_light.rgb;
}

vec3 bone_ink(int k) {
	if (k == 0) { return vec3(6,7,16)/255.0; }
	if (k == 1) { return vec3(9,8,18)/255.0; }
	if (k == 2) { return vec3(61,53,56)/255.0; }
	if (k == 3) { return vec3(113,80,78)/255.0; }
	if (k == 4) { return vec3(170,127,124)/255.0; }
	if (k == 5) { return vec3(223,208,207)/255.0; }
	return vec3(245,240,239)/255.0;
}

varying float visibility;

void vertex() {
	visibility = COLOR.a;
}

void fragment() {
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 dy = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
	vec4 p = texture(TEXTURE, UV);
	vec4 l = texture(TEXTURE, UV - dx);
	vec4 r = texture(TEXTURE, UV + dx);
	vec4 t = texture(TEXTURE, UV - dy);
	vec4 b = texture(TEXTURE, UV + dy);
	float touch = max(max(l.a, r.a), max(t.a, b.a));
	vec3 ink = outline_col.rgb;
	if (wraith) {
		ink = bone_ink(int(round(p.r*8.0)));
		if (p.b>0.28) {
			float fire = p.b+0.14*sin(floor(UV.x/TEXTURE_PIXEL_SIZE.x)*0.96+phase*2.0);
			ink = (fire>0.92 ? vec3(189,6,12) : vec3(112,6,8))/255.0;
		}
		if (p.a < 0.5) {
			float inner = touch;
			float outer = 0.0;
			for (int i=-2;i<=2;i++) {
				for (int j=-2;j<=2;j++) {
					if (i*i+j*j<=5) {
						float a = texture(TEXTURE,UV+float(i)*dx+float(j)*dy).a;
						outer = max(outer,a);
						if (i*i+j*j<=1) { inner = max(inner,a); }
					}
				}
			}
			vec2 cell = floor(UV/TEXTURE_PIXEL_SIZE);
			float wave = sin(0.83*cell.x+phase*2.0)+cos(1.36*cell.y-phase);
			float lick = 0.0;
			if (wave>0.05) {
				for (int i=3; i<=6; i++) {
					vec2 drift = UV - dx*float(i) + dy*sign(0.5-UV.y)*floor(float(i)*0.4);
					vec4 src = texture(TEXTURE,drift);
					if (src.b>0.3 && float(i)<3.5+wave*2.2) { lick = src.a; }
				}
			}
			touch = max(outer,lick);
			ink = (inner>0.5 ? vec3(112,6,8) : vec3(250,20,26))/255.0;
			if (wave< -0.64 || (inner>0.5 && wave>0.13)) { ink = vec3(189,6,12)/255.0; }
			if (outer<0.5) { ink = vec3(250,20,26)/255.0; }
		}
	} else if (p.a >= 0.5) {
		ink = ramp(int(round(p.r * 8.0)));
		if (stage == 0) {
			ink = deep_shade.rgb;
		} else if (stage == 1) {
			ink = mix(deep_shade.rgb, rim_light.rgb, p.r * p.r);
		} else if (stage == 3) {
			if (p.b > 0.4 && t.a < 0.5 && p.r > 0.25) {
				ink = rim_light.rgb;
			}
		}
	}
	// Fog also attenuates the ink on the outside of distant flukes.
	float depth = p.a >= 0.5 ? p.g : max(max(l.g*l.a,r.g*r.a),max(t.g*t.a,b.g*b.a));
	// Step toward water using the existing pens, even in the far field.
	if (!wraith && depth>0.13) {
		if (depth>0.60) {
			ink = p.r>0.28 && p.a>0.5 ? body_dark.rgb : deep_shade.rgb;
		} else if (p.a>0.5) {
			ink = p.r>0.38 && depth<0.19 ? body_mid.rgb : (p.r>0.15 ? body_dark.rgb : deep_shade.rgb);
		}
	}
	COLOR = vec4(ink,visibility*step(0.5,max(touch,p.a)));
}
