shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

// Demonic Fury (plan item 105): the Warlock's demons glow red along their outline as long as it lasts. Laid over a figure
// (scripts/remake/pact_marks.gd), its own colours stay as they are (engine invariant #4).

uniform float strength = 1.0; // less on the hero himself, with a flail in his hands (item 152)

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float beat = 0.8 + 0.2 * sin(TIME * 9.0);
	ALBEDO = vec3(1.0, 0.07, 0.012) * (0.04 + 1.0 * rim) * beat * strength;
}
