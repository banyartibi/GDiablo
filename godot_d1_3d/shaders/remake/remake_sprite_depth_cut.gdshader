shader_type canvas_item;

// Remake Cathedral (Task 9): Godot's default sprite (texture x modulate, lit by Light2D) plus the depth cut, for
// the sprites that otherwise have no material (1x objects and missiles) while the Cathedral layer lives.

#include "res://shaders/remake/remake_depth_cut.gdshaderinc"

varying vec2 v_remake_view2d;

void vertex() {
	v_remake_view2d = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	if (remake_depth_cut_discards(v_remake_view2d, SCREEN_UV)) {
		discard;
	}
}
