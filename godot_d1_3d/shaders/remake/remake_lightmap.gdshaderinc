// The engine's light map for the Remake dungeon materials (docs/superpowers/plans/2026-12-06-remake-cathedral.md).
// remake_light_map: 112x112 R8, texel (x, y) = cell (x, y), holding the get_dungeon_light_grid byte as is
// (Diablo's dLight: 0 = fully lit .. 15 = darkest). The dungeon layer uploads it and sets
// remake_light_map_enabled to 1 while it lives. Cell (x, y) covers world x in [x, x+1], z in [y, y+1].

global uniform sampler2D remake_light_map : filter_linear, repeat_disable;
global uniform float remake_light_map_enabled;

const float REMAKE_LIGHT_CELLS = 112.0;
const float REMAKE_LIGHT_FLOOR = 0.02;   // the engine darkness is the master; this only avoids exact 0 in the maths
const float REMAKE_LIGHT_DARK = 0.0205;   // at or below it a place lies in the engine's full dark: no pattern can be seen there

float remake_light_level(ivec2 c) {
	ivec2 cc = clamp(c, ivec2(0), ivec2(int(REMAKE_LIGHT_CELLS) - 1));
	return texelFetch(remake_light_map, cc, 0).r * 255.0;
}

// Brightness 0..1 at a world position: bilinear between cell centres, 1.0 when the map is off.
float remake_light_at(vec3 world_pos) {
	if (remake_light_map_enabled < 0.5) {
		return 1.0;
	}
#if CURRENT_RENDERER == RENDERER_MOBILE
	float l = textureLod(remake_light_map, world_pos.xz / REMAKE_LIGHT_CELLS, 0.0).r * 255.0;   // the sampler does the same four texels
#else
	vec2 p = world_pos.xz - 0.5;   // cell centres sit at integer + 0.5
	vec2 i = floor(p);
	vec2 f = p - i;
	ivec2 c = ivec2(i);
	float l = mix(mix(remake_light_level(c), remake_light_level(c + ivec2(1, 0)), f.x),
		mix(remake_light_level(c + ivec2(0, 1)), remake_light_level(c + ivec2(1, 1)), f.x), f.y);
#endif
	return max(1.0 - clamp(l, 0.0, 15.0) / 15.0, REMAKE_LIGHT_FLOOR);
}

// A wall face or a pillar side stands on the edge of its cell, half in the dark of the solid cell behind it: it takes
// the light of the cell it looks into (`reach` cells in front of it), or, dimmer, that of its own cell: the original
// lights a wall by its own cell, so the back of a lit room's wall can be seen. Tops and floors read their own place.
float remake_light_at_wall(vec3 world_pos, vec3 world_normal, float reach) {
	float l = length(world_normal.xz);
	if (l < 0.35) {
		return remake_light_at(world_pos);
	}
	vec3 front = vec3(world_normal.x, 0.0, world_normal.z) / l;
	return max(remake_light_at(world_pos + front * reach), remake_light_at(world_pos - front * 0.4) * 0.65);
}

// What the materials call, in fragment() only. The still picture's studio (still_picture.gd, STUDIO) draws at full
// light: its cameras are those that do not see layer 16. Built-ins are not visible in a function, so these are macros.
#if CURRENT_RENDERER == RENDERER_MOBILE
#define REMAKE_STUDIO ((CAMERA_VISIBLE_LAYERS & (1u << 15u)) == 0u)
#define remake_light_sample(p) (REMAKE_STUDIO ? 1.0 : remake_light_at(p))
#define remake_light_sample_wall(p, n, r) (REMAKE_STUDIO ? 1.0 : remake_light_at_wall(p, n, r))
#else
#define remake_light_sample(p) remake_light_at(p)
#define remake_light_sample_wall(p, n, r) remake_light_at_wall(p, n, r)
#endif
