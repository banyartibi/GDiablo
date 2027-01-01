shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, cull_disabled, depth_draw_never;

// The Definitive fires: a quad that turns about its upright axis to the camera, 1 wide and 1 high with its foot on the node.
// The node's y axis is the fire's (a wind leans it), its z scale against x is the heat (under 1: redder, no yellow heart).
// Tongues of flame climb and tear off at the top; the original's colours: deep red, orange, a yellow heart.
// It is a light source, so nothing shades it, but it fades with the engine light map like all else (invariant #4).

#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_figure_grain.gdshaderinc"

uniform float speed = 1.0;

varying vec3 at;
varying float hot;

void vertex() {
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	at = MODEL_MATRIX[3].xyz;
	float wide = length(MODEL_MATRIX[0].xyz);
	hot = length(MODEL_MATRIX[2].xyz) / wide;
	vec3 p = at + side * VERTEX.x * wide + MODEL_MATRIX[1].xyz * VERTEX.y + INV_VIEW_MATRIX[2].xyz * 0.08;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	UV = vec2(VERTEX.x * 2.0, VERTEX.y);
}

void fragment() {
	float t = TIME * speed + fract(at.x * 0.37 + at.y * 1.91 + at.z * 0.73) * 40.0;
	float y = UV.y;
	float lean = (n3(vec3(3.0, y * 1.6 - t * 1.3, at.x)) - 0.5) * 0.5 * y;
	vec2 q = vec2(UV.x + lean, y);
	float n = n3(vec3(q.x * 2.6, q.y * 3.2 - t * 2.3, t * 0.55)) * 0.62 + n3(vec3(q.x * 6.0, q.y * 6.6 - t * 4.1, t * 0.9 + 9.0)) * 0.38;
	float wide = 0.80 * pow(clamp(y * 6.0 + 0.30, 0.0, 1.0), 0.5) * pow(max(1.0 - y, 0.0), 0.58);   // a drop: round at the foot, thin at the top
	float body = 1.0 - abs(q.x) / max(wide, 0.001);
	float heat = body + (n - 0.52) * (0.8 + 2.6 * y);
	float a = smoothstep(0.0, 0.34, heat) * smoothstep(0.0, 0.10, y + 0.02) * (1.0 - smoothstep(0.72, 1.0, y)) * (1.0 - smoothstep(0.86, 1.0, abs(UV.x)));
	vec3 c = mix(vec3(0.30, 0.025, 0.006), vec3(0.72, 0.125, 0.014), smoothstep(0.05, 0.55, heat - y * 0.25));
	c = mix(c, vec3(1.35, 0.72, 0.20), smoothstep(0.45, 0.95, heat - y * 1.05) * clamp(hot * 1.6 - 0.6, 0.0, 1.0));
	ALBEDO = c * mix(0.25, 1.0, hot) * remake_light_sample(at);
	ALPHA = a * 0.92;
}
