shader_type spatial;

// Water and acid in the levels (plan item 95; owner 2026-12-23: "rendes folyadék"): slow streaks that bend and fold, a wet, moving
// surface that catches the lights, bubbles that rise and burst, a thin line of foam at the bank. Water is darkened by the engine's
// light map like the ground; the Hive's acid keeps `own_light`, as the engine draws it bright in the dark.
// uv.x is 0 at the bank and 1 out in the open (shore_kit.gd).

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_view.gdshaderinc"

uniform vec3 deep_color = vec3(0.27, 0.195, 0.004);      // the Poisoned Water, after the original's l3pfoul palette
uniform vec3 shallow_color = vec3(0.52, 0.475, 0.030);
uniform vec3 clean_deep = vec3(0.008, 0.030, 0.27);        // the same pool once the quest is done (l3pwater)
uniform vec3 clean_shallow = vec3(0.110, 0.190, 0.56);
uniform float clean : hint_range(0.0, 1.0) = 0.0;
uniform float own_light : hint_range(0.0, 1.0) = 0.0;
uniform float bubbles : hint_range(0.0, 1.0) = 0.0;
uniform float swirl : hint_range(0.0, 1.0) = 0.5;
uniform float palette_gamma = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// One bubble in some squares of a grid: x its height, y its rim, zw the slope of its dome
vec4 bubble(vec2 p, float t) {
	vec2 i = floor(p);
	vec2 h = hash22(i);
	float life = fract(t * (0.10 + 0.16 * h.x) + h.y * 7.0);
	float turn = floor(t * (0.10 + 0.16 * h.x) + h.y * 7.0);
	vec2 h2 = hash22(i + turn * 13.7);
	if (h2.x > bubbles * 0.75) {
		return vec4(0.0);
	}
	vec2 d = fract(p) - (0.3 + 0.4 * h2);
	float r = 0.27 * (0.22 + 0.78 * h.x * h.x) * smoothstep(0.0, 0.7, life);
	float l = length(d);
	if (life > 0.82) {                                  // burst: a ring that runs out
		float o = r * (1.0 + (life - 0.82) * 4.0);
		return vec4(0.0, (1.0 - smoothstep(0.0, 0.035, abs(l - o))) * (1.0 - life) * 4.0, 0.0, 0.0);
	}
	float dome = sqrt(max(1.0 - l * l / (r * r + 1e-5), 0.0));
	return vec4(dome, smoothstep(r * 0.72, r * 0.95, l) * step(l, r), d / (r + 1e-3) * step(l, r));
}

void fragment() {
	vec2 p = world_pos.xz;
	float t = TIME;
	float light = remake_light_sample(world_pos);
	if ((light > REMAKE_LIGHT_DARK || own_light > 0.0) && !remake_depth_view(CAMERA_VISIBLE_LAYERS)) {
		vec2 bend = vec2(vnoise(p * 1.1 + vec2(t * 0.06, 1.7)), vnoise(p * 1.1 + vec2(6.1, -t * 0.05))) - 0.5;
		// streaks lie flat on the screen, as the original's ripples do
		vec2 s = vec2(p.x - p.y, (p.x + p.y) * 2.2);
		vec2 q = s * 1.5 + bend * 2.8 * swirl;
		float a = vnoise(q + vec2(t * 0.05, 0.0));
		float b = vnoise(q * 2.7 + a * 1.6 + vec2(-t * 0.13, t * 0.09));
		float c = vnoise(q * 6.3 + b * 1.4 + vec2(t * 0.21, -t * 0.16));
		float h = 0.45 * a + 0.35 * b + 0.20 * c;
		float streak = 1.0 - abs(2.0 * b - 1.0);
		vec3 deep = mix(deep_color, clean_deep, clean);
		vec3 shallow = mix(shallow_color, clean_shallow, clean);
		vec3 col = mix(deep, shallow, smoothstep(0.25, 0.75, h) * 0.75 + 0.25 * pow(streak, 6.0) * (0.4 + 0.6 * c));
		float edge = UV.x + (c - 0.5) * 0.10;
		col = mix(col, shallow * 1.05, (1.0 - smoothstep(0.05, 0.42, edge)) * 0.45);                 // shallows
		float foam = (1.0 - smoothstep(0.015, 0.05, abs(edge - 0.10 - 0.03 * sin(t * 0.8 + a * 8.0)))) * smoothstep(0.35, 0.7, c);
		col = mix(col, shallow * 1.5 + 0.03, foam * 0.40);
		vec4 bub = bubbles * (1.0 - clean) > 0.0 ? bubble(p * 2.3 + bend * 0.5, t) * (1.0 - clean) : vec4(0.0);
		col = mix(col, shallow * 1.25, bub.x * 0.45);
		col = mix(col, shallow * 1.6 + 0.04, bub.y * 0.50);
		float under = mix(0.32, 1.0, smoothstep(0.0, 0.11, edge));                                        // the bank's shadow
		vec3 lin = pow(pow(max(col, vec3(0.0)), vec3(palette_gamma)), vec3(2.2)) * under;
		ALBEDO = lin * light * (1.0 - own_light);
		EMISSION = lin * own_light;
		ROUGHNESS = 0.10;
		SPECULAR = 0.65 * max(light, own_light * 0.6);
		vec2 dp = vec2(length(dFdx(p)), length(dFdy(p))) + 1e-4;
		vec3 n = vec3(-dFdx(h) / dp.x * 0.035 + bub.z * 0.9, 1.0, -dFdy(h) / dp.y * 0.035 + bub.w * 0.9);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	} else {
		ALBEDO = pow(pow(mix(mix(deep_color, shallow_color, 0.5), mix(clean_deep, clean_shallow, 0.5), clean), vec3(palette_gamma)), vec3(2.2)) * light;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	}
}
