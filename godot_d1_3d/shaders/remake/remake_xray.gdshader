shader_type spatial;

// A character's silhouette through what hides it (owner, 2026-12-04: NPCs behind houses vanished; the 2D
// sprites used to draw on top). A second pass on the character's materials: no depth test, and it draws only
// where the scene's depth says something sits clearly in front (more than thickness), so a character's own arm
// in front of its body never ghosts, but a wall between it and the camera shows the outline.

render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, blend_mix, shadows_disabled;

#include "res://shaders/remake/remake_lightmap.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 xray_color : source_color = vec4(0.90, 0.80, 0.55, 0.42);
// in cells: thicker than a body, thinner than a house
uniform float thickness = 0.6;
// only a wall counts, not another figure in front, a weapon or leaves: the 112 x 112 cells of the level (silhouette.gd), in Town finer
uniform sampler2D walls_map : filter_nearest, repeat_disable, hint_default_white;
// a barrel or a chest: only as far as the level's light reaches it, or every dark room would tell what is in it
uniform bool only_in_light = false;

void fragment() {
	float scene = texture(depth_tex, SCREEN_UV).r;
	// reversed Z: a larger value is closer to the camera
	// and an orthographic camera's depth is even: how many cells it holds is in the matrix (a phone's camera sees less far)
	if ((scene - FRAGCOORD.z) * abs(INV_PROJECTION_MATRIX[2][2]) <= thickness) {
		discard;
	}
	vec4 front = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	// a wall's face lies on the edge of its cell: look a little into it, away from the camera
	vec3 at = (INV_VIEW_MATRIX * vec4(front.xyz / front.w, 1.0)).xyz - INV_VIEW_MATRIX[2].xyz * 0.2;
	ivec2 size = textureSize(walls_map, 0);
	if (texelFetch(walls_map, clamp(ivec2(floor(at.xz * float(size.x) / 112.0)), ivec2(0), size - 1), 0).r < 0.5) {
		discard;
	}
	ALBEDO = xray_color.rgb;
	ALPHA = xray_color.a;
	if (only_in_light) {
		ALPHA *= smoothstep(0.04, 0.35, remake_light_at((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz));
	}
}
