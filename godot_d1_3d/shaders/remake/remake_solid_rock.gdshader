shader_type spatial;

// The ground of the Caves and the Hive (item 92, after the original): one skin over the floor, the slope that rises from
// it and the flat top of the solid mass (scripts/remake/dungeon/caves_terrain.gd). UV.x: 1 on the mass's top; UV.y: how
// deep in shadow (behind timber, in a hole). Lit by the engine's light map like the other dungeon materials.

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_view.gdshaderinc"

uniform float palette_gamma = 1.0;
uniform float hive = 0.0;            // 0 the Caves' rock with stones in it; 1 the Hive's flakes, and bubbles on top
uniform float top_y = 1.9;
uniform float wetness = 0.0;
uniform float relief = 1.0;
// authored in sRGB, linearised below, like the other dungeon materials
uniform vec3 ground_light = vec3(0.43, 0.32, 0.31);
uniform vec3 ground_dark = vec3(0.24, 0.17, 0.17);
uniform vec3 stone_light = vec3(0.42, 0.34, 0.34);
uniform vec3 stone_dark = vec3(0.15, 0.12, 0.13);
uniform vec3 top_light = vec3(0.25, 0.13, 0.13);
uniform vec3 top_dark = vec3(0.14, 0.07, 0.075);
uniform vec3 face_tint = vec3(1.0);

varying vec3 world_pos;
varying vec3 world_normal;

// Voronoi stones with a flat, tilted face each. x: distance to the cell's edge, y: the cell's hash, z: the tilt's height
#if CURRENT_RENDERER == RENDERER_MOBILE
vec3 stones(vec2 p) {
	ivec2 t = ivec2(floor(p * 32.0)) & ivec2(1023);
	return vec3(textureLod(remake_noise_cells, p / 32.0, 0.0).g, texelFetch(remake_noise_cells, t, 0).b,
		texelFetch(remake_noise_field, t, 0).g - 0.5);
}
#else
vec3 stones(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 id = vec2(0.0);
	vec2 rel = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + 0.15 + 0.7 * hash22(n + g) - f;
			float d = dot(r, r);
			if (d < d1) { d2 = d1; d1 = d; id = n + g; rel = r; }
			else if (d < d2) { d2 = d; }
		}
	}
	vec2 tilt = hash22(id + 7.0) - 0.5;
	return vec3(sqrt(d2) - sqrt(d1), hash12(id + 3.0), dot(rel, tilt));
}
#endif

// x: height, y: how much stone (or bubble, flake), z: a tone 0..1
vec3 rock_ground(vec2 p) {
	vec2 w = p + (vec2(vnoise(p * 1.9), vnoise(p * 1.9 + 31.0)) - 0.5) * 0.45;
	float wave = fbm(w * 1.5);
	vec3 s = stones(w * 2.3);
	float big = step(0.86, s.y) * smoothstep(0.10, 0.24, s.x);
	vec3 q = stones(p * 8.5 + 5.0);
	float small = step(0.86, q.y) * smoothstep(0.10, 0.26, q.x) * (1.0 - big);
	// long low waves across the slope, broken by ridges
	float ridge = 1.0 - abs(2.0 * vnoise(vec2(w.x + w.y, w.x - w.y) * vec2(1.3, 2.6)) - 1.0);
	float h = wave * 0.46 + ridge * ridge * 0.10 + big * (0.09 + s.z * 0.34) + small * (0.030 + q.z * 0.06) + vnoise(p * 27.0) * 0.016;
	return vec3(h, max(big, small * 0.7), big > 0.0 ? fract(s.y * 37.0) : fract(q.y * 41.0));
}

vec3 rock_top(vec2 p) {
	vec3 q = stones(p * 5.5 + 9.0);
	float small = step(0.88, q.y) * smoothstep(0.12, 0.30, q.x);
	return vec3(fbm(p * 2.4) * 0.14 + small * 0.03 + vnoise(p * 17.0) * 0.035, small, fract(q.y * 41.0));
}

vec3 hive_ground(vec2 p) {
	vec2 q = vec2((p.x - p.y) * 1.9, (p.x + p.y) * 2.7);   // along the screen: a flake is wide and flat there
	q += (vec2(vnoise(p * 2.3), vnoise(p * 2.3 + 17.0)) - 0.5) * 1.6;
	vec3 v = voronoi(q);
	float dome = smoothstep(0.04, 0.46, v.y);
	return vec3((0.06 + 0.94 * dome * (0.55 + 0.45 * v.z)) * 0.10, dome, v.z);
}

