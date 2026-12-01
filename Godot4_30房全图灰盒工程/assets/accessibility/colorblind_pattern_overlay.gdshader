shader_type canvas_item;

// The wall atlas stores the four material families in equal quadrants.
uniform float strength : hint_range(0.0, 1.0) = 1.0;
varying vec2 local_pixel;

void vertex() {
	local_pixel = VERTEX;
}

void fragment() {
	// COLOR already includes the texture and CanvasItem modulation.
	int material_kind = int(UV.x >= 0.5) + 2 * int(UV.y >= 0.5);
	// The smaller animated fluid atlas stores water above acid.
	if (TEXTURE_PIXEL_SIZE.x > 0.006) {
		material_kind = UV.y >= 0.5 ? 3 : 1;
	}
	vec2 p = mod(floor(local_pixel), 8.0);
	float stripe = mod(p.x + p.y, 8.0); // Bone: diagonal cut
	if (material_kind == 1) {
		stripe = length(p - vec2(3.5)) - 0.6; // Flesh: stipple
	} else if (material_kind == 2) {
		stripe = p.x; // Slick: vertical grooves
	} else if (material_kind == 3) {
		stripe = mod(p.y + abs(p.x - 4.0), 8.0); // Mucus: chevrons
	}
	float ink = 1.0 - step(2.0, stripe);
	vec3 mark = mix(vec3(0.04), vec3(0.98), 1.0 - step(1.0, stripe));
	COLOR.rgb = mix(COLOR.rgb, mark, strength * ink);
}
