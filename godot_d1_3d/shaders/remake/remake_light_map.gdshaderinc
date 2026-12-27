// The engine's light map on a Remake character in a 3D dungeon world (RemakeCharacter.set_light_map): a
// 112 x 112 texture, one texel per cell, sampled where the part stands (world xz / 112). light_map_mix is 0
// until a map is set, so Town and the atlas render exactly as before. Scales the albedo by the map only;
// no tint and no lift (GEMINI.md Rule #4).
// The Cathedral layer's map (cathedral-render-path.md) is R8 = the raw engine light level (dLight 0 = fully lit
// .. 15 = darkest), so .r * 255 is the level; converted like its remake_light_sample(): 1 - level / 15, floor 0.02.
// At the Cathedral merge this include can switch to the layer's global remake_light_sample() per fragment.
uniform sampler2D light_map : hint_default_white, filter_linear, repeat_disable;
uniform float light_map_mix = 0.0;

vec3 remake_light_map_apply(vec3 albedo, vec3 node_world) {
	float level = clamp(texture(light_map, node_world.xz / 112.0).r * 255.0, 0.0, 15.0);
	float l = max(1.0 - level / 15.0, 0.02);
	return albedo * mix(1.0, l, light_map_mix);
}
