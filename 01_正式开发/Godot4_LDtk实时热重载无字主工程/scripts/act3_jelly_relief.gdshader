shader_type canvas_item;
render_mode unshaded;
uniform vec2 gaze;
uniform float tick;
uniform float fires;
uniform float rise;

uniform float blink;

float grain(vec2 k) {
	return fract(sin(dot(k,vec2(41.23,16.13)))*12516.45);
}
void fragment(){
	// Relief carved around the boss's single iris. Coordinates in logical pixels.
	vec2 p=floor(UV*vec2(276.,208.))-vec2(138.,68.);
	float y=p.y;
	float x=abs(p.x);
	float a=atan(x,-y+0.001);
	float r=length(p);
	float h=grain(p);
	float f=fires/3.;
	float u=smoothstep(0.,0.36,rise);
	float vanish=smoothstep(0.33,0.62,rise);
	vec3 stone=vec3(.095,.195,.255);
	vec3 base=vec3(.052,.104,.18);
	vec3 metal=mix(vec3(.495,.392,.29),vec3(.95,.70,.41),f);
	vec3 edge=mix(vec3(.26,.53,.58),vec3(.52,.92,.82),f);
	vec3 vein=mix(vec3(.23,.38,.47),vec3(.52,.39,.78),f);
	vec3 hot=mix(vec3(.50,.89,.87),vec3(1.,.69,.96),f);
	vec3 c=base;
	float alpha=0.;
	// A corroded, punched bronze aureole with elongated compass rays.
	if(r<83.){
		alpha=.82*smoothstep(-68.,-52.,y);
		c=mix(base,stone,.23+floor(h*4.)*.06);
	}
	if(a<2.19 && y> -65.){
		float section=mod(a+.06545,.1309)-.06545;
		float spike=abs(section)*r;
		float span=mod(floor(a/.1309+.5),3.)==0.?17.:8.;
		if(r>68. && r<75.+span && y> -65. && spike<2.6*(1.-(r-68.)/(span+8.))){
			alpha=.87;c=spike<.7?metal:stone;
		}
		if(abs(r-66.)<2. || abs(r-62.)<.7 || abs(r-79.)<.58){
			alpha=.94;c=(r>66. && r<69.)?stone:metal*.84;
		}
		if(abs(r-73.)+spike<2.){c=metal;alpha=.93;}
	}
	// Sinuous paired arms. After the first offering, motion travels from root to tip.
	float sway=smoothstep(.0,1.,fires)*sin(tick*2.7 + y*.105);
	if(y>=4. && y<92.){
		for(int i=0;i<6;i++){
			float k=float(i);
			float t=(y-5.)/(80.-k*6.+6.*cos(k*2.7));
			if(t>1.)continue;
			float b=5.+8.*k+sin(6.4*t+k*1.46)*(3.+k)+t*(k*k*1.94-2.)+sway*5.*t;
			float d=x-round(b);
			float w=(3.7+cos(k*2.7))*(1.-t)+.6;
			if(abs(d)<w+1.7){
				c=base;alpha=1.;
				if(abs(d)<w+.4)c=d>0.?stone:vein;
				if(abs(d+w)<.75)c=edge*.88;
				if(abs(d)<1. && fract(t*4.-tick*.45+k)<.09 && fires>=1.)c=hot;
				if(t>.93)c=metal;
			}
		}
	}
	// Bell, crown, lobes and a double bevel.
	float q=x/57.;
	float lip=14.-5.*q*q+1.8*cos(q*19.);
	float top=6.-47.*sqrt(max(0.,1.-q*q));
	if(x<=57. && y>=top && y<=lip+4.){
		alpha=1.;
		float t=(y-top)/(lip-top);
		float rib=cos(asin(q)*12.+t*1.25);
		c=mix(stone,vein,.35+.23*floor(rib*2.)+.25*t);
		if(rib>.94)c=edge*.78;
		if(y<top+4.)c=base;
		if(y<top+2.)c=edge;
		if(y>lip-4.)c=base;
		if(y>lip-2.)c=metal;
		if(y>lip)c=stone;
		if(y>lip+2.)c=edge*.8;
		if(abs(y+20.-.012*x*x)<1. && x<41.)c=metal;
		if(abs(x-41.)+abs(y-1.)<3.)c=metal;
	}
	if(x+abs(y+42.)*.59<7.8){
		float gem=x+abs(y+42.)*.59;
		alpha=1.;c=gem>6.?metal:(gem>3.?base:edge);
	}
	// Fixed eyelids. Clamp the iris inside the carved almond.
	float lid=1.-pow(x/33.,1.44);
	float aperture=clamp((.76+f*.22+u*.34)*(1.-.97*blink),.02,1.22);
	float border=abs(y)-lid*14.*aperture;
	if(x<36. && border<4.){
		alpha=1.;
		c=border>2.?metal:base*.45;
		if(border<-.25){
			c=mix(edge*.78,hot,.80-abs(y)*.034);
			vec2 v=p-round(gaze*vec2(16.,6.))*(1.-u);
			float ir=length(v);
			if(ir<9.)c=base*.54;
			if(ir<7.8)c=vec3(.12,.54,.57);
			if(ir<6.5)c=vec3(.14,.87,.81);
			if(abs(v.x)*1.75+abs(v.y)*.6<4.9)c=base*.22;
			if(length(v+vec2(2.,3.))<1.85)c=vec3(.99,1.,1.);
			if(length(v-vec2(3.,2.))<1.0)c=hot;
		}
	}
	if(alpha>0.){
		c*=.88+floor(h*3.)*.055;
		if(h<.018 && abs(border)>5.)c*=.53;
		if(rise>0. && h<vanish && r<110.) c=base*.54;
		c+=hot*.72*u*exp(-r*.028);
		alpha*=1.-smoothstep(.42,.75,rise);
	}
	COLOR=vec4(c,alpha);
}
