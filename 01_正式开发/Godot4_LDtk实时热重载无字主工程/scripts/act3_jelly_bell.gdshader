shader_type canvas_item;
render_mode unshaded;

// 正交投影。一个采样格对应场景的 1px，光向、伞瓣和反光都在曲面上计算。
uniform float phase;
uniform float squeeze;
uniform float drift;
uniform float opacity = 1.0;
uniform bool dormant;
uniform vec4 shade : source_color;
uniform vec4 body : source_color;
uniform vec4 light : source_color;
uniform vec4 edge : source_color;

vec3 ramp(float v) {
	if (v < 0.18) return shade.rgb;
	if (v < 0.39) return mix(shade.rgb,body.rgb,0.5);
	if (v < 0.59) return body.rgb;
	if (v < 0.81) return mix(body.rgb,light.rgb,0.45);
	if (v < 0.94) return light.rgb;
	return mix(light.rgb,vec3(1.0),0.7);
}

void fragment(){
	vec2 p = floor(UV * 96.0) - vec2(48.0);
	float pulse = squeeze;
	float w = 28.0 - 5.0*pulse;
	float h = 21.0 + 3.0*pulse;
	p.y += 2.0*pulse;
	float r = length(p*vec2(0.93,1.1));
	vec4 ink = vec4(body.rgb,0.48*pow(max(0.0,1.0-r/47.0),2.0));
	// 触须悬于伞缘前后两圈，水流的弯曲从根部向末端传递。
	if (p.y >= -3.0 && p.y < 40.0 && abs(p.x) < 38.0) {
		for (int i=0; i<11; i++) {
			float k = float(i)-5.0;
			float a = k*0.26;
			float z = cos(a);
			float len = 19.0+z*9.0+cos(k*2.5)*7.0 + 4.0*pulse;
			float t = max(0.0,p.y/len);
			if (t>1.0) continue;
			float bend = sin(phase*1.3 + k*1.7 - t*4.2);
			float x = w*0.87*sin(a)*(1.0-0.3*t) + (7.0*bend+drift)*t;
			float dx = abs(p.x-round(x));
			float width = (mod(k,2.0)==0.0 ? 1.7 : 0.9)*(1.0-t*0.68);
			if (t>0.91) width += 0.8;
			if (dx<=width+0.7) ink = vec4(shade.rgb,0.84);
			if (dx<=width) {
				vec3 strand = ramp(0.31 + 0.38*z - 0.31*t + 0.16*bend);
				if (t>0.93 || fract(t*1.4-phase*0.18+0.4*k)<0.085) strand = edge.rgb;
				ink = vec4(strand,1.0);
			}
		}
	}
	// 伞下的褶边位于触须前方。
	float u = p.x / w;
	float lip = 2.0 + 3.0*sqrt(max(0.0,1.0-u*u)) + 1.4*cos(u*15.7);
	if (abs(u)<1.0 && p.y<=lip+3.0 && p.y>0.0) {
		ink = vec4(p.y<=lip+2.0 ? shade.rgb : body.rgb,1.0);
		if (p.y>lip+1.0 && mod(p.x+3.0,6.0)<2.0) ink = vec4(edge.rgb,1.0);
	}
	// 光线与椭球正面的交点。经线随曲面弯曲，窄高光沿外壳移动。
	vec2 q = vec2(u, (p.y-2.0)/h);
	float zz = 1.0-dot(q,q);
	if (zz>=0.0 && p.y<=lip) {
		float z = sqrt(zz);
		vec3 n = normalize(vec3(q.x, q.y*w/h, z));
		float lon = atan(q.x,max(0.001,z));
		float groove = cos(lon*12.0+0.24*sin(phase));
		vec3 sun = normalize(vec3(-0.52,-0.78,0.45));
		float v = dot(n,sun)*0.5+0.29 + groove*0.09;
		v += 0.28*max(0.0,q.y+0.3);
		vec3 c = ramp(v);
		if (groove > 0.88 && q.y > -0.88) c = mix(c,light.rgb,0.53);
		if (z<0.34) c = light.rgb;
		if (z<0.22 || p.y>lip-1.2) c = edge.rgb;
		if (p.y>lip-3.0 && p.y<=lip-1.2) c = shade.rgb;
		vec3 spec = normalize(vec3(-0.46+0.08*sin(phase),-0.73,0.49));
		if (dot(n,spec)>0.982 || dot(n,normalize(vec3(0.63,-0.68,0.35)))>0.994)
			c = vec3(0.94,1.0,1.0);
		// 体内的发光核藏在两道眼睑间，虚弱时闭合。
		vec2 eye = vec2(p.x-round(drift*-0.18),p.y+4.0);
		float eyelid = abs(eye.y)+floor(abs(eye.x)*0.52);
		if (dormant) eyelid += abs(eye.y)*1.8;
		if (eyelid<7.0) c = light.rgb;
		if (eyelid<6.0) c = shade.rgb*0.48;
		if (!dormant && eyelid<4.5) {
			c = edge.rgb;
			if (abs(eye.x)<=1.0 && abs(eye.y)<=3.0) c = shade.rgb;
			if (eye.x==-1.0 && eye.y==-2.0) c = vec3(1.0);
		}
		if (dormant && abs(eye.x)<7.0 && eye.y==1.0-floor(abs(eye.x)*0.33)) c = light.rgb;
		ink = vec4(c,1.0);
	}
	COLOR = vec4(ink.rgb, ink.a*opacity);
}
