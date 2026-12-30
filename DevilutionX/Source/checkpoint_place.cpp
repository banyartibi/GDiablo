#include "checkpoint_place.hpp"

#include <algorithm>
#include <cstdlib>

namespace devilution {

namespace {

constexpr int Wide = CheckpointMap::Wide;
constexpr int Unreached = -1;

bool IsInside(Point cell)
{
	return cell.x >= 0 && cell.x < Wide && cell.y >= 0 && cell.y < Wide;
}

/** How many steps every cell is from the nearest of these, from side to side only: a corner that he could cut is no way in. */
std::vector<int> StepsFrom(const std::vector<uint8_t> &walk, const std::vector<Point> &from)
{
	std::vector<int> steps(walk.size(), Unreached);
	std::vector<Point> next;
	for (Point cell : from) {
		if (IsInside(cell) && steps[CheckpointMap::At(cell)] == Unreached) {
			steps[CheckpointMap::At(cell)] = 0;
			next.push_back(cell);
		}
	}
	for (size_t i = 0; i < next.size(); i++) {
		const Point cell = next[i];
		for (Point beside : { Point { cell.x + 1, cell.y }, Point { cell.x - 1, cell.y }, Point { cell.x, cell.y + 1 }, Point { cell.x, cell.y - 1 } }) {
			if (!IsInside(beside) || walk[CheckpointMap::At(beside)] == 0 || steps[CheckpointMap::At(beside)] != Unreached)
				continue;
			steps[CheckpointMap::At(beside)] = steps[CheckpointMap::At(cell)] + 1;
			next.push_back(beside);
		}
	}
	return steps;
}

bool IsFreeAround(const CheckpointMap &map, const std::vector<int> &reached, Point cell, int room)
{
	for (int y = cell.y - room; y <= cell.y + room; y++) {
		for (int x = cell.x - room; x <= cell.x + room; x++) {
			if (!IsInside({ x, y }) || map.free[CheckpointMap::At({ x, y })] == 0 || reached[CheckpointMap::At({ x, y })] == Unreached)
				return false;
		}
	}
	return true;
}

} // namespace

CheckpointMap::CheckpointMap()
    : walk(static_cast<size_t>(Wide) * Wide)
    , free(static_cast<size_t>(Wide) * Wide)
    , seed(0)
{
}

size_t CheckpointMap::At(Point cell)
{
	return static_cast<size_t>(cell.y) * Wide + cell.x;
}

std::optional<CheckpointPlace> FindCheckpointPlace(const CheckpointMap &map)
{
	const std::vector<int> reached = StepsFrom(map.walk, map.in);
	const std::vector<int> steps = StepsFrom(map.walk, map.stairs);
	for (int room = 2; room >= 0; room--) {
		std::vector<Point> cells;
		int farthest = 0;
		for (int y = 0; y < Wide; y++) {
			for (int x = 0; x < Wide; x++) {
				if (!IsFreeAround(map, reached, { x, y }, room))
					continue;
				cells.push_back({ x, y });
				farthest = std::max(farthest, steps[CheckpointMap::At({ x, y })]);
			}
		}
		// Far from every stairs, but not always the farthest corner: that would be known after the second level.
		cells.erase(std::remove_if(cells.begin(), cells.end(), [&](Point cell) { return steps[CheckpointMap::At(cell)] * 10 < farthest * 6; }), cells.end());
		if (!cells.empty()) {
			const uint32_t dice = (map.seed ^ (map.seed >> 15)) * 2654435761U;
			const Point cell = cells[(dice >> 8) % cells.size()];
			return CheckpointPlace { cell, room, steps[CheckpointMap::At(cell)], farthest };
		}
	}
	return {};
}

} // namespace devilution
