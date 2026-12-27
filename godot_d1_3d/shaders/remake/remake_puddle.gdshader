shader_type spatial;
render_mode cull_disabled;

// The blood under a corpse (plan item 51): satin, on the engine's light map like the figure, no tint, no lift (engine
// invariant #4). A mirror-wet pool flared white under a torch and a dark one vanished under the floor mist.

#include "res://shaders/remake/remake_light_map.gdshaderinc"

uniform vec3 color : source_color = vec3(0.46, 0.03, 0.02);

varying vec3 rp;

void vertex() {
	rp = VERTEX;
}

void fragment() {
	float n = 0.5 + 0.25 * sin(rp.x * 17.0 + sin(rp.z * 11.0)) + 0.25 * sin(rp.z * 23.0 + sin(rp.x * 13.0));
	ALBEDO = remake_light_map_apply(color * mix(0.72, 1.12, n), NODE_POSITION_WORLD);
	ROUGHNESS = 0.42;
	SPECULAR = 0.4;
}
