/**
 * @file message_queue.hpp
 *
 * The messages of a game: the ones shown in the middle of the screen one after the other (shrines, "Game saved", mana,
 * staff) and the players' lines (game info, stash, chat), with a log of both. Timing only; drawing is not its business.
 *
 * Standard library only, so the host tests can build it. Not thread-safe: hold the bridge state lock.
 */
#pragma once

#include <cstddef>
#include <cstdint>
#include <deque>
#include <string>
#include <string_view>
#include <vector>

namespace devilution {

struct ScreenMessage {
	uint32_t id;
	std::string text;
	uint32_t durationMs;
	uint32_t startedAt; // only of the current message
};

enum class MessageKind : uint8_t {
	Screen,
	Player,
};

struct MessageLogEntry {
	uint32_t id;
	MessageKind kind;
	std::string text;
	uint32_t time;
};

class MessageCenter {
public:
	static constexpr size_t MaxWaiting = 80; // MAX_SEND_STR_LEN, the engine's own limit
	static constexpr size_t MaxLog = 100;

	/** @brief Queues a message; a text that is already waiting (or shown) is not queued again. */
	void PushScreen(std::string_view text, uint32_t durationMs, uint32_t now, bool log = true);
	void PushPlayer(std::string_view text, uint32_t now);

	/** @brief Drops the current message when its time is up and starts the next one. */
	void Update(uint32_t now);
	void CancelCurrent(uint32_t now);
	void ClearScreen();

	/** @brief A new or loaded game: no message, no log, a new session number. Ids go on rising. */
	void StartSession();

	/** @brief A loading screen from one time to another: the players' lines are as old at its end as at its start. */
	void SkipTime(uint32_t from, uint32_t to);

	[[nodiscard]] const ScreenMessage *Current() const;
	[[nodiscard]] uint32_t Session() const;

	/** @brief The log entries with a higher id, oldest first. */
	[[nodiscard]] std::vector<MessageLogEntry> LogAfter(uint32_t id) const;

private:
	void Log(uint32_t id, MessageKind kind, std::string_view text, uint32_t now);

	std::deque<ScreenMessage> waiting_; // the first one is on screen
	std::deque<MessageLogEntry> log_;
	uint32_t lastId_ = 0;
	uint32_t session_ = 1;
};

/** @brief The game's one message centre. */
MessageCenter &GetMessageCenter();

} // namespace devilution
