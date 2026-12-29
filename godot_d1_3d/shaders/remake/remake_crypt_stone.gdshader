shader_type spatial;

// Remake Cathedral wall and column stone (docs/superpowers/plans/2026-12-06-remake-cathedral.md, Task 1):
// cold blue-grey ashlar laid in world space (so blocks run on across neighbouring wall pieces), dark wet
// mortar, a mould band along the floor, drip streaks, and dried/wet blood from world noise x blood_amount.
// Lit by the engine light map (remake_lightmap.gdshaderinc); palette_gamma is Rule #4's exponent.
// Wall fade (Task 7): this file is the opaque material. RemakeDungeonLayer builds a blend_mix twin from this
// same source with REMAKE_STONE_FADE defined and swaps it onto a cell's walls only while their per-instance
// `fade` is above 0, so opaque walls stay in the opaque/depth passes. fade 1 = fade_alpha visible.

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_view.gdshaderinc"
#ifdef REMAKE_CELL_FADE
#include "res://shaders/remake/remake_cell_fade.gdshaderinc"
#endif

uniform float blood_amount : hint_range(0.0, 1.0) = 0.0;
// 1: this cell has blood in the original (plan item 101, cathedral_blood.gd): blood_map's g holds how much, a texel per cell
uniform float gory = 0.0;
uniform sampler2D blood_map : filter_nearest, repeat_disable, hint_default_black;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.5;
uniform float wetness : hint_range(0.0, 1.0) = 0.4;
uniform float palette_gamma = 1.0;
// Hell (spec 2026-12-13-remake-hell-design.md): embers glowing in the joints and cracks, as if the rock sat on fire.
// 0 everywhere else. Emission, so it blooms and ignores the engine's darkness (it is its own light).
uniform float vein_glow = 0.0;
// Hive (Hellfire's Nest, after the original): honeycomb pores, dark round cells pitted into the surface
uniform float pores = 0.0;
uniform vec3 vein_color = vec3(1.0, 0.30, 0.05);
uniform float seed = 0.0;
uniform float floor_y = 0.0;        // world height of the floor the mould band grows from
uniform float course_height = 0.36;
uniform float block_width = 0.66;
uniform float normal_strength = 1.0;
uniform float fade_alpha = 0.62;    // visible opacity at fade 1: the 2D view's 0.62 wall modulate
instance uniform float fade = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;
// dressed stone (item 92, the Cathedral's arcade): a face whose UV.x is 100 or more shows only UV.x - 100 of the joints
// and takes its tone from UV.y; every other face has its planar UV, a few units at most
varying flat vec2 dressed;
// carved stone (item 151, the Crypt): UV.x = 200 + 10 * what is carved + where its middle lies along the wall (0 to 1 of a cell)
varying flat vec2 cut;
uniform sampler2D inlay_map : filter_linear, repeat_disable, hint_default_black;   // r: lava flowers in the floor (cathedral_blood.gd)
uniform float sheen = 0.0;          // polished: its light breaks into cold glints, as on metal
uniform vec3 hollow_color = vec3(0.0);   // what lies in the carvings' ground (sRGB)
uniform float cracks = 0.0;         // of the plain stones: how dark their hairlines are
uniform float warm_foot = 0.0;      // how much of their light a wall's foot takes
uniform float joint_width = 1.0;    // of the mortar joints, against the Cathedral's
uniform float streaks = 1.0;        // how much of the vertical drip stains the theme shows

