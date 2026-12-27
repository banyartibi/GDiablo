shader_type spatial;
render_mode cull_disabled, shadows_disabled;

// Lava (plan item 95; owner 2026-12-23: "rendes folyadék"). A thick, slowly turning melt after the original: in the Caves it glows
// all over, from red to orange-yellow, without the old mosaic of black plates; Hell's sea (`veins`) is black with thin red veins.
// The ground is bent by two drifting noises, so the streaks stretch, fold and part as a heavy liquid's do. EMISSION: lava is its
// own light and the engine draws it bright in the dark too. In a pool (`pool`) uv.x is 0 at the bank and 1 out in the open.

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_view.gdshaderinc"

uniform vec3 melt_dark = vec3(0.62, 0.070, 0.002);
uniform vec3 melt_hot = vec3(0.86, 0.285, 0.006);
uniform vec3 melt_core = vec3(0.98, 0.560, 0.040);
uniform vec3 crust_color = vec3(0.230, 0.040, 0.016);
uniform float veins : hint_range(0.0, 1.0) = 0.0;
uniform float pool = 0.0;            // 1: a pool, uv.x tells how far the bank is
uniform vec2 flow = vec2(0.030, 0.018);
uniform float glow = 1.35;           // emission of the hottest melt (HDR, blooms)
uniform float palette_gamma = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!remake_depth_view(CAMERA_VISIBLE_LAYERS)) {
	vec2 p = world_pos.xz;
	float t = TIME;
	float bank = mix(1.0, UV.x, pool);
	vec2 bend = vec2(vnoise(p * 0.9 + vec2(t * 0.045, 3.1)), vnoise(p * 0.9 + vec2(8.3, -t * 0.038))) - 0.5;
	// Hell's veins lie finer and flatter on the screen
	vec2 q = mix(p, vec2((p.x - p.y) * 0.62, (p.x + p.y) * 1.15), veins) * 1.9 + bend * mix(1.6, 1.2, veins) + flow * t;
	float a = vnoise(q);
	float b = vnoise(q * 2.3 + a * 1.5 - flow.yx * t * 2.0);
	float c = vnoise(q * mix(5.1, 3.7, veins) + b * 1.2 + flow * t * 3.0);
	float ridge_b = 1.0 - abs(2.0 * b - 1.0);
	float ridge_c = 1.0 - abs(2.0 * c - 1.0);
	// heat of a melt that glows all over: broad swirls with bright seams where the skin is pulled apart
	float swirl = 0.36 * a + 0.34 * b + 0.24 * c + 0.16 * pow(ridge_b, 4.0);
	// heat of the black sea: only the seams glow
	vec2 soft = vec2(fwidth(ridge_b), fwidth(ridge_c)) * 0.7;      // far off the veins melt together instead of flickering
	float thread = max(smoothstep(0.70 - soft.y, 0.98 + soft.y, ridge_c) * (0.15 + 0.85 * smoothstep(0.30, 0.70, a)), smoothstep(0.82 - soft.x, 1.0 + soft.x, ridge_b) * 0.85);
	float heat = mix(swirl, thread, veins);
	heat -= (1.0 - smoothstep(0.0, 0.45, bank)) * mix(0.16, 0.25, veins);         // cooler where it touches rock
	heat += 0.05 * sin(t * 0.9 + a * 9.0);
	vec3 melt = mix(melt_dark, melt_hot, smoothstep(0.20, 0.55, heat));
	melt = mix(melt, melt_core, smoothstep(0.52, 0.86, heat));
	// a thin skin where it cools: soft-edged rafts that drift with the melt, few in the Caves
	float skin = (1.0 - smoothstep(0.16, 0.34, heat)) * mix(0.70, 1.0, veins);
	// the bank's shadow on the melt
	float under = mix(0.30, 1.0, smoothstep(0.0, 0.10, bank + (c - 0.5) * 0.05));
	vec3 lin = pow(pow(max(mix(melt, crust_color, skin), vec3(0.0)), vec3(palette_gamma)), vec3(2.2));
	ALBEDO = lin * 0.15;
	EMISSION = lin * glow * under * mix(1.0, 0.6, skin);
	ROUGHNESS = mix(0.30, 0.75, skin);
	SPECULAR = 0.25;
	// relief from the screen's own differences: no second round of noise (Hell's sea fills the screen)
	vec2 dp = vec2(length(dFdx(p)), length(dFdy(p))) + 1e-4;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-dFdx(heat) / dp.x * 0.05, 1.0, -dFdy(heat) / dp.y * 0.05)), 0.0)).xyz);
	}
}