vec3 hive_top(vec2 p) {
	vec3 r = voronoi(p * 2.5);   // cups, one beside the other: a bright rim round a dark shining ball
	vec3 r2 = voronoi(p * 4.6 + 13.0);   // small ones between them
	if (r.x > 0.47 + 0.10 * r.z) {
		r = r2;
	}
	float size = 0.40 + 0.10 * r.z;
	float inside = 1.0 - smoothstep(size - 0.10, size - 0.05, r.x);
	float rim = smoothstep(size - 0.10, size - 0.04, r.x) * (1.0 - smoothstep(size + 0.02, size + 0.07, r.x)) * smoothstep(0.02, 0.07, r.y);
	float ball = inside * sqrt(max(0.0, 1.0 - pow(r.x / size, 2.0)));
	return vec3(rim * 0.10 + ball * 0.13, max(rim, ball * 0.55), r.z);
}

vec3 skin(vec2 p, bool top) {
	if (hive > 0.5) {
		return top ? hive_top(p) : hive_ground(p);
	}
	return top ? rock_top(p) : rock_ground(p);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n0 = normalize(world_normal);
	float side = length(n0.xz);
	float light = remake_light_sample(world_pos);
	if (side > 0.15) {   // a slope takes the light of the floor before it
		vec3 front = vec3(n0.x, 0.0, n0.z) / side;
		light = mix(light, max(remake_light_sample(world_pos + front * 0.6), light), smoothstep(0.15, 0.55, side));
	}
	light *= 1.0 - UV.y;
	if (light > REMAKE_LIGHT_DARK && !remake_depth_view(CAMERA_VISIBLE_LAYERS)) {
		// the skin is laid from above and slides with the height: on the slopes that face the camera (+x, +z) it
		// keeps its scale, and it runs from the floor up to the top without a seam
		vec2 p = world_pos.xz - world_pos.y * 0.7;
		bool top = UV.x + (vnoise(p * 5.0) - 0.5) * 0.5 > 0.5;
		vec3 k = skin(p, top);
		float grain = 0.80 + 0.40 * vnoise(p * 19.0);
		vec3 c;
		float ao = 1.0;
		if (hive > 0.5) {
			c = mix(top ? top_dark : ground_dark, top ? top_light : ground_light, k.y * (0.45 + 0.55 * k.z));
			ao = 0.35 + 0.65 * k.y;
			if (!top) {
				c *= mix(vec3(1.0), face_tint, smoothstep(0.05, 0.30, world_pos.y));
			}
		} else {
			c = mix(top ? top_dark : ground_dark, top ? top_light : ground_light, clamp(k.x * 2.6 - 0.10, 0.0, 1.0));
			c = mix(c, mix(stone_dark, stone_light, k.z * k.z), k.y * (top ? 0.45 : 0.75));
			ao = 1.0 - 0.4 * (1.0 - smoothstep(0.05, 0.30, k.x)) * (top ? 0.0 : 1.0);
			// the crest: broken and dark under the edge of the top
			float crest = top ? 0.0 : smoothstep(top_y - 0.55, top_y - 0.08, world_pos.y + (vnoise(p * 3.0) - 0.5) * 0.35);
			c *= (1.0 - 0.62 * crest) * mix(1.0, 0.70, smoothstep(0.30, 0.85, side));
		}
		c *= grain;
		vec3 lit = pow(pow(max(c, vec3(0.0)), vec3(palette_gamma)), vec3(2.2));
		ALBEDO = lit * light;
		ROUGHNESS = mix(0.95, 0.42, wetness * k.y);
		SPECULAR = 0.5 * light;
		AO = ao;
		AO_LIGHT_AFFECT = 0.6;
		float e = 0.012;
		vec2 g = vec2(skin(p + vec2(e, 0.0), top).x - k.x, skin(p + vec2(0.0, e), top).x - k.x) / e * relief;
		vec3 nw = normalize(n0 - vec3(g.x, -(g.x + g.y) * 0.5 * side, g.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	} else {
		// full dark: the mean of the pattern, the least light still shows a trace of colour
		vec3 mean = mix(mix(ground_dark, ground_light, 0.4), mix(top_dark, top_light, 0.4), step(0.5, UV.x));
		ALBEDO = pow(pow(mean, vec3(palette_gamma)), vec3(2.2)) * light;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	}
}
