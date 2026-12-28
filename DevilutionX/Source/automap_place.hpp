/**
 * @file automap_place.hpp
 *
 * What the core tells its host of the map (plan item 147).
 */
#pragma once

#include <cstdint>

namespace devilution {

/** One of the map's 40 x 40 places, 2 x 2 cells of the level each. All 0: the hero does not know it. */
struct AutomapPlace {
	/** AutomapTile::Types in automap.cpp */
	uint8_t type = 0;
	/** AutomapTile::Flags there */
	uint8_t flags = 0;
	/** MapExplorationType */
	uint8_t known = 0;
};

} // namespace devilution
