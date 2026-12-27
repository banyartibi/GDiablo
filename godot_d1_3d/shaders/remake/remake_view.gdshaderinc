// Which camera draws (plan item 97). The dungeon layer draws its world a second time for the sprites' depth cut
// (RemakeDungeonLayer._build_depth_target()); only distances are read from that picture, so a material that covers the
// screen works out no pattern there. The depth camera is the one that sees the depth quad's layer and not the big props':
// the dungeon's own camera sees it the other way round, every other camera (Town, tools) sees both.
// A discard must still run before the question: it changes the depth. Built-ins are not visible in a function, so the
// material passes CAMERA_VISIBLE_LAYERS. The numbers are the layer's DEPTH_QUAD_LAYER and SetPieces.NO_DEPTH_LAYER
// (test_remake_view_cost.gd). The still picture's shape camera sees the quad too, but not layer 16 (still_picture.gd, STUDIO).

const uint REMAKE_DEPTH_QUAD_LAYER = 20u;
const uint REMAKE_NO_DEPTH_LAYER = 19u;
const uint REMAKE_STUDIO_LAYER = 16u;

bool remake_depth_view(uint layers) {
	const uint both = (1u << (REMAKE_NO_DEPTH_LAYER - 1u)) | (1u << (REMAKE_STUDIO_LAYER - 1u));
	return (layers & (1u << (REMAKE_DEPTH_QUAD_LAYER - 1u))) != 0u && (layers & both) != both;
}
