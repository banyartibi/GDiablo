// Remake Cathedral (plan 2026-12-06-remake-cathedral.md, Task 9): the depth the 2D sprites are cut by,
// packed into 24 bits of an RGBA8 viewport (remake_depth_pack.gdshader writes it, remake_depth_cut.gdshaderinc
// reads it).
//
// The value is a point's depth along the Remake camera's view direction measured from the world origin,
// dot(p, -cam_basis_z): the camera-space depth minus the camera's own (a constant per frame). The camera only
// translates, so the sprites need no per-frame camera uniform. 24 bits over REMAKE_DEPTH_RANGE units is a
// step of 0.000015 units; the 112 x 112 dungeon spans about -146..8.

const float REMAKE_DEPTH_OFFSET = 192.0;
const float REMAKE_DEPTH_RANGE = 256.0;
// floor (y = 0), its pebbles and decals: never an occluder (a sprite's lower half would be cut by the floor
// in front of its feet)
const float REMAKE_DEPTH_FLOOR_Y = 0.1;

vec3 remake_depth_encode(float d) {
	float t = clamp((d + REMAKE_DEPTH_OFFSET) / REMAKE_DEPTH_RANGE, 0.0, 1.0);
	float v = floor(t * 16777215.0 + 0.5);
	float r = floor(v / 65536.0);
	v -= r * 65536.0;
	float g = floor(v / 256.0);
	float b = v - g * 256.0;
	return vec3(r, g, b) / 255.0;
}

// The "nothing here" value (all bytes 255) decodes to the far end, never in front of a sprite.
float remake_depth_decode(vec3 c) {
	vec3 b = floor(c * 255.0 + 0.5);
	return (b.r * 65536.0 + b.g * 256.0 + b.b) / 16777215.0 * REMAKE_DEPTH_RANGE - REMAKE_DEPTH_OFFSET;
}
