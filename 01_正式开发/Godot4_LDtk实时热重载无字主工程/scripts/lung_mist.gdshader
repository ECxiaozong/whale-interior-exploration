shader_type canvas_item;
render_mode unshaded;

// The CPU supplies visibility, including rock occlusion and the time of arrival.
// A continuous field of eddies displaces its boundary on the world pixel grid.
uniform sampler2D cloud : repeat_enable, filter_linear;
uniform vec2 span;
uniform vec2 vent;
uniform vec2 heading;
uniform float elapsed;
uniform float front;
uniform int wave_count = 0;
uniform vec4 impacts[4]; // contact.xy, distance from claw, air / hard / soft
uniform vec3 motion[4]; // direction.xy, normalized animation progress

void fragment() {
	vec2 p = floor(UV * span) + 0.5;
	// Displace the noise and the fog boundary together. The front carries
	// denser folds outward and leaves a short-lived gap behind it.
	float gap = 0.0;
	float scatter = 0.0;
	float crest = 0.0;
	float fold = 0.0;
	vec2 offset = vec2(0.0);
	for (int i = 0; i < wave_count; i++) {
		vec2 axis = motion[i].xy;
		float t = clamp(motion[i].z, 0.0, 1.0);
		vec2 hit = impacts[i].xy;
		bool air = impacts[i].w < 0.5;
		bool soft = impacts[i].w > 1.5;
		vec2 center = hit - axis * impacts[i].z * (1.0 - smoothstep(0.0, 0.38, t));
		vec2 local = p - center;
		float d = length(local);
		vec2 radial = local / max(d, 1.0);
		float facing = dot(radial, axis);
		float pressure = air ? smoothstep(-0.65, 0.55, facing) : 1.0 - smoothstep(-2.0, 2.0, dot(p-hit,axis));
		float fade = pressure * (1.0 - smoothstep(0.42, 1.0, t));
		// Light caught in suspended droplets follows the pressure wave, never the puzzle mask.
		scatter = max(scatter, (1.0 - smoothstep(2.0, 74.0, d)) * fade);
		float radius = 5.0 + (soft ? 26.0 : 54.0) * t * (2.0 - t);
		vec2 eddy = (p + hit - radial * radius * 0.65) / 105.0;
		float billow = texture(cloud, eddy).r;
		float rim = d - radius + 8.0 * (billow - 0.5);
		float ridge = fade * (1.0 - smoothstep(0.0, 7.0, abs(rim)));
		float trail = fade * smoothstep(-42.0, -12.0, rim) * (1.0 - smoothstep(-8.0, 0.0, rim));
		offset += radial * (ridge * 9.0 + trail * 15.0);
		gap = max(gap, trail);
		crest = max(crest, ridge);
		float curl = 1.0 - smoothstep(0.5, 3.0, abs(rim + 2.0));
		fold = max(fold, fade * curl * smoothstep(0.27, 0.73, billow));
	}
	p -= floor(offset + 0.5);
	vec2 crosswind = vec2(-heading.y, heading.x);
	vec2 delta = p - vent;
	float along = dot(delta, heading);
	float side = dot(delta, crosswind);
	float wake = smoothstep(0.0, 24.0, along) * (1.0 - smoothstep(front - 8.0, front + 38.0, along));
	wake *= 1.0 - smoothstep(0.22, 0.8, abs(side) / max(24.0, along));
	// Displace toward the vent when sampling so the cloud crests move downstream.
	vec2 drift = vec2(-5.4, 3.7) * elapsed;
	vec2 q = p + drift;
	vec2 roll = vec2(texture(cloud, q / 318.0).r, texture(cloud, (p - drift.yx) / 236.0 + 0.37).r) - 0.5;
	vec2 uv = (p + roll * 28.0 - heading * elapsed * 27.0) / 125.0;
	float gust = texture(cloud, uv).r - 0.5;
	vec2 bend = roll * 18.0 + wake * (heading * gust * 21.0 + crosswind * (texture(cloud, uv + 0.34).r - 0.5) * 20.0);
	vec2 at = clamp((p + bend) / span, vec2(0.001), vec2(0.999));
	vec2 r = 4.0 / span;
	float a = texture(TEXTURE, at).a * 0.40;
	a += 0.15 * (texture(TEXTURE, at + vec2(r.x,0)).a + texture(TEXTURE, at - vec2(r.x,0)).a
		+ texture(TEXTURE, at + vec2(0,r.y)).a + texture(TEXTURE, at - vec2(0,r.y)).a);
	float swirl = texture(cloud, (q + roll.yx * 38.0) / 149.0).r;
	float vapor = mix(roll.x + 0.5, swirl, 0.48);
	float edge = 4.0 * a * (1.0 - a);
	float ridges = smoothstep(0.37, 0.73, vapor + wake * gust * 0.46);
	// Cold light catches only the raised folds. Deep fog conceals all clues.
	vec3 ink = mix(vec3(0.018, 0.021, 0.054), vec3(0.069, 0.083, 0.152), ridges);
	ink += vec3(0.034, 0.022, 0.052) * smoothstep(0.45, 0.81, roll.y + 0.5);
	ink += vec3(0.12, 0.218, 0.26) * edge * (0.25 + 0.75 * ridges) * (0.42 + wake);
	// Valleys open before the denser wisps, which fold back across the gap after a turn.
	float density = smoothstep(0.035, 0.965, a + edge * (vapor - 0.5) * 0.92);
	float lip = edge * smoothstep(0.34, 0.64, gust + 0.48) * wake;
	ink += vec3(0.066, 0.135, 0.161) * lip;
	// Silver-blue rim and a brief, local view of the illuminated stone behind it.
	ink = mix(ink, vec3(0.105, 0.13, 0.205), crest * (0.44 + 0.56 * ridges));
	ink = mix(ink, vec3(0.24, 0.34, 0.42), fold * (0.55 + 0.45 * ridges));
	density *= 1.0 - 0.90 * gap;
	density += (1.0 - density) * crest * a;
	ink += vec3(0.075, 0.19, 0.24) * scatter * (0.35 + ridges);
	density *= 1.0 - 0.55 * scatter;
	COLOR = vec4(floor(ink * 96.0 + 0.5) / 96.0, density);
}
