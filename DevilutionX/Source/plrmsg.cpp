/**
 * @file plrmsg.cpp
 *
 * Implementation of functionality for printing the ingame chat messages.
 */
#include "plrmsg.h"

#include <algorithm>
#include <cstdint>
#include <string>
#include <vector>

#include <fmt/format.h>

#include "control.h"
#include "engine/message_queue.hpp"
#include "engine/render/primitive_render.hpp"
#include "engine/render/text_render.hpp"
#include "engine/render_bridge.hpp"
#include "host/time.hpp"
#include "inv.h"
#include "qol/stash.h"
#include "utils/language.h"
#include "utils/utf8.hpp"

namespace devilution {

void plrmsg_delay(bool delay)
{
	static uint32_t delayStart;

	if (delay) {
		delayStart = host::GetTicks();
		return;
	}

	ScopedBridgeStateLock bridgeLock;
	GetMessageCenter().SkipTime(delayStart, host::GetTicks());
}

void EventPlrMsg(string_view text, UiFlags /*style*/)
{
	ScopedBridgeStateLock bridgeLock;
	GetMessageCenter().PushPlayer(text, host::GetTicks());
}

void SendPlrMsg(Player &player, string_view text)
{
	const std::string from = fmt::format(fmt::runtime(_("{:s} (lvl {:d}): ")), player._pName, player._pLevel);
	ScopedBridgeStateLock bridgeLock;
	GetMessageCenter().PushPlayer(from + std::string(text), host::GetTicks());
}

void InitPlrMsg()
{
	ScopedBridgeStateLock bridgeLock;
	GetMessageCenter().StartSession();
}

} // namespace devilution
