shader_type spatial;

// Remake ground (docs/superpowers/specs/2026-12-03-remake-town-warrior-design.md, section 3).
// One texel of class_map per cell holds the cell's Ground class (remake_ground.gd): 0 grass, 1 dirt,
// 2 cobblestone, 3 water. Each class is drawn procedurally; neighbouring classes blend over a
// noise-warped border about 0.35 cell wide, sharpened by each class's own height so grass creeps
// between cobbles and dirt fills hollows, instead of straight tile edges.

uniform sampler2D class_map : filter_nearest, repeat_disable;
uniform vec2 map_cells = vec2(1.0);
// per cell: rg = the way the stream runs there (0.5 = still), b = how deep the bed is (0 bank .. 1 middle)
uniform sampler2D river_map : filter_linear, repeat_disable;   // RemakeGround.make_river_map
uniform sampler2D flow_map : filter_linear, repeat_disable;
uniform float border_width = 0.35;
uniform float normal_strength = 1.0;

varying vec2 cell_pos;

struct Surf {
	vec3 albedo;
	float h;      // 0..1 relief, also drives the blend
	float rough;
	float ao;
};

#include "res://shaders/remake/remake_noise.gdshaderinc"

// Item 92, after the original's Town: dark, rough grey-green turf with a reddish cast where it is dead and bare
// earth showing through; the light strokes are single stalks, the rest of the grass stands on it (ground_cover.gd).
Surf grass(vec2 p) {
	float patches = fbm(p * 0.55);
	float fine = vnoise(p * 11.0) * 0.55 + vnoise(p * 27.0) * 0.45;
	float clumps = smoothstep(0.45, 0.75, fbm(p * 2.6 + 3.0));
	float stalks = smoothstep(0.72, 0.95, vnoise(vec2(p.x * 9.0 + p.y * 5.0, p.y * 34.0 - p.x * 7.0)));
	fine = mix(fine, hash12(floor(p * 58.0)), 0.30);      // the original's turf is all grain
	vec3 dark = vec3(0.079, 0.075, 0.063);
	vec3 light = vec3(0.184, 0.174, 0.144);
	vec3 dead = vec3(0.215, 0.150, 0.140);
	vec3 earth = vec3(0.128, 0.098, 0.090);
	vec3 c = mix(dark, light, smoothstep(0.3, 0.7, patches) * 0.45 + fine * 0.55);
	c = mix(c, dead, smoothstep(0.55, 0.72, fbm(p * 0.8 + 11.0)) * 0.65);
	c = mix(c, earth, smoothstep(0.60, 0.78, fbm(p * 1.3 + 23.0)) * 0.7);
	c *= 1.0 - clumps * 0.38;
	c += vec3(0.055, 0.054, 0.042) * stalks * (1.0 - clumps);
	Surf s;
	s.albedo = c;
	s.h = 0.40 + fine * 0.42 + clumps * 0.18;
	s.rough = 0.95;
	s.ao = 1.0 - clumps * 0.35;
	return s;
}

Surf dirt(vec2 p) {
	float base = fbm(p * 1.1 + 5.0);
	float ruts = smoothstep(0.45, 0.7, fbm(vec2(p.x * 0.6, p.y * 2.2) + 2.0));
	vec3 peb = voronoi(p * 7.0);
	float pebble = (1.0 - smoothstep(0.10, 0.20, peb.x)) * step(0.78, peb.z);
	// a trodden path: brown, darker where carts and feet have cut in, a few puddles
	vec3 c = mix(vec3(0.180, 0.142, 0.138), vec3(0.300, 0.240, 0.232), base * 0.7 + vnoise(p * 15.0) * 0.3);
	c *= 1.0 - ruts * 0.32;
	c = mix(c, vec3(0.29, 0.245, 0.24) * (0.75 + 0.35 * peb.z), pebble * 0.6);
	float puddle = smoothstep(0.64, 0.69, fbm(p * 0.9 + 41.0) + ruts * 0.12);
	c = mix(c, vec3(0.085, 0.088, 0.095), puddle * 0.75);
	Surf s;
	s.albedo = c;
	s.h = mix(0.25 + base * 0.2 - ruts * 0.12 + pebble * 0.25, 0.12, puddle);
	s.rough = mix(mix(0.95, 0.72, ruts), 0.25, puddle);
	s.ao = 1.0 - ruts * 0.3;
	return s;
}

