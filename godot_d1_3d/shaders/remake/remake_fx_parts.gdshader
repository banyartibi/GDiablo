shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

// The glowing parts of a missile (plan item 99): balls of light, tongues of flame, filaments of lightning and the blades of
// a star, all of one missile in one mesh (scripts/remake/fx/fx_parts.gd), moved here and not by a script. A ball is a quad
// towards the camera, as bright as the sphere it stands for: energy where the surface would face the camera, less towards
// the rim, the front and the back of it added up. HDR on purpose: the layer's glow makes bloom of what is above 1.
//
// VERTEX the part's middle, UV the corner; CUSTOM0 half axes, kind; CUSTOM1 energy, edge, flicker, number or phase;
// CUSTOM2 what the kind needs.

#include "res://shaders/remake/remake_fx_wind.gdshaderinc"

const float KIND_STILL = 0.0;
const float KIND_PULSE = 1.0;      // the head of a fire ball
const float KIND_TRAIL = 2.0;      // CUSTOM2: sway x and y, speed x and y
const float KIND_SHELL = 3.0;      // of a burst; CUSTOM2: seconds, growth, 1 to fade
const float KIND_SPARK = 4.0;      // of a burst; CUSTOM2: speed, seconds
const float KIND_FLAME = 5.0;      // CUSTOM2: height, speed, seconds until it stands
const float KIND_BOLT = 6.0;       // CUSTOM2: joint, which end, side, joints
const float KIND_CRACKLE = 7.0;    // a loose filament; CUSTOM2: half length, which end, side
const float KIND_BLADE = 8.0;      // of a star; CUSTOM2: angle, out along it, across, seconds (0: spins, else flies apart)
const float KIND_BUBBLE = 9.0;
const float KIND_FLAT = 10.0;      // on the floor
const float KIND_STRAND = 11.0;    // from here to `goal`; CUSTOM2: how far along, -, side, seconds; the number where it winds
const float KIND_RING = 12.0;      // runs over the floor; axes: width, how late, radius; CUSTOM2: angle, side, -, seconds
const float KIND_WIND = 13.0;      // on a serpent
const float KIND_PUFF = 14.0;      // ragged fire; CUSTOM2: how far it is thrown, seconds
const float KIND_STREAK = 15.0;    // a spark too fast to be a point; axes: half width, seconds long; CUSTOM2: speed, seconds

instance uniform float age = 1000.0;     // seconds; only bursts and young flames are told
instance uniform vec3 goal = vec3(0.0, 0.0, 1.0);

varying flat vec3 light;
varying flat float falloff;
varying flat vec2 burnt;           // of a puff: how much of it is gone, and its own number; else 0

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 c = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - c);
	return mix(mix(hash2(c), hash2(c + vec2(1.0, 0.0)), f.x), mix(hash2(c + vec2(0.0, 1.0)), hash2(c + vec2(1.0, 1.0)), f.x), f.y);
}

// Where a spark is, slowed by the air and falling.
vec3 flung(vec3 speed, float t) {
	return speed * (1.0 - exp(-5.0 * t)) / 5.0 - vec3(0.0, 3.0 * t * t, 0.0);
}

// The joint of a crackling bolt along -Z, one cell long.
vec3 joint(float j, float joints, float seed) {
	vec3 at = vec3(0.0, 0.0, 0.5 - j / joints);
	if (j > 0.5 && j < joints - 0.5) {
		at.xy += vec2(hash(seed + j * 3.1) * 2.0 - 1.0, hash(seed + j * 7.7) * 2.0 - 1.0) * vec2(0.12, 0.08);
	}
	return at;
}

// The strand of blood between a monster and him.
vec3 strand(float u, float phase) {
	vec3 across = normalize(cross(goal, vec3(0.0, 1.0, 0.0)) + vec3(1e-4, 0.0, 0.0));
	float turn = u * 11.0 + phase - age * 9.0;
	float wide = sin(PI * clamp(u, 0.0, 1.0));
	return goal * u + vec3(0.0, 0.30 * wide, 0.0) + (across * cos(turn) + vec3(0.0, 1.0, 0.0) * sin(turn)) * 0.13 * wide;
}

