shader_type spatial;

// The Definitive figures (tools/figures/): one shader for skin, cloth, leather, metal, mail, hair, bone, fur, scales, rock.
// Vertex data: COLOR the painted colour, CUSTOM0 the resting position (the grain sticks to the body while it moves),
// CUSTOM1 how much each recolour channel applies, CUSTOM2 roughness, metal, glow, surface pattern / 16.
// Engine light map like the other Definitive materials: no tint of brightness, no lift (engine invariant #4).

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
uniform float aaa_hero = 0.0;         // 1: the AAA hero path (finer grain, stronger glow; the metal is full PBR either way)
uniform float use_detail = 0.0;       // 1: triplanar micro-detail from detail_tex (item 65, texture phase)
uniform sampler2D detail_tex;         // 4x4 tiles, tile id = surface pattern; R height, G roughness, B albedo micro, A cavity
uniform float use_albedo = 0.0;       // 1: UV-mapped skin, with quieter surface detail across the outfit
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float use_pbr_albedo = 0.0;   // 1: armour albedo (pbr_* meta; contract scratch/pbr/pipeline/contract.md), off: byte-identical vertex paint
uniform float use_pbr_normal = 0.0;   // 1: armour normal, per-slot so a missing map disables only its own slot
uniform float use_pbr_rough = 0.0;    // 1: armour roughness (absolute)
uniform sampler2D armour_albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D armour_normal_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D armour_rough_tex : filter_linear_mipmap, repeat_disable;
uniform float armour_normal_strength = 1.0;
uniform float use_emissive = 0.0;     // 1: emissive_tex in armour UV space (covered patterns); the vertex glow term stays as fallback
uniform sampler2D emissive_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float use_skin_emissive = 0.0;  // 1: skin_emissive_tex in skin UV space (pid 0, e.g. glowing eyes)
uniform sampler2D skin_emissive_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float detail_scale = 1.2;     // atlas tiles per unit
uniform float detail_strength = 1.0;  // 0: flat; 1: as authored

varying vec3 rp;
varying vec4 mt;
varying vec3 rnorm;
varying vec2 auv;

float luma(vec3 c) {
	return dot(c, vec3(0.30, 0.59, 0.11));
}

// The patterns whose UVs point into the armour atlas (contract §3); bone/fur/scales/rock/wood/hood stay procedural.
bool pbr_covered(int pid) {
	return pid == 1 || pid == 2 || pid == 3 || pid == 4 || pid == 5 || pid == 11 || pid == 12 || pid == 13 || pid == 14;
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
	rnorm = NORMAL;
	auv = UV;
	COLOR.rgb = recolour(COLOR.rgb, CUSTOM1);
	mt = CUSTOM2;
	int part = int(CUSTOM2.w * 16.0 + 0.5);
	float gone = part == 5 ? hide.x : part == 15 ? hood_down : part == 12 ? hide.y : part == 13 ? hide.z : part == 14 ? hide.w : 0.0;
	VERTEX *= 1.0 - step(0.5, gone);    // all its points on one spot: nothing left to draw
}