Surf cobble(vec2 p) {
	vec2 q = p * 3.2 + vec2(fbm(p * 2.0), fbm(p * 2.0 + 7.0)) * 0.35;
	vec3 v = voronoi(q);
	float stone = smoothstep(0.04, 0.16, v.y);
	float dome = 1.0 - v.x * 0.8;
	// old, cold stone: dark grey, a few stained ones, moss creeping along the joints, damp sheen
	vec3 tint = mix(vec3(0.19, 0.19, 0.19), vec3(0.32, 0.31, 0.29), v.z);
	tint = mix(tint, vec3(0.30, 0.25, 0.20), step(0.82, v.z) * 0.7);
	tint = mix(tint, vec3(0.20, 0.22, 0.24), step(v.z, 0.15) * 0.6);
	tint *= 0.8 + 0.3 * vnoise(p * 18.0);
	float moss = smoothstep(0.45, 0.7, fbm(p * 1.7 + 17.0));
	vec3 mortar = mix(vec3(0.08, 0.075, 0.065), vec3(0.11, 0.15, 0.07), moss);
	tint = mix(tint, vec3(0.16, 0.20, 0.10), moss * (1.0 - smoothstep(0.1, 0.3, v.y)) * 0.8);
	Surf s;
	s.albedo = mix(mortar, tint, stone);
	s.h = stone * (0.55 + dome * 0.4);
	s.rough = mix(0.95, 0.5, stone);
	s.ao = mix(0.45, 1.0, stone);
	return s;
}

// The stream: deep blue, streaked along its bed. The streaks drift with the flow in two overlapping steps, so the
// pattern never stretches (the usual flow map walk).
float streaks(vec2 p, vec2 dir) {
	vec2 side = vec2(-dir.y, dir.x);
	float s = 0.0;
	for (int k = -2; k <= 2; k++) {
		s += vnoise((p + dir * float(k) * 0.085) * 9.0 + side * 0.3);
	}
	return s / 5.0;
}

Surf water(vec2 p, float t, float inside) {
	float mid = smoothstep(0.05, 0.75, inside);
	vec4 f = texture(flow_map, p / map_cells);
	vec2 dir = f.rg * 2.0 - 1.0;
	float l = length(dir);
	dir = l > 0.05 ? dir / l : vec2(0.0, 1.0);
	float speed = 0.55 * smoothstep(0.05, 0.4, l);
	float a = fract(t * 0.5);
	float b = fract(t * 0.5 + 0.5);
	float na = streaks(p - dir * a * speed * 2.0, dir);
	float nb = streaks(p - dir * b * speed * 2.0 + 7.3, dir);
	float ripple = mix(na, nb, abs(a * 2.0 - 1.0));
	float slow = fbm(p * 1.3 - dir * t * 0.05);
	float crest = smoothstep(0.60, 0.76, ripple + (slow - 0.5) * 0.30);
	vec3 deep = mix(vec3(0.060, 0.070, 0.125), vec3(0.030, 0.034, 0.075), mid);
	Surf s;
	s.albedo = mix(deep, vec3(0.088, 0.105, 0.190), smoothstep(0.42, 0.68, ripple) * mix(0.75, 0.55, mid));
	s.albedo = mix(s.albedo, vec3(0.27, 0.32, 0.46), crest * mix(0.30, 0.20, mid));
	s.h = 0.05 + ripple * 0.16;
	s.rough = 0.19;
	s.ao = 1.0;
	return s;
}

int class_at(ivec2 c) {
	ivec2 cc = clamp(c, ivec2(0), ivec2(map_cells) - 1);
	return int(texelFetch(class_map, cc, 0).r * 255.0 + 0.5);
}

// distance from p to the unit square of cell c (0 inside)
float cell_dist(vec2 p, vec2 c) {
	vec2 d = max(max(c - p, p - (c + 1.0)), vec2(0.0));
	return length(d);
}