void vertex() {
	float dim = 1.0;
	float kind = CUSTOM0.w;
	vec3 axes = CUSTOM0.xyz;
	float number = CUSTOM1.w;
	vec3 at = VERTEX;
	vec3 place = MODEL_MATRIX[3].xyz;
	float own = place.x * 13.1 + place.z * 7.7;     // so that two of them do not flicker as one
	float shown = 1.0;
	bool ribbon = false;
	float side_of = CUSTOM2.z;
	vec3 heat = COLOR.rgb;
	burnt = vec2(0.0);
	vec3 along = vec3(0.0);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 back = INV_VIEW_MATRIX[2].xyz;
	vec2 corner = UV;
	vec3 blade = vec3(0.0);

	if (kind == KIND_PULSE) {
		axes *= 1.0 + 0.12 * sin(TIME * 31.0) + 0.06 * sin(TIME * 53.0);
	} else if (kind == KIND_TRAIL) {
		at.xy += CUSTOM2.xy * vec2(sin(TIME * CUSTOM2.z + number * 1.8), sin(TIME * CUSTOM2.w + number * 2.1));
	} else if (kind == KIND_SHELL) {
		float k = clamp(age / CUSTOM2.x, 0.0, 1.0);
		axes *= (0.4 + CUSTOM2.y * k) * (1.0 + 0.15 * number * k);
		shown = step(k, 0.98);
		dim = mix(1.0, (1.0 - k) * (1.0 - k), CUSTOM2.z);
	} else if (kind == KIND_SPARK) {
		at += CUSTOM2.xyz * age - vec3(0.0, 2.5 * age * age, 0.0);
		shown = step(age / CUSTOM2.w, 0.98) * step(0.0, (MODEL_MATRIX * vec4(at, 1.0)).y);
	} else if (kind == KIND_FLAME) {
		float ph = number + own + TIME * CUSTOM2.y;
		float roar = CUSTOM2.z > 0.0 ? clamp(age / CUSTOM2.z, 0.2, 1.0) : 1.0;
		float h = max(CUSTOM2.x * roar * (0.75 + 0.25 * sin(ph) + 0.1 * sin(ph * 2.3)), 0.1);
		axes *= vec3(1.0 + 0.2 * sin(ph * 1.7), 1.0, 1.0);
		axes.y = h * 0.5;
		at += vec3(0.03 * sin(ph * 1.3), h * 0.5, 0.0);
	} else if (kind == KIND_BOLT) {
		float seed = floor(TIME / 0.06) * 1.37 + own + number * 19.7;
		vec3 a = joint(CUSTOM2.x, CUSTOM2.w, seed);
		vec3 b = joint(CUSTOM2.x + 1.0, CUSTOM2.w, seed);
		at = CUSTOM2.y < 0.5 ? a : b;
		along = b - a;
		ribbon = true;
	} else if (kind == KIND_CRACKLE) {
		float seed = floor(TIME / 0.05) * 1.37 + own + number * 5.3;
		float turn = hash(seed) * 6.2832;
		float lean = hash(seed + 1.0) * 2.0 - 1.0;
		along = vec3(cos(turn) * sqrt(1.0 - lean * lean), lean, sin(turn) * sqrt(1.0 - lean * lean));
		at += (vec3(hash(seed + 2.0), hash(seed + 3.0), hash(seed + 4.0)) - 0.5) * 0.12 + along * CUSTOM2.x * (CUSTOM2.y * 2.0 - 1.0);
		ribbon = true;
	} else if (kind == KIND_BLADE) {
		float turn = CUSTOM2.x;
		float out_along = CUSTOM2.y;
		float size = 1.0;
		float from = 0.0;
		if (CUSTOM2.w > 0.0) {
			float k = clamp(age / CUSTOM2.w, 0.0, 1.0);
			from = 0.7 * k;
			size = 1.0 - 0.6 * k;
			shown = step(k, 0.98);
		} else {
			turn += TIME * 9.0;
		}
		vec2 d = vec2(-sin(turn), cos(turn));
		vec2 p = d * (from + out_along * size) + vec2(d.y, -d.x) * CUSTOM2.z * size;
		blade = right * p.x + up * p.y;
		corner = vec2(0.0);
	} else if (kind == KIND_BUBBLE) {
		float rise = fract(TIME * 0.8 + number);
		at.y += 0.03 + 0.06 * rise;
		axes *= 1.0 - rise;
	} else if (kind == KIND_STRAND) {
		float k = age / CUSTOM2.w;
		float u = CUSTOM2.x;
		float head = 1.3 * smoothstep(0.0, 0.40, k);
		float tail = 1.3 * smoothstep(0.35, 0.95, k);
		at = strand(u, number);
		along = strand(u + 0.02, number) - strand(u - 0.02, number);
		axes *= smoothstep(tail - 0.25, tail, u) * smoothstep(head, head - 0.25, u) * (0.7 + 0.5 * sin(u * 24.0 - age * 38.0));
		shown = step(k, 0.98);
		ribbon = true;
	} else if (kind == KIND_RING) {
		float k = clamp((age - axes.y) / (CUSTOM2.w - axes.y), 0.0, 1.0);
		float out_to = axes.z * (1.0 - (1.0 - k) * (1.0 - k));
		at += vec3(cos(CUSTOM2.x), 0.0, sin(CUSTOM2.x)) * (out_to + axes.x * CUSTOM2.y);
		dim = 1.0 - k;
		shown = step(0.001, k) * step(k, 0.98);
	} else if (kind == KIND_PUFF) {
		float k = clamp(age / CUSTOM2.w, 0.0, 1.0);
		float left = 1.0 - k;
		at += CUSTOM2.xyz * (1.0 - left * left * left) + vec3(0.0, 0.25 * k * k, 0.0);
		axes *= 0.35 + 0.75 * sqrt(k);
		heat = mix(mix(vec3(1.0, 0.72, 0.30), heat, smoothstep(0.0, 0.22, k)), vec3(0.70, 0.26, 0.03), smoothstep(0.35, 1.0, k));
		dim = 1.0 - 0.6 * k;
		shown = step(k, 0.98);
		burnt = vec2(0.05 + 0.95 * k, number);
	} else if (kind == KIND_STREAK) {
		float t = max(age - axes.y * (0.5 - 0.5 * corner.x), 0.0);
		at += flung(CUSTOM2.xyz, t);
		along = flung(CUSTOM2.xyz, t + 0.01) - flung(CUSTOM2.xyz, t);
		dim = 1.0 - age / CUSTOM2.w;
		shown = step(age / CUSTOM2.w, 0.98) * step(0.0, (MODEL_MATRIX * vec4(VERTEX + flung(CUSTOM2.xyz, age), 1.0)).y);
		ribbon = true;
		side_of = corner.y;
	} else if (kind == KIND_WIND) {
		at.x += wind(at.z, -dot(place, MODEL_MATRIX[2].xyz));
	}

	vec3 world = (MODEL_MATRIX * vec4(at, 1.0)).xyz;
	if (ribbon) {
		vec3 side = cross(mat3(MODEL_MATRIX) * along, back);
		float l = length(side);
		world += (l > 0.0001 ? side / l : right) * axes.x * side_of;
		corner = vec2(0.0, side_of * 0.8);
	} else if (kind == KIND_FLAT) {
		world += mat3(MODEL_MATRIX) * vec3(axes.x * corner.x, 0.0, axes.z * corner.y);
	} else if (kind == KIND_BLADE) {
		world += blade;
	} else if (kind == KIND_RING) {
		corner = vec2(0.0, CUSTOM2.y);
	} else {
		// the outline of the ellipsoid on the screen
		mat3 m = mat3(MODEL_MATRIX);
		vec3 a = m[0] * axes.x;
		vec3 b = m[1] * axes.y;
		vec3 c = m[2] * axes.z;
		vec3 sx = vec3(dot(a, right), dot(b, right), dot(c, right));
		vec3 sy = vec3(dot(a, up), dot(b, up), dot(c, up));
		float l11 = sqrt(max(dot(sx, sx), 1e-9));
		float l21 = dot(sx, sy) / l11;
		float l22 = sqrt(max(dot(sy, sy) - l21 * l21, 1e-9));
		world += right * (l11 * corner.x) + up * (l21 * corner.x + l22 * corner.y);
		world += back * 0.4 * min(axes.x, axes.z);
	}
	float f = 1.0 - CUSTOM1.z * hash(floor(TIME * 24.0) + own + number * 3.3);
	light = to_linear(heat) * 2.0 * CUSTOM1.x * f * dim;
	falloff = CUSTOM1.y;
	UV = corner;
	VERTEX = shown > 0.5 ? (VIEW_MATRIX * vec4(world, 1.0)).xyz : vec3(0.0, 0.0, 1.0e6);
}

void fragment() {
	float inside = 1.0 - dot(UV, UV);
	float strength = inside > 0.0 ? pow(inside, 0.5 * falloff) : 0.0;
	if (burnt.x > 0.0 && inside > 0.0) {
		vec2 p = UV * 2.4 + burnt.y * vec2(7.3, 3.1);
		float n = 0.60 * noise(p) + 0.40 * noise(p * 2.7 + 11.0);
		float thick = clamp((inside - n * (0.80 + 0.90 * burnt.x)) * 2.6, 0.0, 1.0);      // eaten from the edge, hottest where it is thickest
		strength = thick * (0.35 + 1.0 * thick);
	}
	ALBEDO = light * strength;
}
