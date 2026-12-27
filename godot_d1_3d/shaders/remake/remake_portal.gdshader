shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The Town Portal and the red one (plan item 116, scripts/remake/fx/missile_fx.gd _build_portal). Of the original it keeps
// what makes it a portal: an oval taller than a man that the floor cuts off, clots of light running round its rim, and a middle
// one can look through; it opens from an upright slit of white light. New is all the rest: the rim licks and crackles, its
// light winds inwards like water down a drain, sparks rise from it and the floor before it is lit. HDR on purpose: the layer's
// glow makes bloom of what is above 1. ALBEDO is added as it is, ALPHA darkens what lies behind. No fog on it: Town's fog would
// add its grey over the whole mesh, a square frame round the portal and another on the floor (the owner's picture, 2026-12-27).

#include "res://shaders/remake/remake_noise.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.05, 0.13, 0.95);
uniform vec3 body : source_color = vec3(0.22, 0.48, 1.0);
uniform vec3 hot : source_color = vec3(0.78, 0.9, 1.0);
uniform vec2 size = vec2(3.0, 3.4);      // of the mesh
uniform bool on_floor = false;           // the light before it
instance uniform float age = 100.0;      // seconds since it began to open

const vec2 MIDDLE = vec2(0.0, 1.16);
const vec2 RADII = vec2(0.68, 1.30);
const float OPENS = 0.9;

vec2 turned(vec2 v, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// Bright threads where the noise crosses its middle.
float threads(float n, float thin) {
	return pow(clamp(1.0 - abs(n - 0.47) * 3.2, 0.0, 1.0), thin);
}

float sparks(vec2 p, float cells, float speed, float seed) {
	vec2 g = vec2(p.x + 0.10 * sin(p.y * 3.0 + seed), p.y - TIME * speed) * cells;
	vec2 cell = floor(g);
	vec2 rnd = hash22(cell + seed);
	float there = step(0.80, hash12(cell + seed * 3.7));
	float d = length((fract(g) - 0.25 - 0.5 * rnd) * vec2(1.0, 0.55));
	return there * (1.0 - smoothstep(0.0, 0.13, d)) * (0.5 + 0.5 * sin(TIME * 9.0 + rnd.x * 40.0));
}

void fragment() {
	float left = 1.0 - clamp(age / OPENS, 0.0, 1.0);
	float grown = 1.0 - left * left;
	if (on_floor) {
		vec2 g = turned((UV - 0.5) * size, PI * 0.25) / vec2(1.45 * mix(0.25, 1.0, grown), 0.95);
		float glow = exp(-dot(g, g) * 1.9);
		float moving = 0.75 + 0.5 * fbm(g * 1.7 + vec2(TIME * 0.35, -TIME * 0.5));
		ALBEDO = (body * 0.55 + deep * 0.5) * glow * moving * grown;
		ALPHA = 0.0;
	} else {
		vec2 p = vec2((UV.x - 0.5) * size.x, (1.0 - UV.y) * size.y);
		vec2 q = (p - MIDDLE) / (RADII * vec2(mix(0.04, 1.0, grown), clamp(age / 0.25, 0.15, 1.0)));
		float r = length(q);
		vec2 dir = q / max(r, 0.001);
		float lick = vnoise(dir * 3.0 + vec2(0.0, -TIME * 1.3) + 5.0) + 0.5 * vnoise(dir * 7.0 + vec2(TIME * 1.9, -TIME * 0.8) + 31.0);
		float edge = r - (lick - 0.75) * 0.11;
		float wind = log(max(r, 0.06));
		float flow = fbm(turned(q, TIME * 0.9 + 2.4 * wind) * 2.3 + 40.0);
		float fine = fbm(turned(q, TIME * 1.5 + 3.6 * wind) * 4.6 + 80.0);

		float band = smoothstep(0.44, 0.93, edge) * (1.0 - smoothstep(0.98, 1.05, edge));
		float line = exp(-pow((edge - 0.985) / 0.03, 2.0));
		float halo = step(1.0, edge) * exp(-(edge - 1.0) * 6.5);
		float well = 1.0 - smoothstep(0.55, 1.0, edge);
		float clots = smoothstep(0.50, 0.72, flow);
		float thread = threads(fine, 5.0);

		vec3 c = deep * band * (0.9 + 1.7 * flow);
		c += body * (band * (1.9 * clots + 1.3 * thread) + 1.1 * line);
		c += hot * (band * clots * (0.25 + 2.0 * thread) + line * (0.5 + 1.0 * clots));
		c += deep * halo * (0.35 + 0.75 * lick);
		c += body * well * threads(flow, 7.0) * 0.75 * smoothstep(0.02, 0.5, r);
		c += deep * well * 0.10;
		float near_rim = exp(-pow((r - 1.0) / 0.42, 2.0)) * grown;
		c += hot * near_rim * (2.2 * sparks(p, 6.0, 0.55, 3.0) + 1.6 * sparks(p, 10.0, 0.9, 17.0));
		// the slit it opens from
		float flash = 1.0 - smoothstep(0.12, 0.80, age);
		c += hot * flash * 1.7 * exp(-r * r * 5.0);

		float ground = smoothstep(0.0, 0.05, p.y);
		// nothing reaches the border of the mesh
		vec2 b = smoothstep(vec2(0.0), vec2(0.12), 0.5 - abs(UV - 0.5));
		ground *= b.x * smoothstep(0.0, 0.1, UV.y);
		ALBEDO = c * ground;
		ALPHA = clamp(well * 0.58 * grown + band * 0.55, 0.0, 1.0) * ground;
	}
}
