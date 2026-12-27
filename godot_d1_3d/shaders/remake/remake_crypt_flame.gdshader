shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled;

// Remake Cathedral torch flame (cathedral_props.gd): unshaded and additive, the light source itself. It still
// fades with the engine light map (a torch the engine has not lit, or one beyond the vision radius, is dark).
// flame_color may go above 1 for a hot core.

#include "res://shaders/remake/remake_lightmap.gdshaderinc"

uniform vec4 flame_color : source_color = vec4(1.6, 0.62, 0.16, 1.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = flame_color.rgb * remake_light_sample(world_pos);
}
