shader_type spatial;

// Remake monster armour and weapons (plan 2026-12-13-remake-cathedral-monsters-spells.md): the Skeleton King's gold,
// rivets and blades. Moderately metallic with a mid roughness, so it catches the torches instead of mirroring the
// black room (the hero's remake_metal at 0.85 metallic reads near-black on a monster in a dim room), plus a faint rim
// standing in for the edge highlight a painter adds. Engine light map like the other monster shaders (Rule #4).

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_light_map.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.80, 0.62, 0.24, 1.0);
uniform float metallic = 0.55;
uniform float roughness_base = 0.42;
uniform float rim = 0.22;
uniform float tarnish = 0.35;

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

void fragment() {
	float patches = fbm(obj_pos.xy * 9.0 + obj_pos.zy * 6.0);
	float dents = smoothstep(0.6, 0.85, fbm(obj_pos.xz * 31.0 + obj_pos.yx * 19.0));
	vec3 c = base_color.rgb * (0.85 + 0.25 * patches);
	c = mix(c, c * vec3(0.42, 0.34, 0.26), tarnish * dents);
	vec3 lit = remake_light_map_apply(c, NODE_POSITION_WORLD);
	ALBEDO = lit;
	METALLIC = metallic;
	ROUGHNESS = clamp(roughness_base + 0.2 * dents - 0.12 * patches, 0.15, 0.9);
	SPECULAR = 0.7;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	EMISSION = lit * (edge * rim + 0.05);
}
