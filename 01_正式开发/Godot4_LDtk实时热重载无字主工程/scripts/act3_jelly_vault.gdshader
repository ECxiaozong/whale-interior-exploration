shader_type canvas_item;
render_mode unshaded;

// 以控制器的范围为画布，整像素绘制成对鲸肋与肺腔透光膜。
uniform vec2 extent;
uniform float phase;
uniform float flare;
uniform vec2 focus;

float noise_at(vec2 id) {
	return fract(sin(dot(id,vec2(45.31,87.14)))*13742.27);
}

void fragment() {
	vec2 p = floor(UV*extent);
	vec2 uv = p/extent;
	float x = abs(uv.x-0.5);
	float y = uv.y;
	float fan = (uv.x-0.5)/(0.75+y);
	float beam = max(0.0,1.0-abs(fan-0.06)/0.34);
	float streak = sin(52.0*fan+0.5*phase)+sin(73.0*fan-0.24*phase)+sin(165.0*fan);
	float mist = beam*max(0.0,1.05-y)*floor(7.0+streak*1.6)/9.0;
	vec3 c = mix(vec3(0.023,0.058,0.129),vec3(0.043,0.43,0.54),mist);
	float alpha = 0.67;
	// 三重肋拱，内侧骨釉和骨节留有逆光。侧壁保留原场景的透视空隙。
	for(int i=0;i<3;i++){
		float k = float(i);
		float t = clamp((y+0.10-0.145*k)*1.01,0.0,1.0);
		float arc = (0.45-0.083*k)*sqrt(max(0.0,1.0-(t-1.0)*(t-1.0)));
		float d = (x-arc)*extent.x;
		float s = fract((x+y)*11.0+k*0.26);
		float thickness = 6.0+9.0*y+1.2*cos(s*6.283);
		if (t>0.0 && abs(d)<thickness) {
			float bevel = (d/thickness+1.0)*0.5;
			float f = bevel<0.13 ? 0.92 : (bevel<0.32 ? 0.54 : (bevel<0.68 ? 0.24 : 0.08));
			if(s<0.055) f*=0.34;
			c = mix(vec3(0.018,0.039,0.11),vec3(0.127,0.42,0.52),f*(1.0-0.19*k)*(1.0-0.52*y));
			alpha=0.93;
		}
		if (t>0.0 && abs(d+thickness+4.0)<0.85) c+=vec3(0.05,0.14,0.16);
	}
	// 细长的悬垂神经与稀疏磷光。避开中间的战斗区。
	float column = floor(x*75.0);
	float root = noise_at(vec2(column,1.5));
	float tip = floor((0.08+root*root*0.55)*extent.y);
	float stem = abs(fract(x*75.0)-0.5);
	if(x>0.21 && root>0.35 && p.y<tip && stem<0.10) {
		c = mix(c,vec3(0.025,0.11,0.19),0.78);
		if (mod(p.y+column,13.0)<1.0) c+=vec3(0.06,0.20,0.24);
	}
	if(x>0.21 && root>0.39 && abs(p.y-tip)<2.0 && stem<0.25)
		c = vec3(0.18,0.52,0.61)*(0.83+0.17*sin(phase*2.0+column));
	// 远处的肺泡群沿两侧肋拱浮动，保持中部轮廓干净。
	if (x>0.14 && x<0.43) {
		vec2 grid = vec2(38.0,61.0);
		vec2 drift = p+vec2(2.0*sin(phase*0.6),phase*2.0);
		drift.y += floor(54.0*noise_at(vec2(floor(drift.x/grid.x), 9.0)));
		vec2 slot = floor(drift/grid);
		float id = noise_at(slot);
		vec2 b = floor(mod(drift,grid))-vec2(18.0,22.0);
		b.x += floor(12.0*(id-0.5));
		b.y += floor(17.0*(noise_at(slot.yx+3.0)-0.5));
		float size = floor(4.0+noise_at(slot.yx+2.0)*6.0);
		float mask = length(vec2(b.x,1.32*b.y));
		if(id>0.63 && mask < size && b.y<1.0) {
			float lit = mask>size-1.4 || b.y==0.0 ? 0.37 : 0.14;
			c = mix(c,vec3(0.35,0.58,0.80),lit);
		}
		if(id>0.63 && b.y>0.0 && b.y<size*1.4 && abs(b.x)<size-1.0
			&& mod(b.x+round(sin(b.y*0.45+phase)),4.0)<1.0)
			c += vec3(0.018,0.065,0.10);
	}
	vec2 wake = vec2(p.x+3.0*sin(phase*0.5+y*7.0),p.y+phase*5.0);
	vec2 cell = floor(wake/17.0);
	float spark = noise_at(cell);
	if(spark>0.57 && length(mod(wake,17.0)-vec2(spark,noise_at(cell.yx))*15.0)<1.0)
		c+=vec3(0.25,0.51,0.55)*spark;
	c+=vec3(0.17,0.09,0.3)*pow(max(0.0,1.0-length(p-focus)/86.0),2.0)*flare;
	COLOR=vec4(c,alpha);
}
