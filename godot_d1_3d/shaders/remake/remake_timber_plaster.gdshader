shader_type spatial;

// Remake plaster walls: warm off-white, mottled like hand-applied lime, with soft dirt rising from the
// ground and faint damp streaks. UVs are in world units (mesh_kit.gd); lpos.y is height above the ground.

#include "res://shaders/remake/remake_noise.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.86, 0.80, 0.68, 1.0);

varying vec3 lpos;

float plaster_h(vec2 uv) {
	return fbm(uv * 4.0) * 0.6 + vnoise(uv * 22.0) * 0.4;
}

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec2 uv = UV;
	float mott = fbm(uv * 1.6 + 3.0);
	vec3 c = base_color.rgb * (0.88 + 0.2 * mott);
	// grime rising from the ground, ragged at the top
	float grime = smoothstep(1.4 + 0.35 * fbm(uv * 3.0), 0.25, lpos.y);
	c = mix(c, c * vec3(0.50, 0.46, 0.40), grime * 0.85);
	// faint vertical damp streaks
	float streak = smoothstep(0.62, 0.8, fbm(vec2(uv.x * 6.0, uv.y * 0.6) + 9.0));
	c *= 1.0 - streak * 0.25;
	float e = 0.01;
	float h0 = plaster_h(uv);
	ALBEDO = c;
	ROUGHNESS = 0.92;
	AO = 1.0 - grime * 0.25;
	AO_LIGHT_AFFECT = 0.5;
	NORMAL_MAP = height_normal(h0, plaster_h(uv + vec2(e, 0.0)), plaster_h(uv + vec2(0.0, e)), e, 0.02) * 0.5 + 0.5;
}
