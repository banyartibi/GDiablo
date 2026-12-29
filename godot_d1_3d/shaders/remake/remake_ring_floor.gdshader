shader_type spatial;

// The Crypt's floor (item 151), after the original: a stone ring on every corner of the cells, a disc in its middle, brown insets
// between them and a four-pointed one in the middle of each cell. Where the original has its lava flowers (inlay_map, a texel per
// cell, cathedral_blood.gd) the star's four arms hold melt; loose grit and broken stones lie where they do there. Lit by the
// engine's light map; palette_gamma is Rule #4's exponent.

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_view.gdshaderinc"

uniform sampler2D inlay_map : filter_linear, repeat_disable, hint_default_black;   // r: a lava flower, g: grit, b: broken stones
uniform float palette_gamma = 1.0;
uniform float normal_strength = 1.0;
uniform float melt_glow = 1.0;
// sRGB values, linearised below
uniform vec3 slab_light = vec3(0.40, 0.39, 0.43);
uniform vec3 slab_dark = vec3(0.25, 0.245, 0.275);
uniform vec3 dust_color = vec3(0.30, 0.19, 0.155);     // the insets
uniform vec3 joint_color = vec3(0.075, 0.055, 0.055);
uniform vec3 rubble_color = vec3(0.34, 0.33, 0.36);

const float DISC = 0.195;
const float INSET = 0.335;
const float BAND = 0.490;
const float STAR = 0.375;      // how far its points reach

varying vec3 world_pos;

// the carved pattern's height: 0 the insets' ground, 1 the stone's top
float carved(vec2 p) {
	vec2 q = p - round(p);
	float r = length(q);
	float disc = 1.0 - smoothstep(DISC - 0.035, DISC + 0.012, r);
	float band = smoothstep(INSET - 0.012, INSET + 0.035, r);
	vec2 d = abs(p - floor(p) - 0.5);
	float star = smoothstep(BAND - 0.020, BAND + 0.025, r) * (1.0 - smoothstep(STAR - 0.03, STAR + 0.015, max(d.x, d.y)));
	// a shallow groove along the band's middle, as a turned stone has
	float groove = 1.0 - smoothstep(0.0, 0.022, abs(r - 0.415));
	return max(disc * 0.92, band * (1.0 - star) * (1.0 - 0.22 * groove));
}

// one arm of the flower: a tulip that opens outward along `a`
float petal(float a, float b) {
	float w = mix(0.055, 0.195, smoothstep(0.13, 0.30, a));
	float d = abs(b) / w;
	float foot = smoothstep(0.115, 0.150, a);
	float head = 1.0 - smoothstep(0.405, 0.440, a + 0.05 * d * d + 0.075 * exp(-b * b * 420.0));
	return foot * head * (1.0 - smoothstep(0.86, 1.02, d));
}

float flower(vec2 d) {
	vec2 a = abs(d);
	return a.x > a.y ? petal(a.x, d.y) : petal(a.y, d.x);
}

