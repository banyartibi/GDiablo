// Per-cell wall fade for structure merged per chunk (plan item 76, Hell, 2026-12-15).
// Only compiled into a material's twin built with `#define REMAKE_CELL_FADE` (RemakeCathedralLevelBuilder
// cell_fade_twin()), so the shared opaque materials never carry the discard.
//
// The Cathedral fades a wall by moving its own cell mesh into the transparent pass. Hell's structure is merged into one
// mesh per 8 x 8 chunk (one mesh per cell cost 1300-1800 draw calls), so it stays opaque and fades in the shader:
//   * every merged vertex carries its cell in UV2 (cell x, cell y);
//   * cell_fade_map (112 x 112 R8, texel = cell) holds the cell's fade 0..1, written by RemakeDungeonLayer from the
//     engine's transparency mask, with the same timing as the Cathedral fade;
//   * a faded fragment is dropped on an ordered 4 x 4 screen pattern so that a share of cell_fade_alpha stays drawn
//     (the Cathedral's 0.62). Opaque, so depth, sprite cut and draw calls stay as they are.

uniform sampler2D cell_fade_map : filter_nearest, repeat_disable;
uniform float cell_fade_alpha = 0.62;
varying flat vec2 cell_fade_cell;

const float CELL_FADE_BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

// true when this fragment of a faded cell is dropped
bool cell_fade_drop(vec2 frag) {
	ivec2 c = clamp(ivec2(cell_fade_cell + 0.5), ivec2(0), ivec2(111));
	float f = texelFetch(cell_fade_map, c, 0).r;
	if (f <= 0.0) {
		return false;
	}
	float keep = mix(1.0, cell_fade_alpha, clamp(f, 0.0, 1.0));
	ivec2 p = ivec2(mod(floor(frag), 4.0));
	return (CELL_FADE_BAYER[p.y * 4 + p.x] + 0.5) / 16.0 >= keep;
}
