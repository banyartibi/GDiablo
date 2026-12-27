shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// Remake missile glow (plan 2026-12-13-remake-cathedral-monsters-spells.md): additive, brightest where the surface
// faces the camera, so a sphere reads as a soft ball of light and a thin box as a hot filament. HDR on purpose:
// the layer's glow turns energy above 1 into bloom. Self-lit, so no light map and no palette gamma.

uniform vec4 color : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform float energy = 3.0;
uniform float edge = 1.6;     // falloff toward the silhouette
uniform float flicker = 0.0;  // 0..1, per-instance noise amount

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float core = pow(facing, edge);
	float f = 1.0 - flicker * hash(floor(TIME * 24.0) + NODE_POSITION_WORLD.x * 13.1 + NODE_POSITION_WORLD.z * 7.7);
	ALBEDO = color.rgb * energy * core * f;
}