float height(vec2 p, float grit, float broken) {
	float h = carved(p);
	if (broken > 0.0) {
		vec3 v = voronoi(p * 3.4 + 5.0);
		float gone = step(1.0 - broken * 0.55, v.z);
		h = mix(h, h * 0.35 - 0.25, gone) - broken * 0.6 * (1.0 - smoothstep(0.0, 0.05, v.y));
	}
	if (grit > 0.0) {
		vec3 v = voronoi(p * 10.5);
		float stone = (1.0 - smoothstep(0.10, 0.42, v.x)) * step(v.z, grit);
		h = mix(h, 0.75 + 0.9 * stone * (0.5 + 0.5 * v.z), smoothstep(0.05, 0.4, grit) * step(v.z, grit + 0.1));
	}
	return h;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	if (remake_depth_view(CAMERA_VISIBLE_LAYERS)) {
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		float light = remake_light_sample(world_pos);
		vec2 cell = floor(p);
		vec2 d = p - cell - 0.5;
		float melt = 0.0;
		bool blooms = texelFetch(inlay_map, ivec2(cell), 0).r > 0.5;
		if (blooms) {
			melt = flower(d);
		}
		if (light > REMAKE_LIGHT_DARK) {
			vec2 loose = texture(inlay_map, p / REMAKE_LIGHT_CELLS).gb;
			float n = fbm(p * 2.3);
			float fine = vnoise(p * 21.0);
			float grit = smoothstep(0.34, 0.86, loose.x + (vnoise(p * 4.0) - 0.5) * 0.5);
			float broken = smoothstep(0.34, 0.72, loose.y + (n - 0.5) * 0.6);
			float h = height(p, grit, broken);

			vec2 q = p - round(p);
			float r = length(q);
			vec2 id = round(p);
			// every ring is a stone of its own shade, its disc another
			float tone = hash12(id + (r < DISC + 0.01 ? 40.0 : 0.0));
			vec3 stone = mix(slab_dark, slab_light, 0.18 + 0.42 * tone + 0.55 * (n - 0.25));
			stone *= 0.84 + 0.30 * fine;
			vec3 inset = dust_color * (0.62 + 0.50 * n + 0.30 * fine);
			float top = smoothstep(0.35, 0.75, h);
			vec3 c = mix(inset, stone, top);
			// where the stone breaks off to the inset: a worn, pale edge above and shadow in the corner below
			float edge = smoothstep(0.30, 0.62, h) * (1.0 - smoothstep(0.62, 0.97, h));
			c = mix(c, slab_light * 1.35, edge * 0.42 * (0.4 + 0.8 * n));
			float corner = smoothstep(0.02, 0.22, h) * (1.0 - smoothstep(0.22, 0.45, h));
			c = mix(c, joint_color, corner * 0.75);

			// hairline cracks over some stones
			if (n > 0.46) {
				vec3 v = voronoi(p * 2.1 + 3.0);
				float crack = (1.0 - smoothstep(0.0, 0.022, v.y + (fine - 0.5) * 0.02)) * smoothstep(0.46, 0.56, n);
				c = mix(c, joint_color, crack * 0.8);
				h -= crack * 0.35;
			}
			if (broken > 0.0) {
				c = mix(c, joint_color * 1.1, (1.0 - smoothstep(-0.55, 0.05, h)) * broken * 0.8);
			}
			if (grit > 0.0) {
				vec3 v = voronoi(p * 10.5);
				float has = step(v.z, grit) * smoothstep(0.05, 0.4, grit);
				vec3 pebble = mix(rubble_color, dust_color, step(0.72, fract(v.z * 7.3)) * 0.7) * (0.55 + 0.75 * fract(v.z * 3.7));
				c = mix(c, mix(pebble, joint_color, smoothstep(0.26, 0.50, v.x)), has);
			}

			float rim = 0.0;
			if (blooms) {
				// the melt lies in a groove with a dark, burnt lip; the stone round it takes its warmth
				float near = 1.0 - smoothstep(0.30, 0.52, length(d));
				c = mix(c, c * vec3(1.75, 0.95, 0.60), near * 0.75);
				rim = smoothstep(0.02, 0.5, melt) * (1.0 - smoothstep(0.5, 0.95, melt));
				c = mix(c, joint_color * 0.6, rim * 0.85);
				h = mix(h, 0.12, melt);
			}

			vec3 lit = pow(pow(max(c, vec3(0.0)), vec3(palette_gamma)), vec3(2.2));
			ALBEDO = lit * light * (1.0 - 0.9 * smoothstep(0.6, 1.0, melt));
			ROUGHNESS = mix(0.90, 0.36 + 0.20 * n, top * (1.0 - grit));   // the rings are polished, as the walls are
			METALLIC = 0.36 * top * (1.0 - grit) * light;
			SPECULAR = 0.45 * light;
			AO = mix(0.55, 1.0, smoothstep(0.0, 0.5, h));
			AO_LIGHT_AFFECT = 0.5;

			float e = 0.007;
			float hu = height(p + vec2(e, 0.0), grit, broken);
			float hv = height(p + vec2(0.0, e), grit, broken);
			float h0 = height(p, grit, broken);
			float k = 0.021 * normal_strength * (1.0 - smoothstep(0.3, 0.8, melt));
			vec3 nw = normalize(vec3(-(hu - h0) / e * k, 1.0, -(hv - h0) / e * k));
			NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
		} else {
			float top = smoothstep(0.35, 0.75, carved(p));   // the least light still shows the pattern
			vec3 mean = mix(dust_color * 0.8, mix(slab_dark, slab_light, 0.45), top);
			ALBEDO = pow(pow(mean, vec3(palette_gamma)), vec3(2.2)) * light;
			ROUGHNESS = 0.9;
			SPECULAR = 0.5 * light;
		}
		if (melt > 0.0) {
			// crusts drift over it slowly; hottest in the middle of an arm
			float flow = fbm(p * 5.5 + vec2(TIME * 0.05, -TIME * 0.035));
			float heat = smoothstep(0.55, 1.0, melt) * (0.35 + 0.95 * smoothstep(0.30, 0.62, flow));
			vec3 hot = mix(vec3(0.50, 0.040, 0.002), vec3(0.98, 0.120, 0.004), smoothstep(0.20, 0.75, heat));
			hot = mix(hot, vec3(1.0, 0.20, 0.010), smoothstep(0.85, 1.30, heat));
			ALBEDO *= 1.0 - 0.85 * smoothstep(0.35, 0.75, melt);   // its own light only: a lamp beside it would turn it yellow
			EMISSION = hot * (0.30 + 0.62 * heat) * smoothstep(0.35, 0.75, melt) * melt_glow * mix(0.16, 1.0, smoothstep(0.0, 0.55, light));
		}
		if (blooms) {
			EMISSION += vec3(0.60, 0.10, 0.012) * 0.10 * melt_glow * (1.0 - smoothstep(0.10, 0.50, length(d))) * smoothstep(0.0, 0.55, light);
		}
	}
}
