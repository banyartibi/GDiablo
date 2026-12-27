/**
 * @file leave_save.h
 *
 * A phone takes the app away (plan item 88, stage 4): the running game is saved, and the player's own last save is kept
 * beside it, in before_leave/, until he saves himself.
 */
#pragma once

#include <cstdint>

namespace devilution {

/**
 * @brief Saves the running game and opens the game menu, so that it stands still. Engine thread only.
 * @return "saved", or why not: "no game", "multiplayer", "loading", "video", "dead", "failed"
 */
const char *SaveOnLeave();

/** @brief Whether the hero's own save from before the last leaving is there and can be put back. */
bool HasLeaveCopy(uint32_t saveNum);

/** @brief Puts it back, in the hero choice. The stash goes back with it. */
bool TakeBackLeaveCopy(uint32_t saveNum);

/** @brief After the player saved himself, or when the hero is gone. */
void ForgetLeaveCopy(uint32_t saveNum);

} // namespace devilution
