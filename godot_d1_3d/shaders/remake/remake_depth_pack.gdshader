shader_type spatial;

// Remake Cathedral (Task 9): the depth viewport's full-screen quad. It reads the opaque pass's depth, rebuilds
// the world point, and writes its packed depth (remake_depth_pack.gdshaderinc). Only RemakeDungeonLayer's depth
// camera sees it (its own visual layer). Transparent geometry (faded walls, mist, flames, the hero's x-ray)
// writes no depth, so it never cuts a sprite; the floor is left out by height.
//
// The viewport is RGBA8, and Godot's tonemap pass writes linear -> sRGB, so the packed bytes go out
// pre-linearised: the stored bytes are exactly the packed ones (the camera's environment is linear, no glow,
// no adjustments; the viewport has no MSAA, FXAA or debanding).

render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, blend_mix;

#include "res://shaders/remake/remake_depth_pack.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);   // a 2 x 2 quad covering the screen at the near plane
}

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThanEqual(c, vec3(0.04045)));
}

void fragment() {
	float z = texture(depth_tex, SCREEN_UV).r;
	vec3 enc = vec3(1.0);
	if (z > 0.0) {   // reversed Z: 0 is the far plane, nothing drawn
		vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
		v.xyz /= v.w;
		vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
		if (w.y > REMAKE_DEPTH_FLOOR_Y) {
			enc = remake_depth_encode(dot(w, -INV_VIEW_MATRIX[2].xyz));
		}
	}
	ALBEDO = srgb_to_linear(enc);
	ALPHA = 1.0;
}
