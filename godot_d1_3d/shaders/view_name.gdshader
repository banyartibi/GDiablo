shader_type canvas_item;

// A name on the screen itself (scripts/ui/touch/screen_names.gd): it gets what it would get in the game view, which is linear,
// and then the brightness pass.

#include "res://shaders/view_grade.gdshaderinc"

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	COLOR.rgb = view_grade(to_linear(COLOR.rgb));
}