// authored in sRGB like the Town materials. Uniforms (no source_color: the values are used as sRGB and
// linearised below) so each theme's kit picks its stone; the defaults are the Cathedral's.
uniform vec3 stone_light = vec3(0.290, 0.314, 0.345);   // #4a5058
uniform vec3 stone_dark = vec3(0.173, 0.188, 0.212);    // #2c3036
uniform vec3 mortar_color = vec3(0.065, 0.068, 0.072);
uniform vec3 mould_color = vec3(0.120, 0.150, 0.095);
#define STONE_LIGHT stone_light
#define STONE_DARK stone_dark
#define MORTAR mortar_color
#define MOULD mould_color
const vec3 BLOOD_DRY = vec3(0.227, 0.039, 0.031);     // #3a0a08
const vec3 BLOOD_WET = vec3(0.431, 0.059, 0.047);     // #6e0f0c
const vec3 GORE_DRY = vec3(0.265, 0.022, 0.018);
const vec3 GORE_WET = vec3(0.500, 0.014, 0.014);

// Blood thrown at a wall: splashes with drops round them, each run down in thin streaks. q: along the wall, height.
// x: how much, y: how fresh
vec2 splashes(vec2 q, float much) {
	float s = 0.0;
	float wet = 0.0;
	float col0 = floor(q.x / 0.62);
	for (float k = -1.0; k <= 1.0; k += 1.0) {
		float id = col0 + k;
		vec2 h = hash22(vec2(id, 7.0));
		float size = hash12(vec2(id, 19.0));
		if (size > much) {
			continue;
		}
		vec2 at = vec2((id + 0.2 + 0.6 * h.x) * 0.62, 0.55 + 1.35 * h.y);
		vec2 d = q - at;
		float r = 0.13 + 0.17 * h.x * h.y + 0.10 * size;
		float dist = length(d * vec2(1.0, 0.85));
		float edge = dist + (fbm(q * 5.5 + id) - 0.5) * 0.34 + (vnoise(q * 19.0) - 0.5) * 0.08;
		float blob = 1.0 - smoothstep(r * 0.80, r * 0.92, edge);
		float drops = smoothstep(0.74, 0.79, vnoise(q * 25.0 + id)) * (1.0 - smoothstep(r * 1.1, r * 2.3, dist));
		float lane = vnoise(vec2(q.x * 27.0 + id * 5.0, 0.5));
		float run = smoothstep(0.62, 0.72, lane) * step(abs(d.x), r * 0.75) * step(d.y, 0.0) * step(-d.y, 0.25 + 1.2 * fract(lane * 37.0));
		s = max(s, max(blob, max(drops, run)));
		wet = max(wet, max(blob * (1.0 - smoothstep(r * 0.2, r * 0.8, edge)), run * 0.6));
	}
	return vec2(s, wet);
}

// x: height (0 mortar .. 1 block crown), y: block id hash, z: mortar mask
vec3 ashlar(vec2 uv) {
	float row = floor(uv.y / course_height);
	float off = hash12(vec2(row, 3.0 + seed)) * block_width;
	float bw = block_width * (0.75 + 0.5 * hash12(vec2(row, 11.0 + seed)));
	float x = (uv.x + off) / bw;
	float col = floor(x);
	vec2 f = vec2(fract(x) * bw, fract(uv.y / course_height) * course_height);
	vec2 sz = vec2(bw, course_height);
	float edge = min(min(f.x, sz.x - f.x), min(f.y, sz.y - f.y));
	float jitter = (vnoise(uv * 11.0 + seed) - 0.5) * 0.025;
	float block = smoothstep(0.012, 0.045, edge / joint_width + jitter);
	float crown = smoothstep(0.0, 0.10, edge);
	float pits = vnoise(uv * 23.0 + seed * 1.7) * 0.15;   // weathered, pitted faces
	return vec3(block * (0.55 + 0.45 * crown - pits), hash12(vec2(row, col) + seed), 1.0 - block);
}

