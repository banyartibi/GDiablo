/**
 * @file diablo_end_rules.hpp
 *
 * The numbers of Diablo's end in a single player game (plan item 153): what he leaves behind and which difficulties are open
 * to a hero. Nothing of the engine is needed here.
 */
#pragma once

#include <vector>

namespace devilution {

/**
 * What falls beside the fixed five (a book, a weapon, an armor, a ring or amulet, a unique item), and how good those are.
 */
struct EndLoot {
	/** Item level of the magic things: their prefixes and suffixes are from its half to it. */
	int itemLevel;
	/** The best of so many rolls falls. */
	int rolls;
	/** The unique item is one that the game gives from these levels on. */
	int uniqueFrom;
	int uniqueTo;
	/** Spectral elixirs, three points on every attribute each. */
	int elixirs;
	/** Of 5000 each. */
	int goldPiles;
};

const EndLoot &EndLootOf(int difficulty);

/**
 * @brief The item level at which the engine makes the wanted unique item, and makes it again from its seed.
 * @param levels what the unique items of one base item ask for, in the order of the engine's table
 * @return -1: another one of the kind always takes its place
 */
int UniqueLevel(const std::vector<int> &levels, int wanted);

/**
 * @brief The highest difficulty open to a hero, 0 to 2 (owner, 2026-12-29: the next one opens with Diablo's death).
 * @param rank PlayerPack's pDiabloKillLevel: 1 when Diablo died in Normal, 2 in Nightmare, 3 in Hell
 * @param savedDifficulty that of his saved game, which stays his; -1: he has none
 */
int OpenDifficulty(int rank, int savedDifficulty);

} // namespace devilution
