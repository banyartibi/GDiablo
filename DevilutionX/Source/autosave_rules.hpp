/**
 * @file autosave_rules.hpp
 *
 * When an autosave is due and what its hero is called (plan item 160; owner, 2026-12-30). Nothing of the engine is needed here.
 */
#pragma once

#include <cstdint>
#include <string>
#include <vector>

#include "utils/stdcompat/string_view.hpp"

namespace devilution {

/** @brief A name no hero has yet: "Biti_autosave", then "Biti_autosave2" and so on, also for a hero who is called so himself. */
std::string AutosaveName(string_view hero, const std::vector<std::string> &taken);

/** @brief Counts the time that is played. A new level of the hero or of the dungeon asks for a save at once. */
class AutosaveClock {
public:
	/** @brief A game begins or was loaded: what was asked for and counted before is forgotten. */
	void Start();
	void Ask();
	/**
	 * @param now milliseconds
	 * @param minutes between two saves; 0: only when it is asked for
	 * @return a save is due, and stays due until Done()
	 */
	bool Tick(uint32_t now, int minutes);
	/** @brief The game stands: this time is not counted. */
	void Pause();
	void Done();

private:
	bool asked_ = false;
	bool isRunning_ = false;
	uint32_t last_ = 0;
	uint32_t played_ = 0;
};

} // namespace devilution
