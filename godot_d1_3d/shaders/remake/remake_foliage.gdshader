shader_type spatial;

// Remake foliage: two greens split by how much a surface faces the sky, leafy clumps, light shining
// through (BACKLIGHT), and a wind sway that grows with height above the ground (model space y).

#include "res://shaders/remake/remake_noise.gdshaderinc"

uniform vec4 dark_color : source_color = vec4(0.12, 0.26, 0.08, 1.0);
uniform vec4 light_color : source_color = vec4(0.38, 0.55, 0.16, 1.0);
uniform float sway = 0.035;
uniform float sway_from = 0.9;

varying vec3 lpos;
varying float up;

void vertex() {
	lpos = VERTEX;
	up = NORMAL.y;
	vec3 wp = NODE_POSITION_WORLD;
	float k = max(VERTEX.y - sway_from, 0.0);
	float t = TIME * 1.3 + wp.x * 0.7 + wp.z * 0.5;
	VERTEX.x += sin(t + VERTEX.y * 1.7) * sway * k;
	VERTEX.z += cos(t * 0.8 + VERTEX.x * 1.3) * sway * 0.6 * k;
}

void fragment() {
	float clumps = fbm(lpos.xz * 4.0 + lpos.y * 3.0);
	float leaves = vnoise(lpos.xz * 21.0 + lpos.y * 17.0);
	float sky = smoothstep(-0.4, 0.9, up);
	vec3 c = mix(dark_color.rgb, light_color.rgb, sky * 0.75 + clumps * 0.35);
	c *= 0.82 + 0.3 * leaves;
	ALBEDO = c;
	ROUGHNESS = 0.8;
	AO = mix(0.55, 1.0, sky * 0.6 + clumps * 0.4);
	AO_LIGHT_AFFECT = 0.5;
	BACKLIGHT = c * 0.45;
}
