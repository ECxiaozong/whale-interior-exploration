shader_type canvas_item;
render_mode unshaded;

uniform vec4 artwork = vec4(0.,0.,1.,1.);
uniform bool slots;

void fragment() {
	// Keep the supplied drawing intact. Clip the editor surround in UV space only.
	vec2 p = UV * vec2(320.,180.);
	vec2 extent = artwork.zw / TEXTURE_PIXEL_SIZE;
	float width = 180. * extent.x / extent.y;
	float x = p.x / width;
	vec2 uv = artwork.xy + artwork.zw * vec2(min(x,0.998),UV.y);
	vec3 col = texture(TEXTURE, uv).rgb;
	vec3 deep = mix(vec3(.075,.208,.392), vec3(.021,.059,.175), UV.y);
	if (width < 319.0) {
		col = mix(col,deep,smoothstep(.86,1.,x));
	}
	if (slots) {
		col = mix(col,vec3(.008,.035,.132),.74);
	}
	COLOR = vec4(col, COLOR.a);
}
