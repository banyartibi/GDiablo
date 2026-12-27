/**
 * @file message_queue.cpp
 *
 * Implementation of the queue and the log of a game's messages.
 */
#include "engine/message_queue.hpp"

#include <algorithm>
#include <iterator>

namespace devilution {

void MessageCenter::PushScreen(std::string_view text, uint32_t durationMs, uint32_t now, bool log)
{
	if (waiting_.size() >= MaxWaiting)
		return;
	if (std::any_of(waiting_.begin(), waiting_.end(), [text](const ScreenMessage &message) { return message.text == text; }))
		return;

	lastId_++;
	waiting_.push_back({ lastId_, std::string(text), durationMs, now });
	if (log)
		Log(lastId_, MessageKind::Screen, text, now);
}

void MessageCenter::PushPlayer(std::string_view text, uint32_t now)
{
	lastId_++;
	Log(lastId_, MessageKind::Player, text, now);
}

void MessageCenter::Update(uint32_t now)
{
	if (!waiting_.empty() && now - waiting_.front().startedAt >= waiting_.front().durationMs)
		CancelCurrent(now);
}

void MessageCenter::CancelCurrent(uint32_t now)
{
	if (waiting_.empty())
		return;
	waiting_.pop_front();
	if (!waiting_.empty())
		waiting_.front().startedAt = now;
}

void MessageCenter::ClearScreen()
{
	waiting_.clear();
}

void MessageCenter::StartSession()
{
	waiting_.clear();
	log_.clear();
	session_++;
}

void MessageCenter::SkipTime(uint32_t from, uint32_t to)
{
	for (MessageLogEntry &entry : log_) {
		if (entry.kind != MessageKind::Player)
			continue;
		const int32_t age = static_cast<int32_t>(from - entry.time); // negative: pushed while loading
		entry.time = to - static_cast<uint32_t>(std::max(age, 0));
	}
}

const ScreenMessage *MessageCenter::Current() const
{
	return waiting_.empty() ? nullptr : &waiting_.front();
}

uint32_t MessageCenter::Session() const
{
	return session_;
}

std::vector<MessageLogEntry> MessageCenter::LogAfter(uint32_t id) const
{
	std::vector<MessageLogEntry> newer;
	std::copy_if(log_.begin(), log_.end(), std::back_inserter(newer), [id](const MessageLogEntry &entry) { return entry.id > id; });
	return newer;
}

void MessageCenter::Log(uint32_t id, MessageKind kind, std::string_view text, uint32_t now)
{
	if (log_.size() >= MaxLog)
		log_.pop_front();
	log_.push_back({ id, kind, std::string(text), now });
}

MessageCenter &GetMessageCenter()
{
	static MessageCenter center;
	return center;
}

} // namespace devilution
