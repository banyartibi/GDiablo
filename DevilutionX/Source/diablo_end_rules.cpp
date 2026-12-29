#include "diablo_end_rules.hpp"

#include <algorithm>

namespace devilution {

namespace {

constexpr EndLoot Loot[] = {
	// level  rolls  unique from, to  elixirs  gold
	{ 30, 8, 8, 17, 1, 1 },
	{ 45, 16, 13, 22, 2, 2 },
	{ 60, 32, 19, 63, 3, 3 },
};

/** What SetupAllItems() adds to the level of an item that is to be unique. */
constexpr int UniqueBonus = 4;

} // namespace

const EndLoot &EndLootOf(int difficulty)
{
	return Loot[std::clamp(difficulty, 0, 2)];
}

int UniqueLevel(const std::vector<int> &levels, int wanted)
{
	if (wanted < 0 || wanted >= static_cast<int>(levels.size()))
		return -1;
	const int level = std::max(levels[wanted] - UniqueBonus, 1);
	const bool overtaken = std::any_of(levels.begin() + wanted + 1, levels.end(), [level](int other) { return other <= level + UniqueBonus; });
	return overtaken ? -1 : level;
}

int OpenDifficulty(int rank, int savedDifficulty)
{
	return std::clamp(std::max(rank, savedDifficulty), 0, 2);
}

} // namespace devilution
