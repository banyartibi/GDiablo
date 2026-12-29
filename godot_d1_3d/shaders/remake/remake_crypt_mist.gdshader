shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, ambient_light_disabled, specular_disabled, fog_disabled;

// Remake Cathedral floor mist (docs/superpowers/plans/2026-12-06-remake-cathedral.md, Task 1): a low
// alpha plane of slowly scrolling bluish noise. It thins out with height, fades softly where it meets
// walls and props, and goes dark with the engine light map so it never glows in unlit cells.

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"

uniform vec4 mist_color = vec4(0.463, 0.486, 0.525, 1.0);   // #767c86 (RC-2: was #6f7f99, too blue), sRGB (linearised below with the palette gamma, like the stone)
uniform float max_alpha : hint_range(0.0, 0.6) = 0.30;
uniform float mist_energy = 0.22;   // unshaded: brightness relative to the crypt's dim cold ambient, so it hazes, never glows
uniform float in_shadow : hint_range(0.0, 1.0) = 1.0;   // of its brightness left where a figure takes the figures' light away; 1: it takes no light at all
uniform float mist_top = 0.6;        // world height where the mist is gone
uniform float scroll_speed = 0.04;
uniform float soft_distance = 0.25;  // fade over this depth gap where the plane cuts through geometry
uniform float palette_gamma = 1.0;
uniform float seed = 0.0;
uniform sampler2D blood_map : filter_linear, repeat_disable, hint_default_black;   // cathedral_blood.gd: it would lie grey on a room of blood
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float t = TIME * scroll_speed;
	float n = fbm(p * 0.45 + vec2(t, t * 0.6) + seed) * 0.65 + fbm(p * 1.3 - vec2(t * 1.7, t * 0.9) + seed) * 0.35;
	float density = smoothstep(0.22, 0.62, n);
	density *= 1.0 - smoothstep(0.0, mist_top, world_pos.y);
	density *= 1.0 - 0.85 * textureLod(blood_map, p / REMAKE_LIGHT_CELLS, 0.0).r;

	// soft intersection with whatever stands in the mist
	float scene_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	scene_view.xyz /= scene_view.w;
	float gap = VERTEX.z - scene_view.z;   // view space looks down -z: the scene is behind the plane by gap
	density *= clamp(gap / max(soft_distance, 0.001), 0.0, 1.0);

	float light = remake_light_sample(world_pos);
	vec3 c = pow(pow(mist_color.rgb, vec3(palette_gamma)), vec3(2.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = c * light * mist_energy;
	EMISSION = ALBEDO * in_shadow;
	ALPHA = min(density * max_alpha, 0.6);
}

// The figures' light (remake_dungeon_layer.gd) says only where their shadows lie. No lamp makes the mist glow.
void light() {
	if (LIGHT_IS_DIRECTIONAL)
		DIFFUSE_LIGHT += vec3(ATTENUATION * (1.0 - in_shadow));
}