void fragment() {
	int pid = int(mt.w * 16.0 + 0.5);
	int k = pid;
	k = k == 12 ? 1 : k == 15 ? 2 : k > 12 ? 3 : k;
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	bool uv_ok = auv.x >= 0.0 && auv.y >= 0.0;   // (-1, -1) sentinel: the piece has no UVs, no map here (contract §3)
	bool covered = pbr_covered(pid);
	if (use_albedo > 0.5 && pid == 0 && uv_ok) {
		c *= texture(albedo_tex, auv).rgb;
	}
	if (use_pbr_albedo > 0.5 && covered && uv_ok) {
		c *= texture(armour_albedo_tex, auv).rgb;   // multiplier detail around the paint, like the skin map
	}
	float rough = mt.x;
	if (use_pbr_rough > 0.5 && covered && uv_ok) {
		rough = texture(armour_rough_tex, auv).r;   // absolute roughness; grain/detail modulation below still applies
	}
	vec3 emap = vec3(0.0);
	if (uv_ok && pid == 0 && use_skin_emissive > 0.5) {
		emap = texture(skin_emissive_tex, auv).rgb;
	} else if (uv_ok && covered && use_emissive > 0.5) {
		emap = texture(emissive_tex, auv).rgb;
	}
	if (use_pbr_normal > 0.5 && covered && uv_ok) {
		// tangent-space normal via the per-pixel derivative frame (the packed mesh carries no tangents).
		// The production import is two-channel (BC5 / EAC-RG, compress/normal_map=1): sampled .b carries no baked Z,
		// so rebuild it from xy. And Y flips: the pipeline flips V (heroes.py), so this frame's +v runs against
		// Blender's baked green-up (verified bake-side, scratch/pbr/bake/mirror_check.log) — decode must flip it back.
		vec2 txy = texture(armour_normal_tex, auv).rg * 2.0 - 1.0;
		txy.x *= armour_normal_strength;
		txy.y *= -armour_normal_strength;
		vec3 tn = vec3(txy, sqrt(clamp(1.0 - dot(txy, txy), 0.0, 1.0)));
		vec3 qx = dFdx(VERTEX);   // fragment VERTEX is in view space, like NORMAL
		vec3 qy = dFdy(VERTEX);
		vec2 tx = dFdx(auv);
		vec2 ty = dFdy(auv);
		float det = tx.x * ty.y - ty.x * tx.y;
		if (abs(det) > 1e-8) {
			vec3 nn = normalize(NORMAL);
			vec3 t1 = normalize((qx * ty.y - qy * tx.y) / det);
			vec3 t2 = normalize((qy * tx.x - qx * ty.x) / det);
			t1 = normalize(t1 - nn * dot(t1, nn));
			t2 = normalize(t2 - nn * dot(t2, nn));
			t2 = normalize(t2 - t1 * dot(t2, t1));
			NORMAL = normalize(t1 * tn.x + t2 * tn.y + nn * tn.z);
		}
	}
	float metal = mt.y;
	if (stone > 0.0) {
		c = mix(c, vec3(0.16, 0.16, 0.17) * (0.55 + 0.9 * n3(rp * 14.0)) * (0.55 + 1.5 * luma(c)), stone);
		k = stone > 0.5 ? 9 : k;
		rough = mix(rough, 0.95, stone);
		metal *= 1.0 - stone;
	}
	vec4 dt = vec4(0.5, 0.5, 0.5, 1.0);
	if (use_detail > 0.5) {
		vec3 on = normalize(rnorm);
		vec3 w = pow(abs(on), vec3(6.0));
		w /= (w.x + w.y + w.z + 1e-6);
		vec2 toff = vec2(mod(float(pid), 4.0), floor(float(pid) / 4.0)) * 0.25;
		vec2 uvx = rp.zy * detail_scale;
		vec2 uvy = rp.xz * detail_scale;
		vec2 uvz = rp.xy * detail_scale;
		vec4 tx = texture(detail_tex, toff + (fract(uvx) * 0.94 + 0.03) * 0.25);
		vec4 ty = texture(detail_tex, toff + (fract(uvy) * 0.94 + 0.03) * 0.25);
		vec4 tz = texture(detail_tex, toff + (fract(uvz) * 0.94 + 0.03) * 0.25);
		dt = tx * w.x + ty * w.y + tz * w.z;
		float e = 0.004;
		float bs = depth_of(k) * detail_scale * detail_strength;
		vec2 gx = vec2(texture(detail_tex, toff + (fract(uvx + vec2(e, 0.0)) * 0.94 + 0.03) * 0.25).r - tx.r,
				texture(detail_tex, toff + (fract(uvx + vec2(0.0, e)) * 0.94 + 0.03) * 0.25).r - tx.r) / e;
		vec2 gy = vec2(texture(detail_tex, toff + (fract(uvy + vec2(e, 0.0)) * 0.94 + 0.03) * 0.25).r - ty.r,
				texture(detail_tex, toff + (fract(uvy + vec2(0.0, e)) * 0.94 + 0.03) * 0.25).r - ty.r) / e;
		vec2 gz = vec2(texture(detail_tex, toff + (fract(uvz + vec2(e, 0.0)) * 0.94 + 0.03) * 0.25).r - tz.r,
				texture(detail_tex, toff + (fract(uvz + vec2(0.0, e)) * 0.94 + 0.03) * 0.25).r - tz.r) / e;
		gx = clamp(gx, -10.0, 10.0);
		gy = clamp(gy, -10.0, 10.0);
		gz = clamp(gz, -10.0, 10.0);
		float sx = sign(on.x), sy = sign(on.y), sz = sign(on.z);
		vec3 acc = (vec3(sx, 0.0, 0.0) - (vec3(0.0, 0.0, sx) * gx.x + vec3(0.0, 1.0, 0.0) * gx.y) * bs) * w.x
			+ (vec3(0.0, sy, 0.0) - (vec3(sy, 0.0, 0.0) * gy.x + vec3(0.0, 0.0, 1.0) * gy.y) * bs) * w.y
			+ (vec3(0.0, 0.0, sz) - (vec3(sz, 0.0, 0.0) * gz.x + vec3(0.0, 1.0, 0.0) * gz.y) * bs) * w.z;
		if (use_albedo > 0.5) {
			// Fragment normals are view-space. Keep the skinned base normal and
			// transform only the local height gradient, without the axis weights.
			float strength = k == 0 ? 0.06 : 0.24;
			vec3 slope = acc - sign(on) * w;
			NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * (strength * slope));
			dt = mix(vec4(0.5, 0.5, 0.5, 1.0), dt, strength);
		} else {
			NORMAL = normalize(MODEL_NORMAL_MATRIX * normalize(acc));
		}
		c *= mix(vec3(1.0), clamp(dt.bbb * 2.0, 0.0, 2.0), 0.85);
		// dt.a, the detail cavity, is not multiplied into the colour: it reaches the surface as AO below
	}
	float g = grain(k, rp);
	if (aaa_hero > 0.5) {
		g = g * 0.55 + 0.45 * grain(k, rp * 3.7 + 11.0);
	}
	if (use_albedo > 0.5) {
		g = mix(0.5, g, k == 0 ? 0.035 : 0.15);
	}
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	vec3 bent = abs(det) * NORMAL - sign(det) * (dFdx(g) * r1 + dFdy(g) * r2) * depth_of(k);
	NORMAL = dot(bent, bent) > 1e-18 ? normalize(bent) : NORMAL;     // det is 0 where a triangle covers a corner of the pixel only
	c *= 0.80 + 0.40 * g;
	// Full PBR, always on: the albedo stays the bare paint, lit only by the engine's light map (Rule #4).
	// Metals reflect the layers' real lights and the dim sky of their environment; no sky is painted into
	// the colour any more, and the edge light a fresnel reflection gives comes from those same lights.
	vec3 lit = remake_light_map_apply(c, NODE_POSITION_WORLD);
	ALBEDO = lit;
	ROUGHNESS = clamp(rough + (0.5 - g) * 0.22 + (use_detail > 0.5 ? (dt.g - 0.5) * 0.5 : 0.0), 0.10, 1.0);
	METALLIC = metal;
	SPECULAR = 0.5;
	AO = clamp((0.70 + 0.50 * g) * (use_detail > 0.5 ? mix(1.0, dt.a, 0.85) : 1.0), 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.6;
	EMISSION = (c * mt.z + emap) * glow_energy * (1.0 + aaa_hero * 0.5) * (1.0 - stone);   // emap is 0 without an emissive map: the vertex glow alone, as before
}
