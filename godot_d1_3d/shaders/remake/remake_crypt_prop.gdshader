shader_type spatial;

// Remake Cathedral prop surface (cathedral_props.gd): a plain coloured material (bone, blood, eye sockets) lit
// like the crypt stone, so what the engine leaves dark stays dark. clearcoat > 0 gives fresh blood its wet glint.
// mottle > 0 breaks the flat colour up with world-space noise: clotted crust (darker, browner, matt) and, where
// the noise peaks, the colour as given with the gloss and clear coat; at mottle 0 the surface is uniform.

#include "res://shaders/remake/remake_noise.gdshaderinc"
#include "res://shaders/remake/remake_lightmap.gdshaderinc"
#ifdef REMAKE_CELL_FADE
#include "res://shaders/remake/remake_cell_fade.gdshaderinc"
#endif

uniform vec4 base_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float clearcoat : hint_range(0.0, 1.0) = 0.0;
uniform float clearcoat_roughness : hint_range(0.0, 1.0) = 0.1;
uniform float mottle : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

const vec3 CRUST = vec3(0.012, 0.004, 0.003);   // linear: near-black brown clot

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
	// projected onto the plane the surface faces, so an upright one shows clots, not stripes
	vec3 facing = abs(normalize(world_normal));
	vec2 p = facing.y > max(facing.x, facing.z) ? world_pos.xz : (facing.x > facing.z ? world_pos.zy : world_pos.xy);
	float n = fbm(p * 16.0) * 0.7 + vnoise(p * 47.0) * 0.3;   // clots a few cm across
	float wet = mix(1.0, smoothstep(0.50, 0.64, n), mottle);    // 1 where the surface keeps its own colour and gloss
	float crust = mix(0.0, (1.0 - wet) * (0.5 + 0.5 * vnoise(p * 17.0)), mottle);
	vec3 c = mix(base_color.rgb, CRUST, crust);
	float light = remake_light_sample_wall(world_pos, normalize(world_normal), 0.4);
	ALBEDO = c * light;
	ROUGHNESS = mix(0.85, roughness, wet);
	SPECULAR = specular * light * mix(0.4, 1.0, wet);   // no glints where the engine says it is dark
	CLEARCOAT = clearcoat * light * wet;
	CLEARCOAT_ROUGHNESS = clearcoat_roughness;
}