Surf ground(vec2 p, float t) {
	vec2 wp = p + (vec2(fbm(p * 1.3), fbm(p * 1.3 + 31.0)) - 0.5) * 0.45;
	vec2 base = floor(wp);
	vec4 w = vec4(0.0);
	float near_water = 0.0;
	// how far inside the water's edge, in cells
	float inside = (texture(river_map, (p + (wp - p) * 0.45) / map_cells).r - 0.5) * 4.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = base + vec2(float(i), float(j));
			float d = cell_dist(wp, c);
			float k = 1.0 - smoothstep(0.0, border_width, d);
			int cls = class_at(ivec2(c));
			if (cls == 0) w.x += k;
			else if (cls == 1) w.y += k;
			else if (cls == 2) w.z += k;
			else near_water += k;
		}
	}
	w.x += near_water;                               // the stream's own cells hold its grassy banks
	w.w = smoothstep(-0.07, 0.05, inside) * 1.6;
	w.xyz *= 1.0 - smoothstep(-0.04, 0.08, inside);
	float to_water = max(-inside, 0.0);              // cells from the water's edge
	// only the surfaces that are here: most of the Town is one class
	Surf g = Surf(vec3(0.0), 0.5, 1.0, 1.0);
	Surf d = g;
	Surf c = g;
	Surf a = g;
	if (w.x > 0.0) g = grass(p);
	if (w.y > 0.0) d = dirt(p);
	if (w.z > 0.0) c = cobble(p);
	if (w.w > 0.0) a = water(p, t, inside);
	// height-aware blend: the taller surface wins where both are present, then sharpen
	vec4 score = w * (vec4(0.6) + 0.8 * vec4(g.h, d.h, c.h, a.h * 0.5));
	score = pow(max(score, vec4(0.0)), vec4(4.0));
	score /= max(score.x + score.y + score.z + score.w, 1e-5);
	Surf o;
	o.albedo = g.albedo * score.x + d.albedo * score.y + c.albedo * score.z + a.albedo * score.w;
	o.h = g.h * score.x + d.h * score.y + c.h * score.z + a.h * score.w;
	o.rough = g.rough * score.x + d.rough * score.y + c.rough * score.z + a.rough * score.w;
	o.ao = g.ao * score.x + d.ao * score.y + c.ao * score.z + a.ao * score.w;
	// the original's reddish mud along the stream, about 0.3 cell wide, wet at the water's edge
	if (to_water < 0.7) {
		float grain = vnoise(p * 13.0);
		float bank = (1.0 - smoothstep(0.20, 0.44, to_water + (grain - 0.5) * 0.16)) * (1.0 - smoothstep(0.35, 0.75, score.w));
		vec3 mud = mix(vec3(0.235, 0.168, 0.162), vec3(0.340, 0.255, 0.248), grain * 0.6 + vnoise(p * 31.0) * 0.4);
		mud *= mix(0.55, 1.0, smoothstep(0.02, 0.22, to_water));
		o.albedo = mix(o.albedo, mud, bank * 0.9);
		o.rough = mix(o.rough, mix(0.62, 0.92, smoothstep(0.02, 0.2, to_water)), bank);
	}
	return o;
}

void vertex() {
	cell_pos = VERTEX.xz;
}

void fragment() {
	Surf s = ground(cell_pos, TIME);
	// one evaluation per pixel (live Town at 1440p / 144 fps): the height gradient over the ground plane from
	// screen-space derivatives instead of two extra ground() calls
	vec2 dpx = dFdx(cell_pos);
	vec2 dpy = dFdy(cell_pos);
	float dhx = dFdx(s.h);
	float dhy = dFdy(s.h);
	float det = dpx.x * dpy.y - dpx.y * dpy.x;
	vec2 grad = abs(det) > 1e-9 ? vec2(dpy.y * dhx - dpx.y * dhy, -dpy.x * dhx + dpx.x * dhy) / det : vec2(0.0);
	vec3 n = normalize(vec3(-grad.x * 0.06 * normal_strength, -grad.y * 0.06 * normal_strength, 1.0));
	// the class colours above are authored in sRGB like a painter's palette; ALBEDO is linear
	ALBEDO = pow(s.albedo, vec3(2.2));
	ROUGHNESS = s.rough;
	// glints on open water only: on the bank the normals turn within a pixel and gave white dots
	SPECULAR = mix(0.45, 0.10, smoothstep(0.13, 0.22, s.rough));
	AO = s.ao;
	AO_LIGHT_AFFECT = 0.6;
	NORMAL_MAP = n * 0.5 + 0.5;
}