// The Crypt's carvings, after the original, worked out from the place in the world. The heights are the kit's (cathedral_kit.gd
// CRYPT_*). kind 1: a shaft with two strands wound round bosses, wider at the top; 2: the frieze's slanted leaves; 3: the
// notches under it; 4: the foot's small arches; 5: the wall's great blocks. x: height, y: shade, z: how deep in shadow
const float SHAFT_Y0 = 0.42;
const float SHAFT_Y1 = 1.70;
const float SHAFT_W0 = 0.240;
const float SHAFT_W1 = 0.330;
const float NOTCH_Y0 = 1.76;
const float NOTCH_Y1 = 1.96;
const float LEAF_Y0 = 2.02;
const float LEAF_Y1 = 2.25;
const float PANEL_COURSE = 0.40;

vec3 carving(vec2 what, vec2 p) {
	float d = fract(p.x - what.y + 0.5) - 0.5;
	if (what.x < 1.5) {
		float v = (p.y - SHAFT_Y0) / (SHAFT_Y1 - SHAFT_Y0);
		float hw = mix(SHAFT_W0, SHAFT_W1, v);
		float in_edge = min(hw - abs(d), min(p.y - SHAFT_Y0, SHAFT_Y1 - p.y));
		float frame = 1.0 - smoothstep(0.034, 0.048, in_edge);
		float a = (hw - 0.105) * 0.92;
		float turn = v * 9.4248 + 0.4;
		float lean = a * 9.4248 / (SHAFT_Y1 - SHAFT_Y0) * cos(turn);
		float even = 1.0 / sqrt(1.0 + lean * lean);
		float s1 = abs(d - a * sin(turn)) * even;
		float s2 = abs(d + a * sin(turn)) * even;
		float over = step(0.0, cos(turn));
		float strand = max((1.0 - smoothstep(0.014, 0.034, s1)) * mix(0.80, 1.0, over), (1.0 - smoothstep(0.014, 0.034, s2)) * mix(1.0, 0.80, over));
		float eye = (fract(turn / 3.14159) - 0.5) * 3.14159 / 9.4248 * (SHAFT_Y1 - SHAFT_Y0);
		float boss = length(vec2(d, eye * 0.72));
		strand = max(strand, (1.0 - smoothstep(0.036, 0.056, boss)) * 0.95);
		// a leaf in each corner the strands leave free
		float gap = (fract(turn / 3.14159 + 0.5) - 0.5) * 3.14159 / 9.4248 * (SHAFT_Y1 - SHAFT_Y0);
		float leaf = length(vec2(abs(d) - a * 0.86, gap * 0.55)) ;
		strand = max(strand, (1.0 - smoothstep(0.020, 0.040, leaf)) * 0.75);
		float h = max(frame, strand);
		return vec3(h, 0.55, 0.72 * (1.0 - smoothstep(0.05, 0.75, h)));
	}
	if (what.x < 2.5) {
		float x = p.x / 0.235;
		float side = mod(floor(x), 2.0) < 0.5 ? 1.0 : -1.0;
		vec2 q = vec2((fract(x) - 0.5) * 0.235, p.y - (LEAF_Y0 + LEAF_Y1) * 0.5);
		q = vec2(q.x * 0.82 - side * q.y * 0.57, q.y * 0.82 + side * q.x * 0.57);
		float r = length(q / vec2(0.062, 0.112));
		float h = max(1.0 - smoothstep(0.10, 0.30, abs(r - 0.88)), (1.0 - smoothstep(0.30, 0.56, r)) * 0.8);
		float rim = min(p.y - LEAF_Y0, LEAF_Y1 - p.y);
		h = max(h, 1.0 - smoothstep(0.012, 0.026, rim));
		return vec3(h, 0.6, 0.75 * (1.0 - smoothstep(0.05, 0.7, h)));
	}
	if (what.x < 3.5) {
		float x = d / 0.155 + 0.5;
		float f = abs(fract(x) - 0.5) * 0.155;
		float v = (p.y - NOTCH_Y0) / (NOTCH_Y1 - NOTCH_Y0);
		float slot = (1.0 - smoothstep(0.022, 0.036, f - 0.012 * v)) * smoothstep(0.10, 0.18, v) * (1.0 - smoothstep(0.80, 0.90, v)) * step(abs(d), 0.31);
		return vec3(1.0 - slot, 0.65, slot * 0.85);
	}
	if (what.x < 4.5) {
		float f = abs(fract(p.x / 0.20) - 0.5) * 0.20;
		float top = 0.24 - f * f * 26.0;
		float arch = (1.0 - smoothstep(0.044, 0.058, f)) * smoothstep(0.045, 0.06, p.y) * (1.0 - smoothstep(top - 0.012, top, p.y));
		return vec3(1.0 - arch, 0.45, arch * 0.85);
	}
	float row = floor((p.y - SHAFT_Y0) / PANEL_COURSE);
	float x = p.x + mod(row, 2.0) * 0.5 + 0.18 * hash12(vec2(row, 5.0));
	vec2 f = vec2(fract(x), fract((p.y - SHAFT_Y0) / PANEL_COURSE) * PANEL_COURSE);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, PANEL_COURSE - f.y)) + (vnoise(p * 13.0) - 0.5) * 0.010;
	float block = smoothstep(0.004, 0.026, edge);
	return vec3(block * (0.92 + 0.08 * vnoise(p * 9.0)), hash12(vec2(row, floor(x))), (1.0 - block) * 0.85);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	dressed = UV.x > 199.0 ? vec2(1.0, UV.y) : (UV.x > 99.0 ? vec2(UV.x - 100.0, UV.y) : vec2(1.0));
	cut = UV.x > 199.0 ? vec2(floor((UV.x - 199.99) * 0.1), mod(UV.x - 200.0, 10.0)) : vec2(0.0);
