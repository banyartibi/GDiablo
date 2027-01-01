shader_type spatial;

// Definitive's straw roofs, after the original's: long uneven stalks down the slope (UV u along the ridge, v down the slope), brown
// with golden and pale ones between them. The vertex colour tints; its darker values are the cut edges and what lies in shade.

#include "res://shaders/remake/remake_noise.gdshaderinc"

float stalks(vec2 uv) {
	float bend = fbm(vec2(uv.x * 1.3, uv.y * 0.5)) * 0.09;
	float wide = vnoise(vec2((uv.x + bend) * 18.0, uv.y * 1.1));
	float fine = vnoise(vec2((uv.x + bend) * 50.0, uv.y * 2.3 + 5.0));
	return wide * 0.55 + fine * 0.45;
}

void fragment() {
	float h = stalks(UV);
	float kind = vnoise(vec2(UV.x * 27.0 + 40.0, UV.y * 0.9));
	vec3 straw = mix(vec3(0.205, 0.163, 0.152), vec3(0.235, 0.172, 0.085), smoothstep(0.56, 0.74, kind));
	straw = mix(straw, vec3(0.275, 0.240, 0.238), 1.0 - smoothstep(0.18, 0.32, kind));
	vec3 c = pow(straw, vec3(2.2)) * mix(0.10, 1.65, smoothstep(0.30, 0.68, h));
	c *= 0.75 + 0.5 * fbm(UV * 1.1 + 7.0);
	ALBEDO = c * pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
#if CURRENT_RENDERER != RENDERER_MOBILE
	// not on a phone: a Mali-G57's driver ends the app while it translates this (plan item 104); the stalks' colours carry the roof
	float e = 0.012;
	NORMAL_MAP = height_normal(h, stalks(UV + vec2(e, 0.0)), h, e, 0.03) * 0.5 + 0.5;
#endif
}
