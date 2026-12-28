/**
 * @file hero_file.h
 *
 * A hero taken out of the game as a file, and one from another machine taken in (plan item 143). Only from the hero choice.
 */
#pragma once

#include <cstdint>
#include <string>

namespace devilution {

enum class HeroFileProblem : uint8_t {
	None,
	NotAHero,
	NeedsHellfire,
	ClassIsOff,
};

struct HeroFile {
	HeroFileProblem problem = HeroFileProblem::NotAHero;
	std::string name;
	int level = 0;
	int heroClass = 0;
};

/** @brief The bytes of a hero's save, which is the file that goes to the other machine. Empty when there is none. */
std::string ReadHeroFile(uint32_t saveNum);

/** @brief Whose save these bytes are. A good one waits in the save folder for TakeHeroFile(); no bytes: forget the last one. */
HeroFile LookAtHeroFile(const std::string &bytes);

/**
 * @brief Puts the hero that LookAtHeroFile() found into the save folder.
 * @param over the save whose place he takes, which is kept in `before_import`; -1: a free number, never over another file
 * @return his save number, or -1
 */
int TakeHeroFile(int over);

} // namespace devilution
