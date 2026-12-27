// Shared procedural noise for the Remake materials (hash, value noise, fbm, Voronoi).

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

#if CURRENT_RENDERER == RENDERER_MOBILE
// A phone (plan item 88): the same noise, read from pictures that hold it (tools/make_noise_maps.py, set by
// scripts/remake/remake_noise_maps.gd). A floor pixel asks for about 50 values; worked out one by one they were most of
// a frame there. The pictures repeat after 256 and 32 units.
global uniform sampler2D remake_noise_value : filter_linear, repeat_enable;
global uniform sampler2D remake_noise_field : filter_linear, repeat_enable;
global uniform sampler2D remake_noise_cells : filter_linear, repeat_enable;

float vnoise(vec2 p) {
	vec2 f = fract(p);
	return textureLod(remake_noise_value, (floor(p) + f * f * (3.0 - 2.0 * f) + 0.5) / 256.0, 0.0).r;
}

float fbm(vec2 p) {
	return textureLod(remake_noise_field, p / 32.0, 0.0).r;
}

vec3 voronoi(vec2 p) {
	vec2 d = textureLod(remake_noise_cells, p / 32.0, 0.0).rg;
	return vec3(d.x * 1.2, d.y, texelFetch(remake_noise_cells, ivec2(floor(p * 32.0)) & ivec2(1023), 0).b);
}
#else
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return s;
}

// x: distance to the nearest site, y: distance to the cell edge (F2 - F1), z: id of the nearest cell
vec3 voronoi(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 id = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = 0.15 + 0.7 * hash22(n + g);
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; id = n + g; }
			else if (d < d2) { d2 = d; }
		}
	}
	return vec3(d1, d2 - d1, hash12(id));
}
#endif

// Tangent-space normal from a height function sampled at p, p + (e, 0) and p + (0, e).
vec3 height_normal(float h0, float hu, float hv, float e, float strength) {
	return normalize(vec3(-(hu - h0) / e * strength, -(hv - h0) / e * strength, 1.0));
}
