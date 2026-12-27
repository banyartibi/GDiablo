shader_type spatial;

// Remake roof shingles: staggered rows of overlapping slates down the slope (UV u along the ridge, v down
// the slope, mesh_kit.gd add_gable_roof), per-shingle tint, a shadow under each row's lower edge and moss.

#include "res://shaders/remake/remake_noise.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.34, 0.36, 0.42, 1.0);
uniform float row_height = 0.2;
uniform float shingle_width = 0.28;

// x: height, y: shingle id hash, z: overlap shadow (0 in shadow .. 1 lit)
vec3 shingle(vec2 uv) {
	float row = floor(uv.y / row_height);
	float fv = fract(uv.y / row_height);
	float x = uv.x / shingle_width + row * 0.5 + hash12(vec2(row, 1.0)) * 0.3;
	float col = floor(x);
	float fu = fract(x);
	// (edges in rising order, always: the other way round is undefined, and a Mali-G57's driver ended the app over it)
	float gap = smoothstep(0.0, 0.06, fu) * (1.0 - smoothstep(0.94, 1.0, fu));
	// each shingle rises toward its lower (down-slope) edge, which sits on the next row
	float h = fv * 0.8 * gap;
	float shadow = smoothstep(0.0, 0.3, fv);
	return vec3(h, hash12(vec2(row, col)), shadow * mix(0.6, 1.0, gap));
}

void fragment() {
	vec3 s = shingle(UV);
	vec3 c = base_color.rgb * (0.75 + 0.45 * s.y);
	c *= 0.9 + 0.2 * vnoise(UV * 14.0);
	float moss = smoothstep(0.56, 0.78, fbm(UV * 1.4 + 5.0)) * (0.5 + 0.5 * s.y);
	c = mix(c, pow(vec3(0.15, 0.19, 0.09), vec3(2.2)), moss * 0.6);   // moss authored in sRGB, c is linear
	float e = 0.004;
	ALBEDO = c * mix(0.55, 1.0, s.z);
	ROUGHNESS = mix(0.78, 0.92, moss);
	AO = s.z;
	AO_LIGHT_AFFECT = 0.4;
	NORMAL_MAP = height_normal(s.x, shingle(UV + vec2(e, 0.0)).x, shingle(UV + vec2(0.0, e)).x, e, 0.025) * 0.5 + 0.5;
}
