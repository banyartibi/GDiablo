/**
 * @file plrmsg.h
 *
 * Interface of functionality for printing the ingame chat messages.
 */
#pragma once

#include <cstdint>
#include <string>

#include "DiabloUI/ui_flags.hpp"
#include "engine.h"
#include "player.h"
#include "utils/stdcompat/string_view.hpp"

namespace devilution {

/** @brief true when a loading screen starts, false when it ends: its time does not count for the lines on screen. */
void plrmsg_delay(bool delay);
void EventPlrMsg(string_view text, UiFlags style = UiFlags::ColorWhitegold);
void SendPlrMsg(Player &player, string_view text);
/** @brief A new or loaded game: no message is left over from the one before. */
void InitPlrMsg();

} // namespace devilution
