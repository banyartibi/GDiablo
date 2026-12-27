shader_type spatial;

// Remake stonework: chunky blocks in irregular courses, deep mortar, per-block tint and rounded faces.

#include "res://shaders/remake/remake_noise.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.50, 0.47, 0.42, 1.0);
uniform float course_height = 0.26;
uniform float block_width = 0.42;

// x: height (0 mortar .. 1 block crown), y: block id hash, z: mortar mask
vec3 blocks(vec2 uv) {
	float row = floor(uv.y / course_height);
	float off = hash12(vec2(row, 3.0)) * block_width;
	float bw = block_width * (0.8 + 0.4 * hash12(vec2(row, 11.0)));
	float x = (uv.x + off) / bw;
	float col = floor(x);
	vec2 f = vec2(fract(x) * bw, fract(uv.y / course_height) * course_height);
	vec2 sz = vec2(bw, course_height);
	float edge = min(min(f.x, sz.x - f.x), min(f.y, sz.y - f.y));
	float jitter = (vnoise(uv * 9.0) - 0.5) * 0.02;
	float block = smoothstep(0.015, 0.05, edge + jitter);
	float crown = smoothstep(0.0, 0.12, edge);
	return vec3(block * (0.6 + 0.4 * crown), hash12(vec2(row, col)), 1.0 - block);
}

void fragment() {
	vec3 b = blocks(UV);
	vec3 tint = base_color.rgb * (0.78 + 0.4 * b.y);
	tint *= 0.85 + 0.3 * fbm(UV * 6.0);
	vec3 c = mix(tint, base_color.rgb * 0.38, b.z);
	float e = 0.004;
	ALBEDO = c;
	ROUGHNESS = mix(0.85, 0.97, b.z);
	AO = mix(1.0, 0.5, b.z);
	AO_LIGHT_AFFECT = 0.6;
	NORMAL_MAP = height_normal(b.x, blocks(UV + vec2(e, 0.0)).x, blocks(UV + vec2(0.0, e)).x, e, 0.02) * 0.5 + 0.5;
}
