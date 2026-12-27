shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// The cloud a Counselor vanishes in and steps out of: it rises from his feet, closes over him and thins out, as in the
// original's sprite. A picture that always faces the camera; on the engine's light map (engine invariant #4).

#include "res://shaders/remake/remake_light_map.gdshaderinc"

uniform float progress = 0.0;      // 0 he stands there, 1 he is gone

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[3].z += 0.5;  // in front of him
}

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float n2(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);                      // the feet at y = 0
	float top = mix(0.22, 0.95, smoothstep(0.05, 0.60, progress));
	float wide = mix(0.24, 0.44, smoothstep(0.0, 0.50, progress));
	vec2 q = vec2(p.x / wide, (p.y - 0.42 * top) / (0.58 * top));
	vec2 drift = vec2(0.0, -progress * 3.0);
	float n = 0.6 * n2(p * 7.0 + drift) + 0.3 * n2(p * 15.0 + drift * 1.6) + 0.1 * n2(p * 34.0 + drift * 2.2);
	float body = 1.0 - length(q) + (n - 0.5) * 1.1;
	float thick = smoothstep(0.0, 0.10, progress) * (1.0 - smoothstep(0.72, 0.98, progress));
	float core = smoothstep(0.35, 1.0, body) * (1.0 - smoothstep(0.2, 0.8, p.y));
	ALBEDO = remake_light_map_apply(mix(vec3(0.12, 0.16, 0.42), vec3(0.72, 0.74, 0.78), core), NODE_POSITION_WORLD);
	ALPHA = smoothstep(0.0, 0.35, body) * thick * 0.92;
}
