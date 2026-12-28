shader_type canvas_item;

// Godot-native global brightness & color profile grading applied to the composited GameView render target.
// Driven on the game view, in both looks.
#include "res://shaders/view_grade.gdshaderinc"

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	COLOR = vec4(view_grade(tex.rgb), tex.a);
}
