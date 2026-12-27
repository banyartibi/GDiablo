shader_type spatial;

// Remake Cathedral floor (docs/superpowers/plans/2026-12-06-remake-cathedral.md, Task 1): worn flagstones
// laid in world space, cracks, rubble in the joints, standing puddles (roughness 0.08), mould in the
// joints and blood pools from world noise x blood_amount. Lit by the engine light map
// (remake_lightmap.gdshaderinc); palette_gamma is Rule #4's exponent.

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_view.gdshaderinc"

uniform float blood_amount : hint_range(0.0, 1.0) = 0.0;
// 1: this cell has blood in the original (plan item 101, cathedral_blood.gd): blood_map holds how much, a texel per cell
uniform float gory = 0.0;
uniform sampler2D blood_map : filter_linear, repeat_disable, hint_default_black;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.4;
uniform float wetness : hint_range(0.0, 1.0) = 0.4;
uniform float palette_gamma = 1.0;
// Hell (spec 2026-12-13-remake-hell-design.md): embers glowing in the joints and cracks, as if the rock sat on fire.
// 0 everywhere else. Emission, so it blooms and ignores the engine's darkness (it is its own light).
uniform float vein_glow = 0.0;
// Crypt (after the original): instead of glowing joints, a few tiles carry a glowing four-petal rosette inlay
uniform float rosettes = 0.0;
uniform vec3 vein_color = vec3(1.0, 0.30, 0.05);
uniform float seed = 0.0;
uniform float slab_size = 0.5;
uniform float normal_strength = 1.0;

varying vec3 world_pos;
varying vec3 bank_n;

// authored in sRGB like the Town materials. Uniforms (no source_color: used as sRGB, linearised below) so each
// theme's kit picks its floor; the defaults are the Cathedral's flagstones.
uniform vec3 slab_light = vec3(0.270, 0.286, 0.310);
uniform vec3 slab_dark = vec3(0.150, 0.160, 0.178);
uniform vec3 joint_color = vec3(0.055, 0.056, 0.060);
uniform vec3 rubble_color = vec3(0.200, 0.205, 0.215);
// 0.6 / 1.0: the Cathedral's staggered slabs of uneven length; 0 / 0: a regular grid of square tiles
uniform float slab_length_jitter = 0.6;
uniform float row_stagger = 1.0;
// 1: a natural rock-and-dust floor (Caves, owner 2026-12-13: "a dusty rock cave, not tiles"): no slab joints, only
// cracks in the bedrock, drifts of pale dust and grit
uniform float natural = 0.0;
// Item 92, after the original: 1 the Hive's floor, long flakes with dark gaps between them; 2 the skin on the Hive's
// solid mass, rings with dark hearts; 3 the Crypt's, round cobbles
uniform float scales = 0.0;
// Plan item 95: the ground at a pool's edge (shore_kit.gd): 0 plain floor, 1 burnt by lava, 2 wet from water or acid. uv.x is 1 at the
// broken edge and 0 where the plain floor begins; shore_glow is the liquid's own light on the edge.
uniform float shore = 0.0;
uniform vec3 shore_glow = vec3(0.0);
uniform vec3 dust_color = vec3(0.33, 0.30, 0.26);   // 0.40 read as white blotches in the hero light (level 9 capture)
#define SLAB_LIGHT slab_light
#define SLAB_DARK slab_dark
#define JOINT joint_color
#define RUBBLE rubble_color
const vec3 MOULD = vec3(0.110, 0.140, 0.085);
const vec3 PUDDLE = vec3(0.060, 0.068, 0.080);
const vec3 BLOOD_DRY = vec3(0.227, 0.039, 0.031);     // #3a0a08
const vec3 BLOOD_WET = vec3(0.431, 0.059, 0.047);     // #6e0f0c
const vec3 GORE_DRY = vec3(0.330, 0.018, 0.015);
const vec3 GORE_WET = vec3(0.560, 0.010, 0.010);

struct Slab {
	float h;      // 0 joint .. 1 slab top
	float id;     // per-slab hash
	float joint;  // 1 in the joints
	float crack;  // 1 on a crack
};

