shader_type spatial;

// Every Definitive item (plan item 93): one mesh, one shared material. The vertex colour is the paint (sRGB), UV2 its metal
// and roughness, UV.x the pattern drawn over it (item_kit.gd PATTERNS). Grime, scratches and a dark outline give the flat
// paint the strong contrast of the original pictures. Engine light map like the other Remake materials (Rule #4).

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"

uniform float gain = 1.0;   // the bag pictures are rendered in their own light

varying vec3 obj_pos;
varying vec3 world_pos;

void vertex() {
	obj_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;   // one light for the whole item: that of its cell
}

// Rows of cells, each second row shifted by half: x, y inside the cell (-0.5 .. 0.5).
vec2 brick(vec2 p) {
	p.x += 0.5 * mod(floor(p.y), 2.0);
	return fract(p) - 0.5;
}

float pattern(int id, vec2 p, float patches) {
	if (id == 1) {   // chain mail: rings with dark holes
		float r = length(brick(p * vec2(10.0, 11.5)));
		return 0.12 + 1.45 * smoothstep(0.12, 0.30, r) * (1.0 - smoothstep(0.40, 0.56, r));
	}
	if (id == 2) {   // scales: each hangs over the one below
		vec2 q = fract(vec2(p.y * 3.9 + p.x * 4.4, p.y * 3.9 - p.x * 4.4));   // each a pointed leaf, light at its tip
		return mix(1.60, 0.22, smoothstep(0.05, 0.95, 0.5 * (q.x + q.y))) * mix(0.40, 1.0, smoothstep(0.0, 0.10, min(q.x, q.y)));
	}
	if (id == 3) {   // a cord wound round
		return 0.25 + 1.05 * abs(sin((p.x * 0.7 + p.y) * 30.0));
	}
	if (id == 4) {   // wood
		return 0.55 + 0.80 * fbm(p * vec2(34.0, 5.0));
	}
	if (id == 5) {   // engraving: a maze of raised and sunk bands
		return mix(0.40, 1.20, smoothstep(-0.45, 0.45, sin(fbm(p * 5.0) * 36.0)));
	}
	if (id == 6) {   // leather: creases and rubbed places
		return 0.60 + 0.75 * patches * (0.6 + 0.8 * fbm(p * 26.0));
	}
	if (id == 7) {   // hanging cloth
		return 0.30 + 0.95 * (0.5 + 0.5 * sin(p.x * 30.0 + 7.0 * fbm(p * vec2(5.0, 1.6))));
	}
	if (id == 10) {   // a cow's hide: black patches
		return mix(1.25, 0.10, smoothstep(0.49, 0.52, fbm(p * 2.6 + 3.1)));
	}
	if (id == 9) {   // writing: rows of short strokes
		float row = fract(p.y * 9.0);
		float word = fbm(vec2(p.x * 26.0, floor(p.y * 9.0) * 7.3));
		return mix(1.12, 0.50, step(0.30, row) * step(row, 0.72) * smoothstep(0.46, 0.52, word)) * (0.86 + 0.28 * fbm(p * 14.0));
	}
	if (id == 8) {   // quilted: diamonds with a stud where the seams cross
		vec2 q = vec2(p.x + p.y, p.x - p.y) * 3.6;
		vec2 e = abs(fract(q) - 0.5);
		float seam = max(e.x, e.y);
		return mix(1.15, 0.45, smoothstep(0.36, 0.49, seam)) + 1.6 * smoothstep(0.44, 0.48, min(e.x, e.y));
	}
	return 1.0;
}

void fragment() {
	float metal = UV2.x;
	vec3 paint = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float patches = fbm(obj_pos.xy * 6.0 + obj_pos.zy * 4.0);
	float fine = fbm(obj_pos.xy * vec2(46.0, 24.0) + obj_pos.yz * 20.0);
	float grime = smoothstep(0.40, 0.72, patches * 0.6 + fine * 0.5);
	vec3 c = paint * mix(mix(0.80, 1.12, grime), 0.42 + 0.95 * grime, step(0.1, metal));   // plate is worn, cloth is not
	c *= pattern(int(UV.x + 0.5), obj_pos.xy, patches);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	c *= mix(1.15, 0.16, smoothstep(0.15, 0.95, edge)) * gain;
	float light = remake_light_sample(world_pos);
	ALBEDO = c * light;
	METALLIC = metal;   // full metal: every Definitive layer gives it real lights and a dim sky to reflect
	ROUGHNESS = clamp(UV2.y + 0.30 * (1.0 - grime) - 0.10, 0.08, 1.0);
	SPECULAR = mix(0.18, 0.6, step(0.1, metal)) * light;   // paint and leather do not shine like plate
	EMISSION = c * light * 0.06;
}
