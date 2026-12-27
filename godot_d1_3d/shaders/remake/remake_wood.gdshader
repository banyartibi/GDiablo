shader_type spatial;

// Remake timber: dark weathered beams with grain running along the member, the odd knot, and lighter worn
// edges. grain_vertical picks which UV axis the grain follows (posts: v, plates and rails: u).

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.20, 0.14, 0.10, 1.0);
uniform bool grain_vertical = true;

// The Cathedral's engine light map (remake_lightmap.gdshaderinc): with remake_light_map_enabled = 0 (Town, and
// anywhere outside a Remake dungeon) remake_light_sample() is 1.0 and the output is exactly as before.
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float wood_h(vec2 g) {
	float grain = vnoise(vec2(g.x * 18.0, g.y * 1.1)) * 0.7 + vnoise(vec2(g.x * 47.0, g.y * 2.3)) * 0.3;
	return grain;
}

void fragment() {
	vec2 g = grain_vertical ? UV : UV.yx;   // g.y runs along the grain
	float grain = wood_h(g);
	vec3 kn = voronoi(g * vec2(3.0, 0.8));
	float knot = (1.0 - smoothstep(0.05, 0.16, kn.x)) * step(0.85, kn.z);
	vec3 c = base_color.rgb * (0.72 + 0.45 * grain);
	c = mix(c, base_color.rgb * 0.45, knot);
	c *= 0.9 + 0.2 * fbm(g * 0.7);
	float e = 0.005;
	float light = remake_light_sample(world_pos);
	ALBEDO = c * light;
	ROUGHNESS = 0.82;
	SPECULAR = 0.5 * light;   // 0.5 is Godot's default: unchanged when the map is off
	AO = 1.0 - knot * 0.3;
	NORMAL_MAP = height_normal(grain, wood_h(g + vec2(e, 0.0)), wood_h(g + vec2(0.0, e)), e, 0.012) * 0.5 + 0.5;
}
