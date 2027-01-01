shader_type spatial;

// The Definitive level objects (tools/figures/thing.py, assets/objects/): one material for all of them. Vertex data: COLOR the
// painted colour, CUSTOM0 roughness, metal, glow, surface pattern / 16. The grain follows the object's own space, so equal
// objects look equal at every place. The engine light map rules: no tint, no lift (engine invariant #4).

#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#include "res://shaders/remake/remake_figure_grain.gdshaderinc"

uniform float glow_energy = 2.0;
#ifdef REMAKE_OBJECT_FADE          // what belongs to a wall that turns see-through (object_store.gd fading_material())
uniform float fade_alpha = 0.62;
instance uniform float fade = 0.0;
#endif

varying vec3 rp;
varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 mt;

void vertex() {
	rp = VERTEX;
	mt = CUSTOM0;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int k = int(mt.w * 16.0 + 0.5);
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float g = grain(k, rp);
	float deep = depth_of(k);
	if (k == 0 || k == 2) deep *= 0.4;      // skin and rags: finer than on the figures, which are seen smaller
	if (k == 15) {      // water and blood: slow ripples
		g = n3(vec3(rp.xz * 9.0, TIME * 0.45)) * 0.6 + n3(vec3(rp.zx * 21.0 + 5.0, TIME * 0.8)) * 0.4;
		deep = 0.012;
	}
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	vec3 bent = abs(det) * NORMAL - sign(det) * (dFdx(g) * r1 + dFdy(g) * r2) * deep;
	NORMAL = dot(bent, bent) > 1e-18 ? normalize(bent) : NORMAL;     // det is 0 where a triangle covers a corner of the pixel only
	c *= 0.80 + 0.40 * g;
	float metal = mt.y;
	// Full PBR, always on: no sky painted into the metal; the layers' lights and dim sky reflect for real.
	float light = remake_light_sample_wall(world_pos, normalize(world_normal), 0.4);
	ALBEDO = c * light;
	ROUGHNESS = clamp(mt.x + (0.5 - g) * 0.22, 0.06, 1.0);
	METALLIC = metal;
	SPECULAR = 0.5 * light;   // no glints where the engine says it is dark
	AO = clamp(0.70 + 0.50 * g, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.6;
	EMISSION = c * mt.z * glow_energy * light;
#ifdef REMAKE_OBJECT_FADE
	ALPHA = mix(1.0, fade_alpha, clamp(fade, 0.0, 1.0));
#endif
}
