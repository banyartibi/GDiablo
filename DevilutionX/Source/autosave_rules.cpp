/**
 * @file autosave_rules.cpp
 */
#include "autosave_rules.hpp"

#include <algorithm>

#include "utils/str_cat.hpp"

namespace devilution {

namespace {

constexpr string_view Ending = "_autosave";
constexpr uint32_t Minute = 60000;
/** One step of the game never takes longer; if it seems so the program stood, on a phone in the background. */
constexpr uint32_t LongestStep = 1000;

/** The hero he is an autosave of: "Biti" for "Biti_autosave" and "Biti_autosave2". */
string_view WithoutEnding(string_view name)
{
	size_t end = name.size();
	while (end > 0 && name[end - 1] >= '0' && name[end - 1] <= '9')
		end--;
	const string_view front = name.substr(0, end);
	if (front.size() > Ending.size() && front.substr(front.size() - Ending.size()) == Ending)
		return front.substr(0, front.size() - Ending.size());
	return name;
}

} // namespace

std::string AutosaveName(string_view hero, const std::vector<std::string> &taken)
{
	const string_view base = WithoutEnding(hero);
	std::string name = StrCat(base, Ending);
	for (int number = 2; std::find(taken.begin(), taken.end(), name) != taken.end(); number++)
		name = StrCat(base, Ending, number);
	return name;
}

void AutosaveClock::Start()
{
	*this = {};
}

void AutosaveClock::Ask()
{
	asked_ = true;
}

bool AutosaveClock::Tick(uint32_t now, int minutes)
{
	if (isRunning_)
		played_ += std::min(now - last_, LongestStep);
	isRunning_ = true;
	last_ = now;
	return asked_ || (minutes > 0 && played_ >= static_cast<uint32_t>(minutes) * Minute);
}

void AutosaveClock::Pause()
{
	isRunning_ = false;
}

void AutosaveClock::Done()
{
	asked_ = false;
	played_ = 0;
}

} // namespace devilution
