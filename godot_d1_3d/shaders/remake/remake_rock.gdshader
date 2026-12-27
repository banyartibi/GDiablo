shader_type spatial;

// Tristram's boulders (item 92, after the original): broken blue stone with flat faces. Every face has its own shade
// (from its normal), dark cracks run over them, lichen on top and moss where the stone meets the grass.

#include "res://shaders/remake/remake_noise.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.24, 0.30, 0.42, 1.0);

varying vec3 lpos;
varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	lpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnormal);
	vec3 a = abs(n);
	vec2 uv = a.y > max(a.x, a.z) ? wpos.xz : (a.x > a.z ? wpos.zy : wpos.xy);
	float face = hash12(floor(n.xz * 7.0 + n.y * 13.0) + 3.0);
	vec3 c = base_color.rgb * mix(0.34, 1.20, face);
	c *= 0.45 + 1.0 * fbm(uv * 5.0);
	vec3 v = voronoi(uv * 3.4 + vec2(fbm(uv * 4.0)) * 0.8);
	float crack = 1.0 - smoothstep(0.012, 0.06, v.y);
	c *= 1.0 - crack * 0.65;
	c = mix(c, c * 1.3 + vec3(0.004, 0.005, 0.010), smoothstep(0.45, 0.95, n.y) * 0.5);     // the sky's side
	float moss = (1.0 - smoothstep(0.0, 0.09, lpos.y + (vnoise(uv * 14.0) - 0.5) * 0.10));
	c = mix(c, vec3(0.022, 0.027, 0.016), moss * 0.55);
	ALBEDO = c;
	ROUGHNESS = mix(0.62, 0.95, moss);
	SPECULAR = 0.4;
	AO = 1.0 - crack * 0.5;
	AO_LIGHT_AFFECT = 0.5;
}
