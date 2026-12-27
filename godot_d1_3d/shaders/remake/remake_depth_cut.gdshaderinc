// Remake Cathedral (plan 2026-12-06-remake-cathedral.md, Task 9): 2D sprites cut by the 3D crypt in front of them.
// Included by entity_lit.gdshader, entity_hd_upscaler.gdshader and remake_sprite_depth_cut.gdshader (canvas_item).
// Everything is behind remake_depth_cut (default false): with it off no texture is read and nothing is discarded,
// so the Legacy look and Town are unchanged.
//
// A sprite pixel is discarded when the crypt's depth at that screen pixel is nearer than the upright,
// camera-facing plane through the sprite's foot point by more than REMAKE_CUT_BIAS units. The plane point under a
// pixel is the foot raised by the pixel's height above the foot on screen (h = dy / REMAKE_HEIGHT_PX_PER_UNIT,
// remake_projection.gd); sideways moves along the plane do not change depth. Depths are measured from the world
// origin (remake_depth_pack.gdshaderinc), the same as the depth texture.
//
// native_25d_view.gd sets the material uniforms while the Cathedral layer lives, and each sprite's foot_world
// (instance uniform). A sprite without a foot keeps the REMAKE_NO_FOOT default and is never cut.

#include "res://shaders/remake/remake_depth_pack.gdshaderinc"

uniform bool remake_depth_cut = false;
uniform sampler2D depth_tex : filter_nearest, repeat_disable;   // RemakeDungeonLayer.depth_texture()
uniform vec3 cam_basis_z = vec3(0.0, 0.0, 1.0);                  // the Remake camera's basis z (towards the camera)
instance uniform vec3 foot_world = vec3(0.0, 1000.0, 0.0);       // y >= REMAKE_NO_FOOT: no foot set

const float REMAKE_CUT_BIAS = 0.05;
const float REMAKE_NO_FOOT = 999.0;
const float REMAKE_HEIGHT_PX_PER_UNIT = 39.191836;   // RemakeProjection.HEIGHT_PX_PER_UNIT

// view2d: the pixel's position in the 2D view (world px, the canvas position of the sprite's vertex).
bool remake_depth_cut_discards(vec2 view2d, vec2 screen_uv) {
	if (!remake_depth_cut || foot_world.y >= REMAKE_NO_FOOT) {
		return false;
	}
	// RemakeProjection.world_to_view2d(foot).y
	float foot_y = (foot_world.x + foot_world.z) * 16.0 - foot_world.y * REMAKE_HEIGHT_PX_PER_UNIT - 16.0;
	float h = (foot_y - view2d.y) / REMAKE_HEIGHT_PX_PER_UNIT;
	vec3 fwd = -cam_basis_z;
	float plane = dot(foot_world, fwd) + h * fwd.y;
	float scene = remake_depth_decode(texture(depth_tex, screen_uv).rgb);
	return scene < plane - REMAKE_CUT_BIAS;
}