Slab flagstones(vec2 p) {
	// staggered rows of slightly uneven slabs, joints warped so nothing reads as a grid
	vec2 w = p + (vec2(vnoise(p * 3.1 + seed), vnoise(p * 3.1 + 17.0 + seed)) - 0.5) * 0.06;
	float row = floor(w.y / slab_size);
	float len = slab_size * (1.0 + slab_length_jitter * hash12(vec2(row, 5.0 + seed)));
	float x = (w.x + row_stagger * hash12(vec2(row, 1.0 + seed)) * len) / len;
	float col = floor(x);
	vec2 f = vec2(fract(x) * len, fract(w.y / slab_size) * slab_size);
	float edge = min(min(f.x, len - f.x), min(f.y, slab_size - f.y));
	float slab = smoothstep(0.010, 0.035, edge);
	float id = hash12(vec2(row, col) + seed);
	// cracks: Voronoi borders inside some slabs
	float crack = 0.0;
	if (id >= 0.55 && slab > 0.0) {
		vec3 v = voronoi(p * 4.0 + id * 13.0);
		crack = (1.0 - smoothstep(0.0, 0.025, v.y)) * slab;
	}
	float wear = smoothstep(0.0, 0.08, edge) * (0.85 + 0.15 * fbm(p * 5.0 + id * 7.0));
	Slab s;
	s.h = slab * wear * (0.92 + 0.08 * id) - crack * 0.5;
	s.id = id;
	s.joint = 1.0 - slab;
	s.crack = crack;
	return s;
}

// x: height of a scale (0 in the gap), y: its hash
vec2 scale_skin(vec2 p) {
	if (scales > 2.5) {
		vec3 c = voronoi(p * 6.0 + seed);
		return vec2(0.10 + 0.90 * smoothstep(0.02, 0.34, c.y) * (0.7 + 0.3 * c.z), c.z);
	}
	if (scales > 1.5) {
		vec3 r = voronoi(p * 4.6 + seed);
		float rim = smoothstep(0.03, 0.12, r.y) * (1.0 - smoothstep(0.16, 0.36, r.y));
		return vec2(0.08 + 0.92 * rim * (0.65 + 0.35 * r.z), r.z);
	}
	// along the screen's axes: a flake is wide and flat there, slanted a little by the warp
	vec2 q = vec2((p.x - p.y) * 2.5, (p.x + p.y) * 3.4);
	q += (vec2(vnoise(p * 2.3 + seed), vnoise(p * 2.3 + 17.0 + seed)) - 0.5) * 1.6;
	vec3 v = voronoi(q + seed);
	float dome = smoothstep(0.04, 0.46, v.y);
	return vec2(0.06 + 0.94 * dome * (0.55 + 0.45 * v.z), v.z);
}

// natural floors: the bedrock height (cracks low), the same field the fragment shades
float natural_h(vec2 p) {
	if (scales > 0.5) {
		return scale_skin(p).x;
	}
	vec3 v1 = voronoi(p * 1.7 + seed);
	vec3 v2 = voronoi(p * 4.3 + 11.0 + seed);
	float crack = max(1.0 - smoothstep(0.0, 0.03, v1.y), (1.0 - smoothstep(0.0, 0.018, v2.y)) * 0.6);
	crack *= smoothstep(0.35, 0.6, fbm(p * 0.9 + 3.0 + seed));
	return 0.55 + 0.35 * fbm(p * 2.2 + seed) - crack * 0.45;
}

