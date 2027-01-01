shader_type canvas_item;
render_mode blend_mix;

// Diablo: Definitive Edition - lit character sprites (hero, monsters, Town NPCs).
// docs/superpowers/specs/2026-12-02-character-lighting-design.md
// fragment(): the shared entity colour step (xBRZ / passthrough + gamma, as entity_hd_upscaler), then
//   - a derived normal (weak luminance Sobel + an outline "pillow" from alpha around the pixel),
//   - Dungeon: the floor's light at the feet (same light map, same mapping and floor_light_curve.gdshaderinc
//     curve as d1de_25d_pbr.gdshader), with a lit side from the gradient of the unmasked light map,
//   - Town: the shared sun (set_town_sun()) like the floor (pow 0.95, daylight), a 0.10 sun term through N.
// light(): Godot lights (hero light, torches, spells) like the floor's torch_diffuse (accent 0.70 for a
//   flat normal), with a wrap term through the normal. Town: none, like the floor.

#include "res://shaders/entity_color_step.gdshaderinc"
#include "res://shaders/floor_light_curve.gdshaderinc"
#include "res://shaders/remake/remake_depth_cut.gdshaderinc"   // Remake Cathedral: off unless remake_depth_cut

uniform sampler2D light_map : filter_linear, repeat_disable;      // the tile light map (masked on Cathedral)
uniform sampler2D light_map_raw : filter_linear, repeat_disable;  // same LUT, no solidity mask: gradient only
uniform bool is_town = false;
uniform vec3 sun_dir = vec3(-0.35, -0.55, 0.75); // normalized in the shader
uniform vec3 sun_color = vec3(1.10, 1.08, 1.02);
uniform float sun_strength = 1.0;
uniform float texels_per_world_px = 1.0;   // 1.0 for the engine's pictures, the slot's ratio for Definitive's atlas
uniform float normal_radius_px = 3.0;      // pillow sample radius in world px
uniform float pillow_strength = 0.6;
uniform float relief_strength = 0.35;
uniform float field_dir_strength = 0.6;
uniform float field_dir_gain = 4.0;
uniform float accent = 0.70;               // the floor's torch_diffuse strength
uniform float exposure = 1.0;

varying vec2 v_feet;
varying vec4 v_modulate;
varying vec2 v_remake_view2d;

