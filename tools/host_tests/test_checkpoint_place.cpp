// checkpoint_place.hpp (plan item 155): free, reachable, far from the stairs, on any map.
#include "host_test.hpp"

#include <cstdlib>

#include "checkpoint_place.hpp"

using namespace devilution;

namespace {

void Dig(CheckpointMap &map, int x0, int y0, int x1, int y1, bool isFree = true)
{
	for (int y = y0; y <= y1; y++) {
		for (int x = x0; x <= x1; x++) {
			map.walk[CheckpointMap::At({ x, y })] = 1;
			map.free[CheckpointMap::At({ x, y })] = isFree ? 1 : 0;
		}
	}
}

bool IsIn(Point cell, int x0, int y0, int x1, int y1)
{
	return cell.x >= x0 && cell.x <= x1 && cell.y >= y0 && cell.y <= y1;
}

} // namespace

HOST_TEST(checkpoint_lies_in_the_far_room_and_not_in_the_corridor)
{
	CheckpointMap map;
	Dig(map, 20, 20, 29, 29);
	Dig(map, 30, 24, 60, 25); // two cells wide
	Dig(map, 61, 20, 72, 31);
	map.in = { { 21, 21 } };
	map.stairs = map.in;
	for (map.seed = 0; map.seed < 500; map.seed++) {
		const auto place = FindCheckpointPlace(map);
		CHECK(place && place->room == 2 && IsIn(place->cell, 63, 22, 70, 29));
	}
}

HOST_TEST(checkpoint_is_never_where_he_cannot_walk)
{
	CheckpointMap map;
	Dig(map, 20, 20, 30, 30);
	Dig(map, 60, 60, 90, 90); // a hall behind a lever, with the way down in it
	map.in = { { 21, 21 } };
	map.stairs = { { 21, 21 }, { 75, 75 } };
	for (map.seed = 0; map.seed < 500; map.seed++) {
		const auto place = FindCheckpointPlace(map);
		CHECK(place && IsIn(place->cell, 22, 22, 28, 28));
	}
}

HOST_TEST(checkpoint_keeps_away_from_both_stairs)
{
	CheckpointMap map;
	Dig(map, 20, 20, 90, 26);
	map.in = { { 20, 23 } };
	map.stairs = { { 20, 23 }, { 90, 23 } };
	for (map.seed = 0; map.seed < 500; map.seed++) {
		const auto place = FindCheckpointPlace(map);
		CHECK(place && place->steps * 10 >= place->farthest * 6);
		CHECK(std::abs(place->cell.x - 55) <= 15);
	}
}

HOST_TEST(checkpoint_leaves_things_and_arches_alone)
{
	CheckpointMap map;
	Dig(map, 20, 20, 40, 40, false);
	Dig(map, 30, 30, 36, 36);
	map.in = { { 20, 20 } };
	map.stairs = map.in;
	for (map.seed = 0; map.seed < 100; map.seed++) {
		const auto place = FindCheckpointPlace(map);
		CHECK(place && IsIn(place->cell, 32, 32, 34, 34));
	}
}

HOST_TEST(checkpoint_makes_do_with_less)
{
	CheckpointMap map;
	Dig(map, 20, 20, 60, 22); // three wide: one cell on either side
	map.in = { { 20, 21 } };
	map.stairs = map.in;
	auto place = FindCheckpointPlace(map);
	CHECK(place && place->room == 1 && place->cell.y == 21);

	map = {};
	Dig(map, 20, 20, 60, 20);
	map.in = { { 20, 20 } };
	map.stairs = map.in;
	place = FindCheckpointPlace(map);
	CHECK(place && place->room == 0 && place->cell.y == 20 && place->cell.x >= 44);

	map = {};
	map.in = { { 20, 20 } };
	map.stairs = map.in;
	CHECK(!FindCheckpointPlace(map));
}

HOST_TEST(checkpoint_is_the_same_for_the_same_level_and_moves_with_the_seed)
{
	CheckpointMap map;
	Dig(map, 16, 16, 95, 95);
	map.in = { { 16, 16 } };
	map.stairs = map.in;
	map.seed = 4711;
	const Point first = FindCheckpointPlace(map)->cell;
	CHECK(FindCheckpointPlace(map)->cell == first);
	int elsewhere = 0;
	for (map.seed = 0; map.seed < 100; map.seed++) {
		if (FindCheckpointPlace(map)->cell != first)
			elsewhere++;
	}
	CHECK(elsewhere > 95);
}