// The Crypt's inlay, after the original: a flower of four round petals and a round heart, spanning a 2 x 2 block of tiles,
// on a few blocks only; it smoulders and fades where the engine says it is dark (owner 2026-12-13: the first version
// read as "strange yellow crosses")
float rosette(vec2 p) {
	float blk = slab_size * 2.0;
	if (hash12(floor(p / blk) + 7.0 + seed) > 0.10) {
		return 0.0;
	}
	vec2 q = (fract(p / blk) - 0.5) * 2.0;
	float flower = 1.0 - smoothstep(0.16, 0.22, length(q));
	for (int k = 0; k < 4; k++) {
		float a = float(k) * 1.5708 + 0.7854;
		flower = max(flower, 1.0 - smoothstep(0.24, 0.30, length(q - vec2(cos(a), sin(a)) * 0.38)));
	}
	// inner ring of each petal stays darker, like the inlay's stone rim
	return flower > 0.0 ? flower * (0.65 + 0.35 * fbm(p * 3.0 + seed)) : 0.0;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bank_n = NORMAL;   // pools are never turned
}

void fragment() {
	vec2 p = world_pos.xz + (shore > 0.5 ? vec2(world_pos.y * 1.7, -world_pos.y * 1.1) : vec2(0.0));   // the pattern runs down the edge
	if (remake_depth_view(CAMERA_VISIBLE_LAYERS)) {
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
	float light = remake_light_sample(world_pos);
	// item 92: most of a level lies in the engine's full dark: no pattern is worked out for it
	if (light > REMAKE_LIGHT_DARK || (vein_glow > 0.0 && rosettes < 0.5) || shore > 0.5) {
	Slab s;
	if (scales > 0.5) {
		vec2 k = scale_skin(p);
		s.h = k.x;
		s.id = k.y * 0.6 + fbm(p * 0.6 + 21.0 + seed) * 0.4;
		s.joint = 1.0 - smoothstep(0.12, 0.42, k.x);
		s.crack = 0.0;
	} else if (natural > 0.5) {
		// bedrock: one continuous surface, thin branching cracks from two Voronoi scales, gentle undulation
		vec3 v1 = voronoi(p * 1.7 + seed);
		vec3 v2 = voronoi(p * 4.3 + 11.0 + seed);
		float crack = max(1.0 - smoothstep(0.0, 0.03, v1.y), (1.0 - smoothstep(0.0, 0.018, v2.y)) * 0.6);
		crack *= smoothstep(0.35, 0.6, fbm(p * 0.9 + 3.0 + seed));   // cracks come and go
		s.h = 0.55 + 0.35 * fbm(p * 2.2 + seed) - crack * 0.45;
		s.id = fbm(p * 0.6 + 21.0 + seed);
		s.joint = crack;
		s.crack = 0.0;
	} else {
		s = flagstones(p);
	}

	vec3 c = mix(SLAB_DARK, SLAB_LIGHT, s.id * 0.65 + fbm(p * 2.5 + seed) * 0.35);
	c *= 0.8 + 0.3 * vnoise(p * 19.0 + seed);
	c = mix(c, JOINT, max(s.joint, s.crack));

	// rubble: grit and small stones gathered in the joints, with their own occlusion
	float ao = mix(1.0, 0.4, s.joint) * mix(1.0, 0.65, s.crack);
	float drift = smoothstep(0.55, 0.75, fbm(p * 1.3 + 9.0 + seed));   // a few loose stones out on the slabs
	if (s.joint > 0.0 || drift > 0.0) {
		vec3 rv = voronoi(p * 14.0 + seed);
		float grit = (1.0 - smoothstep(0.10, 0.22, rv.x)) * step(0.6, rv.z) * s.joint;
		grit = max(grit, (1.0 - smoothstep(0.08, 0.16, rv.x)) * step(0.9, rv.z) * drift);
		c = mix(c, RUBBLE * (0.7 + 0.5 * rv.z), grit);
		ao *= 1.0 - 0.35 * grit * (1.0 - smoothstep(0.0, 0.18, rv.x));
	}

	// dust: pale, matte drifts over the rock (natural floors only), thickest in hollows
	float dust = natural > 0.5 ? smoothstep(0.42, 0.7, fbm(p * 0.8 + 51.0 + seed) + (0.6 - s.h) * 0.4) : 0.0;
	c = mix(c, dust_color * (0.85 + 0.25 * vnoise(p * 23.0 + seed)), dust * 0.5);

	// mould in the joints
	float mould = moss_amount > 0.0 ? s.joint * moss_amount * smoothstep(0.35, 0.65, fbm(p * 2.2 + 31.0 + seed)) : 0.0;
	c = mix(c, MOULD, mould);

	// puddles: hollows in the slabs hold water when the crypt is wet
	float puddle = wetness > 0.15 ? smoothstep(0.66, 0.70, fbm(p * 0.8 + 41.0 + seed) + (wetness - 0.5) * 0.3) * wetness : 0.0;

	// blood pools and spatter; fresh where the noise peaks
	float bn = blood_amount > 0.0 ? fbm(p * 0.9 + 71.0 + seed * 3.1) * 0.75 + vnoise(p * 7.0 + seed) * 0.25 : 0.0;
	float blood = smoothstep(0.60, 0.68, bn + (blood_amount - 0.5) * 0.3) * blood_amount;
	float fresh = smoothstep(0.68, 0.80, bn) * (0.4 + 0.6 * wetness);
	// clotted, not flat: a dark crust broken up by noise, blackest where it pooled in the joints
	float clot = 0.45 + 0.65 * vnoise(p * 13.0 + seed) * (0.6 + 0.4 * vnoise(p * 41.0 + seed));
	vec3 blood_col = mix(BLOOD_DRY, BLOOD_WET, fresh) * clot * mix(1.0, 0.45, s.joint);
	c = mix(c, blood_col, blood * (0.8 + 0.2 * s.h));

	float deep = 0.0;
	if (gory > 0.5) {
		// a spilt sheet: it runs over slabs and joints alike, thick and wet in the middle, a dark crust where it ends
		vec3 spill = texture(blood_map, world_pos.xz / REMAKE_LIGHT_CELLS).rgb;
		float much = spill.r;
		float swirl = fbm(p * 1.35 + 17.0);
		float sheet = much - 0.22 - 0.74 * swirl - 0.26 * vnoise(p * 7.5) - 0.10 * smoothstep(0.86, 1.0, s.h) * vnoise(p * 2.3);
		float drops = smoothstep(0.80, 0.84, vnoise(p * 15.0 + 5.0)) * smoothstep(0.30, 0.55, much);
		blood = max(smoothstep(0.0, 0.035, sheet), drops);
		deep = smoothstep(0.03, 0.26, sheet);
		fresh = max(deep, drops * 0.4);
		// what set first is brown and matt, in rafts that drift through the red; grit and scraps lie in it
		float raft = smoothstep(0.53, 0.70, fbm(p * 2.6 + 43.0));
		fresh *= 1.0 - 0.6 * raft;
		clot = 0.76 + 0.48 * vnoise(p * 4.1 + 3.0) - 0.30 * vnoise(p * 23.0);
		c = mix(c, mix(GORE_DRY, GORE_WET, fresh) * clot * mix(1.0, 0.68, s.joint), blood * 0.97);
		deep *= 1.0 - 0.6 * raft;
		// plan item 114: seepage in the Catacombs, a dark blue-grey film that lies in the joints first and shines
		float seep = smoothstep(0.0, 0.10, spill.b - 0.24 - 0.70 * fbm(p * 1.15 + 61.0) - 0.22 * vnoise(p * 6.0 + 9.0) + 0.10 * s.joint);
		c = mix(c, c * vec3(0.60, 0.68, 0.78) + vec3(0.012, 0.018, 0.028), seep * (1.0 - blood));
		puddle = max(puddle, seep * 0.35);
	}

	float damp = wetness * (0.25 + 0.5 * s.joint);
	c *= 1.0 - damp * 0.2;
	c = mix(c, c * 0.45 + PUDDLE * 0.55, puddle * (1.0 - blood * (gory > 0.5 ? 1.0 : 0.5)));
	float rough = mix(mix(0.85, 0.95, s.joint), 0.45, damp);
	rough = mix(rough, mix(0.7, gory > 0.5 ? 0.10 : 0.15, fresh), blood);
	puddle *= 1.0 - deep;
	rough = mix(rough, 0.08, puddle);

	float sunk = 0.0;
	if (shore > 0.5) {
		sunk = 1.0 - smoothstep(-0.13, -0.01, world_pos.y);
		float near = smoothstep(0.25, 1.0, UV.x + (fbm(p * 3.7 + 5.0) - 0.5) * 0.5 * UV.x);
		c *= mix(1.0, shore > 1.5 ? 0.55 : 0.42, near) * mix(1.0, 0.40, sunk);
		rough = mix(rough, shore > 1.5 ? 0.22 : 0.95, near);
		ao *= mix(1.0, 0.6, sunk);
	}

	// Rule #4 palette gamma (sRGB space, as the engine does its palette), then linear, then the engine light
	vec3 lit = pow(pow(max(c, vec3(0.0)), vec3(palette_gamma)), vec3(2.2));
	ALBEDO = lit * light;
	ROUGHNESS = rough;
	SPECULAR = 0.5 * light;   // no torch glints where the engine says it is dark
	AO = ao;
	AO_LIGHT_AFFECT = 0.6;
	if (vein_glow > 0.0) {
		// only some joints smoulder (sparse patches), and they fade to a faint ember where the engine says it is dark,
		// so the level's darkness still reads (style frame 1 lit every joint like a neon grid)
		if (rosettes > 0.5) {
			float mask = rosette(p);
			// owner 2026-12-13: only a faint orange tint in the stone, no glow at all
			// second pass: a clear orange cast plus the faintest ember, fading in the dark ("too weak" at 0.55 tint)
			ALBEDO = mix(ALBEDO, ALBEDO * vec3(2.1, 1.05, 0.40), mask * 0.72);   // owner: "a tiny bit less orange"
			EMISSION = pow(vein_color, vec3(2.2)) * 0.13 * mask * mix(0.1, 1.0, light);
		} else {
			float ember = smoothstep(0.54, 0.82, fbm(world_pos.xz * 0.55 + world_pos.y * 0.5 + TIME * 0.03 + seed));
			ember *= mix(0.2, 1.0, light);
			float flick = 0.75 + 0.25 * sin(TIME * 1.7 + fbm(world_pos.xz * 3.0) * 6.28);
			EMISSION = pow(vein_color, vec3(2.2)) * vein_glow * max(s.joint, s.crack) * ember * flick;
		}
	}

	if (shore > 0.5) {
		EMISSION += pow(shore_glow, vec3(2.2)) * (0.30 * sunk * sunk + 0.025 * smoothstep(0.55, 1.0, UV.x)) * (0.55 + 0.45 * s.h);
	}

	// relief: flat water in the puddles, slab tops elsewhere
	float e = 0.006;
	float level = max(puddle, deep * 0.75);   // blood fills the joints too
	float h0 = mix(s.h, 0.3, level);
	float hu = mix(natural > 0.5 ? natural_h(p + vec2(e, 0.0)) : flagstones(p + vec2(e, 0.0)).h, 0.3, level);
	float hv = mix(natural > 0.5 ? natural_h(p + vec2(0.0, e)) : flagstones(p + vec2(0.0, e)).h, 0.3, level);
	float k = 0.02 * normal_strength;
	vec3 nw = normalize(vec3(-(hu - h0) / e * k, 1.0, -(hv - h0) / e * k));
	if (shore > 0.5) {
		nw = normalize(bank_n + vec3(nw.x, 0.0, nw.z) / nw.y);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	} else {
		// the mean of the pattern: the least light still shows a trace of colour
		vec3 mean = mix(SLAB_DARK, SLAB_LIGHT, 0.5) * 0.85;
		ALBEDO = pow(pow(mean, vec3(palette_gamma)), vec3(2.2)) * light;
		ROUGHNESS = 0.9;
		SPECULAR = 0.5 * light;
		if (vein_glow > 0.0) {   // the Crypt's inlay can still be made out
			float mask = rosette(p);
			ALBEDO = mix(ALBEDO, ALBEDO * vec3(2.1, 1.05, 0.40), mask * 0.72);
			EMISSION = pow(vein_color, vec3(2.2)) * 0.13 * mask * mix(0.1, 1.0, light);
		}
	}
	}
}
