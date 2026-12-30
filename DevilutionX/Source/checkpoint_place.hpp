/**
 * @file checkpoint_place.hpp
 *
 * Where a level's checkpoint lies (plan item 155): free floor in nobody's way, far from every stairs, and never where the hero cannot
 * get to from the way he comes in. Nothing of the engine is needed here, so that any map can be asked.
 */
#pragma once

#include <cstdint>
#include <optional>
#include <vector>

#include "engine/point.hpp"

namespace devilution {

struct CheckpointMap {
	static constexpr int Wide = 112;

	/** Cells the hero can walk on; a closed door is one. */
	std::vector<uint8_t> walk;
	/** Cells the circle may cover: floor with nothing on it or above it. */
	std::vector<uint8_t> free;
	/** Where he comes in, on foot. */
	std::vector<Point> in;
	/** Every stairs, those among them. */
	std::vector<Point> stairs;
	uint32_t seed;

	CheckpointMap();
	static size_t At(Point cell);
};

struct CheckpointPlace {
	Point cell;
	/** So many cells around it are free too: 2 in a room, 0 where the level has nothing better. */
	int room;
	/** On foot from the nearest stairs, and what the farthest cell of its kind has. */
	int steps;
	int farthest;
};

/** @return nothing only when no free cell can be reached at all. */
std::optional<CheckpointPlace> FindCheckpointPlace(const CheckpointMap &map);

} // namespace devilution
