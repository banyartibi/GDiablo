// diablo_end_rules.hpp (plan item 153): what Diablo leaves behind, by difficulty, and uniques that stay themselves.
#include "host_test.hpp"

#include <vector>

#include "diablo_end_rules.hpp"

using namespace devilution;

HOST_TEST(diablo_end_the_loot_grows_with_the_difficulty)
{
	const EndLoot &normal = EndLootOf(0);
	const EndLoot &nightmare = EndLootOf(1);
	const EndLoot &hell = EndLootOf(2);
	CHECK(normal.itemLevel == 30 && nightmare.itemLevel == 45 && hell.itemLevel == 60);
	CHECK(normal.uniqueFrom == 8 && normal.uniqueTo == 17);
	CHECK(nightmare.uniqueFrom == 13 && nightmare.uniqueTo == 22);
	CHECK(hell.uniqueFrom == 19 && hell.uniqueTo == 63);
	CHECK(normal.elixirs == 1 && nightmare.elixirs == 2 && hell.elixirs == 3);
	CHECK(normal.goldPiles == 1 && nightmare.goldPiles == 2 && hell.goldPiles == 3);
	CHECK(normal.rolls < nightmare.rolls && nightmare.rolls < hell.rolls);
	CHECK(&EndLootOf(-1) == &normal && &EndLootOf(7) == &hell); // a broken save's difficulty
}

HOST_TEST(diablo_end_a_unique_is_built_at_a_level_that_gives_it_again)
{
	// The engine takes the last one of the kind that the level (and four more) allows, in the order of its table.
	const std::vector<int> levels { 2, 11, 16 };
	CHECK(UniqueLevel(levels, 0) == 1);
	CHECK(UniqueLevel(levels, 1) == 7);
	CHECK(UniqueLevel(levels, 2) == 12);
	// A later one that asks for less always wins: the first can never come back.
	CHECK(UniqueLevel(std::vector<int> { 9, 4 }, 0) == -1);
	CHECK(UniqueLevel(std::vector<int> { 9, 4 }, 1) == 1);
	CHECK(UniqueLevel(std::vector<int> { 9, 9 }, 0) == -1);
	CHECK(UniqueLevel(std::vector<int> { 1, 5 }, 0) == -1); // even at level 1 the four more allow the second
	CHECK(UniqueLevel(std::vector<int> { 1, 6 }, 0) == 1);
	CHECK(UniqueLevel(std::vector<int> {}, 0) == -1);
	CHECK(UniqueLevel(levels, 3) == -1);
}

HOST_TEST(diablo_end_what_is_open_to_a_hero)
{
	CHECK(OpenDifficulty(0, -1) == 0);
	CHECK(OpenDifficulty(1, -1) == 1);
	CHECK(OpenDifficulty(2, 0) == 2);
	CHECK(OpenDifficulty(3, 2) == 2);  // Diablo dead in Hell too: there is nothing further
	CHECK(OpenDifficulty(0, 2) == 2);  // a save from before the locks is not taken from him
	CHECK(OpenDifficulty(200, -1) == 2);
}
