shader_type spatial;

// A character's silhouette through what hides it (owner, 2026-12-04: NPCs behind houses vanished; the 2D
// sprites used to draw on top). A second pass on the character's materials: no depth test, and it draws only
// where the scene's depth says something sits clearly in front (more than thickness), so a character's own arm
// in front of its body never ghosts, but a wall between it and the camera shows the outline.

render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, blend_mix, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 xray_color : source_color = vec4(0.90, 0.80, 0.55, 0.42);
// in cells: thicker than a body, thinner than a house
uniform float thickness = 0.6;

void fragment() {
	float scene = texture(depth_tex, SCREEN_UV).r;
	// reversed Z: a larger value is closer to the camera
	// and an orthographic camera's depth is even: how many cells it holds is in the matrix (a phone's camera sees less far)
	if ((scene - FRAGCOORD.z) * abs(INV_PROJECTION_MATRIX[2][2]) <= thickness) {
		discard;
	}
	ALBEDO = xray_color.rgb;
	ALPHA = xray_color.a;
}