#ifdef REMAKE_CELL_FADE
	cell_fade_cell = UV2;
#endif
}

void fragment() {
#ifdef REMAKE_CELL_FADE
	if (cell_fade_drop(FRAGCOORD.xy)) {
		discard;
	}
#endif
	if (remake_depth_view(CAMERA_VISIBLE_LAYERS)) {
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
	// project onto the plane of the face: walls along x or z, caps on top
	vec3 n0 = normalize(world_normal);
	vec3 a = abs(n0);
	vec3 t_axis = vec3(1.0, 0.0, 0.0);
	vec3 b_axis = vec3(0.0, 1.0, 0.0);
	if (a.y > max(a.x, a.z)) {
		b_axis = vec3(0.0, 0.0, 1.0);
	} else if (a.x > a.z) {
		t_axis = vec3(0.0, 0.0, 1.0);
	}
	vec2 uv = vec2(dot(world_pos, t_axis), dot(world_pos, b_axis));
	float h_above = world_pos.y - floor_y;
	float light = remake_light_sample_wall(world_pos, n0, 0.6);
	if (light > REMAKE_LIGHT_DARK || vein_glow > 0.0) {

	bool carved = cut.x > 0.5 && a.y < 0.6;   // the top of a carved stone is plain
	float shows = cut.x > 0.5 && !carved ? 0.0 : dressed.x;
	bool joints = shows > 0.0;   // a trim stone shows none: no courses, no relief
	vec3 b = carved ? carving(cut, vec2(uv.x, h_above)) : (joints ? ashlar(uv) : vec3(0.0));
	float crown = b.x;
	b = vec3(mix(0.8, b.x, shows), mix(0.6, b.y, shows), b.z * shows);
	vec3 c = mix(STONE_DARK, STONE_LIGHT, b.y * 0.7 + fbm(uv * 3.0 + seed) * 0.3);
	c *= 0.82 + 0.3 * fbm(uv * 7.0 + 5.0 + seed);
	if (carved) {   // worn, pale edges, as the original's
		float worn = smoothstep(0.45, 0.72, b.x) * (1.0 - smoothstep(0.80, 0.99, b.x));
		c = mix(c, STONE_LIGHT * 1.30, worn * 0.65);
	}
	c = mix(c, carved && cut.x < 3.5 ? hollow_color * (0.55 + 0.7 * fbm(uv * 9.0)) : MORTAR, b.z) * dressed.y;

	if (cracks > 0.0 && !carved) {
		vec3 v = voronoi(uv * 1.7 + 3.0);
		float gone = smoothstep(0.40, 0.62, fbm(uv * 1.1 + 9.0));
		c = mix(c, MORTAR, (1.0 - smoothstep(0.004, 0.020, v.y + (vnoise(uv * 17.0) - 0.5) * 0.02)) * gone * cracks);
	}
	float pore = 0.0;
	if (pores > 0.0) {
		// honeycomb: every Voronoi cell is a deep hollow, the thin walls between them stay at the surface and catch light
		vec3 pv = voronoi(uv * 6.5 + seed);
		pore = smoothstep(0.04, 0.09, pv.y) * pores;
		c = mix(c, c * 0.12, pore);
		c = mix(c, c * 1.35, (1.0 - smoothstep(0.0, 0.035, pv.y)) * pores);
	}
	// drip streaks: long vertical stains, wetter and darker lower down
	float streak = smoothstep(0.55, 0.85, vnoise(vec2(uv.x * 9.0 + seed, world_pos.y * 0.7)));
	streak *= (0.4 + 0.6 * vnoise(vec2(uv.x * 31.0, world_pos.y * 2.0 + seed))) * streaks;
	c *= 1.0 - streak * 0.35;

	// mould and moss creeping up from the floor (within 0.35 units), thickest in the joints
	float band = 0.0;
	float mould = 0.0;
	if (h_above < 0.45) {   // the noise lifts it by 0.09 at most
		band = 1.0 - smoothstep(0.0, 0.35, h_above + (fbm(uv * 4.0 + 13.0 + seed) - 0.5) * 0.18);
		mould = clamp(band * moss_amount * (0.6 + 0.8 * fbm(uv * 6.0 + 29.0 + seed)) * (0.6 + 0.4 * b.z), 0.0, 1.0);
		c = mix(c, MOULD * (0.7 + 0.5 * vnoise(uv * 40.0)), mould);
	}

	// blood: splashes from world noise, streaking down the stone; fresher (wet) where the noise peaks
	float bn = blood_amount > 0.0 ? fbm(world_pos.xz * 1.1 + vec2(world_pos.y * 0.25) + seed * 3.1) * 0.7
		+ vnoise(vec2(uv.x * 6.0 + seed, world_pos.y * 0.9)) * 0.3 : 0.0;
	float blood = smoothstep(0.62, 0.72, bn + (blood_amount - 0.5) * 0.35) * blood_amount;
	float fresh = smoothstep(0.70, 0.82, bn) * (0.4 + 0.6 * wetness);
	vec3 blood_col = mix(BLOOD_DRY, BLOOD_WET, fresh) * (0.5 + 0.6 * vnoise(uv * 15.0 + seed));   // clotted, not flat
	c = mix(c, blood_col, blood * (0.75 + 0.25 * b.x));

	if (gory > 0.5 && a.y < 0.6) {
		float much = texture(blood_map, (world_pos.xz + n0.xz * 0.45) / REMAKE_LIGHT_CELLS).g;
		vec2 g = much > 0.0 ? splashes(vec2(uv.x, h_above), much) : vec2(0.0);
		// and up from the floor it stands in
		float foot = much > 0.9 ? 1.0 - smoothstep(0.10, 0.16, h_above + (fbm(uv * 4.5) - 0.5) * 0.5) : 0.0;
		blood = max(g.x, foot);
		fresh = max(g.y, foot * 0.7);
		c = mix(c, mix(GORE_DRY, GORE_WET, fresh) * (0.7 + 0.45 * vnoise(uv * 9.0)) * mix(1.0, 0.6, b.z), blood * 0.93);
		mould *= 1.0 - blood;
	}

	// damp: darker and glossier with wetness, mortar and streaks hold the most water
	float damp = clamp(wetness * (0.35 + 0.4 * b.z + 0.5 * streak + 0.4 * band), 0.0, 1.0);
	c *= 1.0 - damp * 0.25;
	float rough = mix(mix(0.82, 0.96, b.z), 0.35, damp);
	rough = mix(rough, mix(0.75, 0.18, fresh), blood);
	rough = mix(rough, 0.95, mould * 0.8);

	// Rule #4 palette gamma (sRGB space, as the engine does its palette), then linear, then the engine light
	vec3 lit = pow(pow(max(c, vec3(0.0)), vec3(palette_gamma)), vec3(2.2));
	ALBEDO = lit * light;
	ROUGHNESS = rough;
	SPECULAR = 0.5 * light;   // no torch glints where the engine says it is dark
	if (sheen > 0.0) {
		float bare = sheen * (1.0 - b.z) * (1.0 - mould);
		ROUGHNESS = mix(rough, 0.34 + 0.22 * fbm(uv * 5.0 + 17.0), bare);
		METALLIC = 0.38 * bare * light;
	}
	AO = mix(1.0, 0.45, b.z);
	AO_LIGHT_AFFECT = 0.6;
	if (vein_glow > 0.0) {
		// only some joints smoulder (sparse patches), and they fade to a faint ember where the engine says it is dark,
		// so the level's darkness still reads (style frame 1 lit every joint like a neon grid)
		float ember = smoothstep(0.54, 0.82, fbm(world_pos.xz * 0.55 + world_pos.y * 0.5 + TIME * 0.03 + seed));
		ember *= mix(0.2, 1.0, light);
		float flick = 0.75 + 0.25 * sin(TIME * 1.7 + fbm(world_pos.xz * 3.0) * 6.28);
		EMISSION = pow(vein_color, vec3(2.2)) * vein_glow * b.z * ember * flick;
	}
	if (warm_foot > 0.0) {
		// the light of the lava flowers at the foot of the wall, and what glows in its carvings above them
		float near = texture(inlay_map, (world_pos.xz + n0.xz * 0.8) / REMAKE_LIGHT_CELLS).r;
		ALBEDO *= mix(vec3(1.0), vec3(1.0, 0.50, 0.32), clamp(near * 1.5 * exp(-h_above * 0.8), 0.0, 1.0));
		EMISSION += (c * exp(-h_above * 1.9) + vec3(0.20) * b.z * (carved && cut.x < 3.5 ? 1.0 : 0.25)) * vec3(1.0, 0.20, 0.015) * near * warm_foot * smoothstep(0.0, 0.5, light);
	}
	// relief: the block height, tilted in world space along the face's own axes
	vec3 nw = n0;
	if (joints) {
		float e = 0.006;
		vec2 at = vec2(uv.x, h_above);
		float hu = carved ? carving(cut, at + vec2(e, 0.0)).x : ashlar(uv + vec2(e, 0.0)).x;
		float hv = carved ? carving(cut, at + vec2(0.0, e)).x : ashlar(uv + vec2(0.0, e)).x;
		float s = 0.025 * normal_strength * shows;
		nw = normalize(n0 - (t_axis * (hu - crown) + b_axis * (hv - crown)) / e * s);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	} else {
		// the engine's full dark: the mean of the pattern, the least light still shows a trace of colour
		vec3 mean = mix(STONE_DARK, STONE_LIGHT, 0.5) * 0.85 * dressed.y;
		ALBEDO = pow(pow(mean, vec3(palette_gamma)), vec3(2.2)) * light;
		ROUGHNESS = 0.9;
		SPECULAR = 0.5 * light;
	}
	}
#ifdef REMAKE_STONE_FADE
	ALPHA = mix(1.0, fade_alpha, clamp(fade, 0.0, 1.0));
#endif
}
