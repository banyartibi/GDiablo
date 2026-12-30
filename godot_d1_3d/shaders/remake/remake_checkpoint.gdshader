shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The light of a checkpoint (plan item 155, scripts/remake/objects/checkpoint_stone.gd): it runs from the middle of the stone through
// its grooves to the rim when the hero wakes it, and stays. The same material on an upright ring is the thin light that rises from it.
// `runes` says how far a point is from a groove (tools/figures/objects_checkpoint.py). It darkens with the engine's light map as all else.

#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_noise.gdshaderinc"

uniform sampler2D runes : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform bool rises = false;
instance uniform float awake = 0.0;      // 0 asleep, 1 all of it shines

const vec3 DEEP = vec3(0.02, 0.10, 0.75);
const vec3 BODY = vec3(0.05, 0.33, 1.0);
const vec3 HOT = vec3(0.26, 0.62, 1.0);
const float FAR = 0.10;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = vec3(0.0);
	float breath = 0.86 + 0.14 * sin(TIME * 1.7);
	if (rises) {
		float up = 1.0 - UV.y;
		float a = UV.x * 26.0;
		float streaks = vnoise(vec2(a, up * 1.6 - TIME * 0.55)) * 0.6 + vnoise(vec2(a * 2.7 + 7.0, up * 3.0 - TIME * 0.9)) * 0.4;
		c = mix(DEEP, BODY, streaks) * smoothstep(0.30, 0.85, streaks) * pow(max(1.0 - up, 0.0), 2.2) * 0.55 * breath * smoothstep(0.75, 1.0, awake);
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float d = texture(runes, UV).r;
		d = d * d * FAR;
		float when = r * 0.72 + 0.10 * vnoise(p * 6.0);                 // the light gets there
		float lit = smoothstep(when, when + 0.10, awake * 1.02);
		float front = lit * (1.0 - smoothstep(when + 0.10, when + 0.32, awake * 1.02));
		float moving = 0.72 + 0.56 * vnoise(p * 5.0 + vec2(TIME * 0.22, -TIME * 0.16));
		float core = 1.0 - smoothstep(0.004, 0.017, d);
		float halo = exp(-d * 34.0) * (1.0 - smoothstep(0.06, FAR, d));
		c = (HOT * core * 1.05 + BODY * core * 0.45 + DEEP * halo * 1.0 + BODY * halo * 0.16) * moving * breath * lit * (1.0 + 2.2 * front);
	}
	ALBEDO = c * remake_light_sample(at);
}
