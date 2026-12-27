// engine/message_queue.cpp: how long the game's messages stay, and the log of a session (plan item 90, stage 2).
#include "host_test.hpp"

#include <string>
#include <vector>

#include "engine/message_queue.hpp"

using namespace devilution;

namespace {

std::string Shown(MessageCenter &center, uint32_t now)
{
	center.Update(now);
	return center.Current() != nullptr ? center.Current()->text : "";
}

std::vector<std::string> LoggedTexts(const MessageCenter &center, uint32_t after = 0)
{
	std::vector<std::string> texts;
	for (const MessageLogEntry &entry : center.LogAfter(after))
		texts.push_back(entry.text);
	return texts;
}

} // namespace

HOST_TEST(message_queue_shows_one_after_the_other)
{
	MessageCenter center;
	center.PushScreen("first", 3500, 1000);
	center.PushScreen("second", 3500, 1000);
	CHECK(Shown(center, 1000) == "first");
	CHECK(Shown(center, 4499) == "first");
	CHECK(Shown(center, 4500) == "second");
	CHECK(Shown(center, 7999) == "second");
	CHECK(Shown(center, 8000) == "");
	CHECK(Shown(center, 9000) == "");
}

HOST_TEST(message_queue_starts_a_message_after_a_pause_with_its_full_time)
{
	MessageCenter center;
	center.PushScreen("old", 1000, 0);
	CHECK(Shown(center, 5000) == "");
	center.PushScreen("new", 1000, 5000);
	CHECK(Shown(center, 5999) == "new");
	CHECK(Shown(center, 6000) == "");
}

HOST_TEST(message_queue_ignores_text_already_waiting)
{
	MessageCenter center;
	center.PushScreen("a", 100, 0);
	center.PushScreen("b", 100, 0);
	center.PushScreen("a", 100, 0);
	center.PushScreen("b", 100, 0);
	CHECK(Shown(center, 100) == "b");
	CHECK(Shown(center, 200) == "");
	CHECK(LoggedTexts(center).size() == 2);
	center.PushScreen("a", 100, 300); // no longer waiting: shown again
	CHECK(Shown(center, 300) == "a");
}

HOST_TEST(message_queue_holds_at_most_80)
{
	MessageCenter center;
	for (int i = 0; i < 100; i++)
		center.PushScreen(std::to_string(i), 10, 0);
	std::string last;
	int shown = 0;
	for (uint32_t now = 0; center.Current() != nullptr; now += 10) {
		last = Shown(center, now);
		shown += last.empty() ? 0 : 1;
	}
	CHECK(shown == 80);
	CHECK(LoggedTexts(center).size() == 80);
}

HOST_TEST(message_queue_cancel_starts_next_with_full_time)
{
	MessageCenter center;
	center.PushScreen("a", 3500, 0);
	center.PushScreen("b", 3500, 0);
	center.CancelCurrent(2000);
	CHECK(Shown(center, 5499) == "b");
	CHECK(Shown(center, 5500) == "");
	center.CancelCurrent(5600); // nothing there: no harm
	center.PushScreen("c", 3500, 6000);
	center.PushScreen("d", 3500, 6000);
	center.ClearScreen();
	CHECK(center.Current() == nullptr);
	CHECK(LoggedTexts(center).size() == 4); // the log keeps what was cancelled
}

HOST_TEST(message_queue_survives_tick_wraparound)
{
	MessageCenter center;
	center.PushScreen("a", 3500, 0xFFFFFF00);
	center.PushScreen("b", 3500, 0xFFFFFF00);
	CHECK(Shown(center, 0xFFFFFFFF) == "a");
	CHECK(Shown(center, 3500 - 0x100 - 1) == "a");
	CHECK(Shown(center, 3500 - 0x100) == "b");
	CHECK(Shown(center, 7000 - 0x100) == "");
}

HOST_TEST(message_log_keeps_last_100_in_order)
{
	MessageCenter center;
	for (int i = 1; i <= 150; i++)
		center.PushPlayer(std::to_string(i), static_cast<uint32_t>(i));
	const std::vector<MessageLogEntry> log = center.LogAfter(0);
	CHECK(log.size() == 100);
	CHECK(log.front().id == 51 && log.front().text == "51" && log.front().time == 51);
	CHECK(log.back().id == 150 && log.back().text == "150");
	for (size_t i = 1; i < log.size(); i++)
		CHECK(log[i].id == log[i - 1].id + 1);
}

HOST_TEST(message_log_after_id_returns_only_newer)
{
	MessageCenter center;
	center.PushScreen("shrine", 3500, 0);
	const uint32_t shrine = center.Current()->id;
	center.PushPlayer("line", 10);
	CHECK(center.LogAfter(0).size() == 2);
	CHECK(center.LogAfter(0)[0].id == shrine && center.LogAfter(0)[0].kind == MessageKind::Screen);
	const std::vector<MessageLogEntry> newer = center.LogAfter(shrine);
	CHECK(newer.size() == 1 && newer[0].text == "line" && newer[0].kind == MessageKind::Player);
	CHECK(center.LogAfter(newer[0].id).empty());
}

HOST_TEST(message_log_skips_unlogged_message)
{
	MessageCenter center;
	center.PushScreen("Saving...", 3500, 0, false);
	CHECK(Shown(center, 0) == "Saving...");
	CHECK(center.LogAfter(0).empty());
	center.ClearScreen();
	center.PushScreen("Game saved", 1000, 5);
	CHECK(LoggedTexts(center) == std::vector<std::string> { "Game saved" });
}

HOST_TEST(message_session_change_empties_all)
{
	MessageCenter center;
	center.PushScreen("a", 3500, 0);
	center.PushPlayer("b", 0);
	const uint32_t last = center.LogAfter(0).back().id;
	const uint32_t session = center.Session();
	center.StartSession();
	CHECK(center.Session() > session);
	CHECK(center.Current() == nullptr);
	CHECK(center.LogAfter(0).empty());
	center.PushScreen("c", 3500, 0);
	CHECK(center.Current()->id > last);
}

HOST_TEST(message_lines_do_not_age_while_loading)
{
	MessageCenter center;
	center.PushPlayer("before", 1000);
	center.PushPlayer("while loading", 5000);
	center.SkipTime(3000, 9000);
	CHECK(center.LogAfter(0)[0].time == 7000);
	CHECK(center.LogAfter(0)[1].time == 9000);
}
