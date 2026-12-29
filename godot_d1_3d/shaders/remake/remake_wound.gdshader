shader_type spatial;
render_mode shadows_disabled;

// Blood that sprays out of a wound without end (plan item 153, wound.gd): long drops in one mesh, thrown here and not by a
// script, on the engine's light map like the pools. A drop lies along +Y about its own middle; CUSTOM0: its speed, and
// where in its round it is.

#include "res://shaders/remake/remake_light_map.gdshaderinc"

const float LIFE = 0.75;                      // s
const float PULL = 3.2;                       // half of what falls in a second

uniform vec3 color : source_color = vec3(0.46, 0.03, 0.02);
instance uniform float flow = 1.0;            // the part of the drops that come

void vertex() {
	float age = fract(TIME / LIFE + CUSTOM0.w) * LIFE;
	vec3 v = CUSTOM0.xyz;
	vec3 at = v * age - vec3(0.0, PULL * age * age, 0.0);
	vec3 y = normalize(v - vec3(0.0, 2.0 * PULL * age, 0.0));
	vec3 x = normalize(cross(y, vec3(0.31, 0.2, 0.93)));
	mat3 along = mat3(x, y, cross(x, y));
	float there = step(fract(CUSTOM0.w * 37.0), flow) * smoothstep(0.0, 0.08, age) * (1.0 - 0.6 * age / LIFE);
	VERTEX = (MODEL_MATRIX * vec4(at, 1.0)).y > 0.03 ? at + along * VERTEX * there : vec3(0.0);
	NORMAL = along * NORMAL;
}

void fragment() {
	ALBEDO = remake_light_map_apply(color, NODE_POSITION_WORLD);
	ROUGHNESS = 0.35;
	SPECULAR = 0.5;
}