void vertex() {
	v_feet = MODEL_MATRIX[3].xy;
	// The node's modulate alone. In Godot 4 the fragment's incoming COLOR is the vertex colour times
	// texture(TEXTURE, UV), so passing COLOR to entity_color_step() (which samples the texture itself)
	// squared the albedo (a 0.5 grey drew as 0.25; measured 2026-12-02). Lit characters must carry the
	// art's own colour to match the floor's light (spec "Calibration target").
	v_modulate = COLOR;
	v_remake_view2d = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

// The floor's world -> light-map UV (d1de_25d_pbr.gdshader).
vec2 light_uv(vec2 world) {
	vec2 t = vec2(world.x / 64.0 + world.y / 32.0, world.y / 32.0 - world.x / 64.0);
	return clamp((t + vec2(0.5)) / 112.0, vec2(0.0), vec2(1.0));
}

// How much a texel is lit surface: opaque and not the near-black baked shadow / outline (0..1).
float surface_of(vec4 t) {
	return smoothstep(0.25, 0.60, t.a) * smoothstep(0.02, 0.06, max(t.r, max(t.g, t.b)));
}

float raw_at(vec2 world) {
	return texture(light_map_raw, light_uv(world)).r;
}

void fragment() {
	if (remake_depth_cut_discards(v_remake_view2d, SCREEN_UV)) {
		discard;
	}
	vec4 c = entity_color_step(TEXTURE, UV, v_modulate);
	if (c.a < 0.005) {
		discard;
	}

	// --- Derived normal (radii in world px, so an atlas slot and an engine picture get the same shape) ---
	// "Surface" = opaque and not near-black. The baked drop shadow of the HD frames (and their black
	// outline) is opaque palette-0 black; counting it as surface would bevel the body/shadow border and
	// tilt the shadow toward the light. Off-surface pixels get a flat normal and no field-direction term
	// (spec §3), so shadows stay shadows. 1x engine rasters already drop palette index 0.
	vec2 step_uv = TEXTURE_PIXEL_SIZE * texels_per_world_px;
	const vec3 luma = vec3(0.299, 0.587, 0.114);
	vec4 t_c = texture(TEXTURE, UV);
	float l_c = dot(t_c.rgb, luma);
	float surf = surface_of(t_c);
	vec4 s_tl = texture(TEXTURE, UV + vec2(-1.0, -1.0) * step_uv);
	vec4 s_tc = texture(TEXTURE, UV + vec2( 0.0, -1.0) * step_uv);
	vec4 s_tr = texture(TEXTURE, UV + vec2( 1.0, -1.0) * step_uv);
	vec4 s_ml = texture(TEXTURE, UV + vec2(-1.0,  0.0) * step_uv);
	vec4 s_mr = texture(TEXTURE, UV + vec2( 1.0,  0.0) * step_uv);
	vec4 s_bl = texture(TEXTURE, UV + vec2(-1.0,  1.0) * step_uv);
	vec4 s_bc = texture(TEXTURE, UV + vec2( 0.0,  1.0) * step_uv);
	vec4 s_br = texture(TEXTURE, UV + vec2( 1.0,  1.0) * step_uv);
	// Off-surface neighbours fall back to the centre luma (no bevel at the silhouette; the pillow does that).
	float l_tl = (surface_of(s_tl) > 0.5) ? dot(s_tl.rgb, luma) : l_c;
	float l_tc = (surface_of(s_tc) > 0.5) ? dot(s_tc.rgb, luma) : l_c;
	float l_tr = (surface_of(s_tr) > 0.5) ? dot(s_tr.rgb, luma) : l_c;
	float l_ml = (surface_of(s_ml) > 0.5) ? dot(s_ml.rgb, luma) : l_c;
	float l_mr = (surface_of(s_mr) > 0.5) ? dot(s_mr.rgb, luma) : l_c;
	float l_bl = (surface_of(s_bl) > 0.5) ? dot(s_bl.rgb, luma) : l_c;
	float l_bc = (surface_of(s_bc) > 0.5) ? dot(s_bc.rgb, luma) : l_c;
	float l_br = (surface_of(s_br) > 0.5) ? dot(s_br.rgb, luma) : l_c;
	vec2 s = vec2((l_tr + 2.0 * l_mr + l_br) - (l_tl + 2.0 * l_ml + l_bl),
	              (l_bl + 2.0 * l_bc + l_br) - (l_tl + 2.0 * l_tc + l_tr));

	// Pillow: surface coverage at 8 points on a ring; the covered side pulls the normal inward, so
	// edges tilt outward.
	vec2 r = normal_radius_px * step_uv;
	vec2 p = vec2(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.78539816;
		vec2 dir = vec2(cos(a), sin(a));
		p -= surface_of(texture(TEXTURE, UV + dir * r)) * dir;
	}
	p /= 8.0;
	vec3 N = normalize(vec3((p * pillow_strength + vec2(-s.x, -s.y) * relief_strength) * surf, 1.0));

	vec3 field;
	if (is_town) {
		// The floor's Town colour (d1de_25d_pbr.gdshader) with relief off (the default): pow(albedo, 0.95)
		// times the daylight. With relief on the floor also gets 0.90 + 0.10 * sun, ~2.5% darker for a flat
		// normal, and characters read that much brighter than it. The sun's relief term goes through N, zero for a flat normal, so a flat-normal
		// pixel matches the floor under it.
		vec3 sd = normalize(sun_dir);
		c.rgb = pow(clamp(c.rgb, 0.0, 1.0), vec3(FLOOR_TOWN_ALBEDO_EXP));
		field = sun_color * sun_strength * (1.0 + FLOOR_SUN_MOD * (dot(N, sd) - sd.z));
	} else {
		// Brightness: the masked map at the feet, so the sprite matches the floor it stands on.
		float l = texture(light_map, light_uv(v_feet)).r;
		vec3 base = mix(vec3(FLOOR_MIN_AMB), FLOOR_LIGHT_TINT, l);
		// Direction: gradient of the unmasked map (a wall-side torch still lights the wall side).
		vec2 g = vec2(raw_at(v_feet + vec2(16.0, 0.0)) - raw_at(v_feet - vec2(16.0, 0.0)),
		              2.0 * (raw_at(v_feet + vec2(0.0, 8.0)) - raw_at(v_feet - vec2(0.0, 8.0))));
		float glen = length(g);
		float m = clamp(glen * field_dir_gain, 0.0, 1.0) * surf;
		vec2 d = g / max(glen, 1e-4);
		field = base * (1.0 + field_dir_strength * m * dot(N.xy, d));
	}

	NORMAL = N;
	COLOR = vec4(c.rgb * field * exposure, c.a);
}

void light() {
	float attenuation = LIGHT_COLOR.a;
	if (!is_town && COLOR.a > 0.01 && attenuation > 0.0001) {
		vec3 ldir = (length(LIGHT_DIRECTION) > 0.001) ? normalize(LIGHT_DIRECTION) : vec3(0.0, 1.0, 0.0);   // the floor's fallback
		float wrap = clamp(0.5 + 0.5 * dot(NORMAL, ldir), 0.0, 1.0);
		LIGHT = vec4(COLOR.rgb * LIGHT_COLOR.rgb * LIGHT_ENERGY * attenuation * accent * 2.0 * wrap, COLOR.a);
	} else {
		LIGHT = vec4(0.0);
	}
}
