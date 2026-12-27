shader_type spatial;

// The Indie figures (tools/figures/): one shader for skin, cloth, leather, metal, mail, hair, bone, fur, scales, rock.
// Vertex data: COLOR the painted colour, CUSTOM0 the resting position (the grain sticks to the body while it moves),
// CUSTOM1 how much each recolour channel applies, CUSTOM2 roughness, metal, glow, surface pattern / 16.
// Engine light map like the other Indie materials: no tint of brightness, no lift (engine invariant #4).

#include "res://shaders/remake/remake_light_map.gdshaderinc"
#include "res://shaders/remake/remake_figure_grain.gdshaderinc"

// A variant's colours, as the original's colour tables work: what is painted near key_from[i].rgb (sRGB) on channel
// key_from[i].w becomes key_to[i].rgb at its own brightness. tools/figures/measure_colours.py measures the pairs.
uniform int keys = 0;
uniform vec4 key_from[12];
uniform vec4 key_to[12];
uniform float stone = 0.0;          // 1: the whole figure as grey rock (the Gargoyle at rest, Stone Curse)
uniform float glow_energy = 2.0;
uniform vec4 hide = vec4(0.0);      // 1 hides: hair, the armour's own helmet, the quiver, the scabbard (the heroes)
uniform float hood_down = 0.0;      // 1: no hood on the head, a helm or a crown is there (the Warlock)

varying vec3 rp;
varying vec4 mt;

float luma(vec3 c) {
	return dot(c, vec3(0.30, 0.59, 0.11));
}

vec3 recolour(vec3 c, vec4 channel) {
	vec3 hue = c / max(c.r + c.g + c.b, 0.02);
	vec3 sum = vec3(0.0);
	float all = 0.0;
	for (int i = 0; i < keys; i++) {
		vec3 f = key_from[i].rgb;
		vec3 t = key_to[i].rgb;
		vec3 d = hue - f / max(f.r + f.g + f.b, 0.02);
		float w = channel[int(key_from[i].w)] * exp(-90.0 * dot(d, d)) + 1e-6;
		vec3 q = (t + 0.01) / (f + 0.01);
		float turned = smoothstep(1.2, 2.2, max(q.r, max(q.g, q.b)) / min(q.r, min(q.g, q.b)));   // a small shift keeps the painter's hues
		sum += w * mix(c * q, t * luma(c) / luma(f), turned);
		all += w;
	}
	float on = min(channel.x + channel.y + channel.z + channel.w, 1.0);
	return keys > 0 ? clamp(mix(c, sum / max(all, 1e-6), on), 0.0, 1.0) : c;
}

void vertex() {
	rp = CUSTOM0.xyz;
	COLOR.rgb = recolour(COLOR.rgb, CUSTOM1);
	mt = CUSTOM2;
	int part = int(CUSTOM2.w * 16.0 + 0.5);
	float gone = part == 5 ? hide.x : part == 15 ? hood_down : part == 12 ? hide.y : part == 13 ? hide.z : part == 14 ? hide.w : 0.0;
	VERTEX *= 1.0 - step(0.5, gone);    // all its points on one spot: nothing left to draw
}

void fragment() {
	int k = int(mt.w * 16.0 + 0.5);
	k = k == 12 ? 1 : k == 15 ? 2 : k > 12 ? 3 : k;
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float rough = mt.x;
	float metal = mt.y;
	if (stone > 0.0) {
		c = mix(c, vec3(0.16, 0.16, 0.17) * (0.55 + 0.9 * n3(rp * 14.0)) * (0.55 + 1.5 * luma(c)), stone);
		k = stone > 0.5 ? 9 : k;
		rough = mix(rough, 0.95, stone);
		metal *= 1.0 - stone;
	}
	float g = grain(k, rp);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	vec3 bent = abs(det) * NORMAL - sign(det) * (dFdx(g) * r1 + dFdy(g) * r2) * depth_of(k);
	NORMAL = dot(bent, bent) > 1e-18 ? normalize(bent) : NORMAL;     // det is 0 where a triangle covers a corner of the pixel only
	c *= 0.80 + 0.40 * g;
	// metal: a painted sky and ground in the reflection, there is no room to mirror (part of the colour, so the floor's light still rules)
	float ry = reflect(-VIEW, NORMAL).y;
	c *= mix(1.0, 0.55 + 1.9 * smoothstep(0.30, 0.62, ry) * (1.0 - 0.55 * smoothstep(0.70, 0.95, ry)) + 0.35 * smoothstep(-0.35, -0.75, ry), smoothstep(0.1, 0.4, metal));
	ALBEDO = remake_light_map_apply(c, NODE_POSITION_WORLD);
	ROUGHNESS = clamp(rough + (0.5 - g) * 0.22, 0.10, 1.0);
	METALLIC = metal;
	SPECULAR = 0.4;
	EMISSION = c * mt.z * glow_energy * (1.0 - stone);
}
