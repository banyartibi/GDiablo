shader_type spatial;

// Remake metal: worked steel/iron with patchy roughness, fine scratches and bright worn edges (a rim term
// standing in for the edge highlights a painter would add).

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.66, 0.67, 0.70, 1.0);
// 0 (default, Town) leaves the metal as it was; up to 1 for the Cathedral's rusted iron: flaking orange-brown
// patches that are matt and barely metallic.
uniform float rust : hint_range(0.0, 1.0) = 0.0;

const vec3 RUST = vec3(0.075, 0.022, 0.008);   // about #4c2414 in sRGB

// The Cathedral's engine light map (remake_lightmap.gdshaderinc): with remake_light_map_enabled = 0 (Town, and
// anywhere outside a Remake dungeon) remake_light_sample() is 1.0 and the output is exactly as before.
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float patches = fbm(UV * 5.0);
	float scratch = smoothstep(0.92, 0.98, vnoise(vec2(UV.x * 90.0, UV.y * 6.0 + UV.x * 3.0)));
	vec3 c = base_color.rgb * (0.82 + 0.25 * patches);
	c = mix(c, c * 0.55, smoothstep(0.65, 0.85, fbm(UV * 3.0 + 8.0)) * 0.4);   // grime in hollows
	float rm = clamp(rust * (0.55 + 0.8 * fbm(UV * 4.0 + 2.0)), 0.0, 1.0);
	c = mix(c, RUST * (0.6 + 0.6 * fbm(UV * 13.0 + 5.0)), rm);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float light = remake_light_sample(world_pos);
	ALBEDO = (c + scratch * 0.15 * (1.0 - rm)) * light;
	METALLIC = mix(0.85, 0.15, rm);
	ROUGHNESS = mix(mix(0.28, 0.55, patches) - scratch * 0.1, 0.9, rm);
	SPECULAR = 0.6 * light;
	EMISSION = base_color.rgb * edge * 0.12 * (1.0 - rm) * light;
}
