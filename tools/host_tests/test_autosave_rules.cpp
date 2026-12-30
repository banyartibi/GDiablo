// autosave_rules.hpp (plan item 160): when an autosave is due, and its hero's name.
#include "host_test.hpp"

#include "autosave_rules.hpp"

using namespace devilution;

namespace {

/** Plays in steps of 50 ms and tells after how many milliseconds a save was due; -1: never. */
int PlayedUntilDue(AutosaveClock &clock, uint32_t &now, int minutes, int most)
{
	for (int played = 0; played <= most; played += 50) {
		if (clock.Tick(now, minutes))
			return played;
		now += 50;
	}
	return -1;
}

} // namespace

HOST_TEST(autosave_has_a_name_of_its_own)
{
	CHECK(AutosaveName("Biti", {}) == "Biti_autosave");
	CHECK(AutosaveName("Biti", { "Biti", "Other_autosave" }) == "Biti_autosave");
	CHECK(AutosaveName("Biti", { "Biti_autosave", "Biti_autosave2" }) == "Biti_autosave3");
	CHECK(AutosaveName("Biti_autosave", { "Biti", "Biti_autosave" }) == "Biti_autosave2"); // of a hero who was an autosave himself
	CHECK(AutosaveName("Biti_autosave2", { "Biti_autosave", "Biti_autosave2" }) == "Biti_autosave3");
	CHECK(AutosaveName("Hero7", {}) == "Hero7_autosave" && AutosaveName("77", {}) == "77_autosave");
	CHECK(AutosaveName("_autosave", {}) == "_autosave_autosave");
	CHECK(AutosaveName(std::string(15, 'x'), {}).size() < 32); // PlayerNameLength
}

HOST_TEST(autosave_comes_every_few_minutes)
{
	for (const int minutes : { 1, 3, 5, 10, 30 }) {
		AutosaveClock clock;
		uint32_t now = 0xFFFFF000U; // the clock of the computer may go round
		CHECK(PlayedUntilDue(clock, now, minutes, minutes * 60000 + 1000) == minutes * 60000);
		CHECK(clock.Tick(now, minutes)); // stays due while it could not be written
		clock.Done();
		CHECK(PlayedUntilDue(clock, now, minutes, minutes * 60000 + 1000) == minutes * 60000);
	}
}

HOST_TEST(autosave_with_zero_minutes_only_when_asked)
{
	AutosaveClock clock;
	uint32_t now = 5;
	CHECK(PlayedUntilDue(clock, now, 0, 7200000) == -1);
	clock.Ask();
	CHECK(clock.Tick(now, 0) && clock.Tick(now, 0));
	clock.Done();
	CHECK(!clock.Tick(now, 0));
	clock.Ask();
	clock.Start(); // another game
	CHECK(!clock.Tick(now, 0));
}

HOST_TEST(autosave_counts_only_what_is_played)
{
	AutosaveClock clock;
	uint32_t now = 0;
	CHECK(PlayedUntilDue(clock, now, 1, 30000) == -1);
	clock.Pause();
	now += 3600000;
	CHECK(!clock.Tick(now, 1)); // an hour of pause
	now += 3600000;
	CHECK(!clock.Tick(now, 1)); // an hour in the background counts as one second
	const int rest = PlayedUntilDue(clock, now, 1, 60000);
	CHECK(rest > 28000 && rest < 30000);
	clock.Ask();
	clock.Done(); // a save for a new level: the minutes begin anew
	CHECK(PlayedUntilDue(clock, now, 1, 61000) == 60000);
}
