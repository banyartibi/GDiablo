/**
 * @file diablo_end.hpp
 *
 * What comes after Diablo's death in a single player game (plan item 153; owner, 2026-12-29). In 1996 the films began seven
 * seconds later and the game was over: what he dropped stayed there and the victory was not saved. Here his last seconds are
 * the same, but then he is gone, what he leaves behind lies there, the hero goes on, and a red portal opens. The films begin
 * when the hero steps into it, and his game is saved before them. With several players all is as it was.
 */
#pragma once

#include <vector>

#include "engine/point.hpp"
#include "items.h"

namespace devilution {

struct Player;

/** @brief Diablo has just died: his victory goes into the hero's file at once, and nothing hurts him while he stands and watches. */
void DiabloHasFallen();

/** @brief His last seconds are over and his body is gone: what he leaves behind, and the red portal. */
void EndDiabloScene(Point position);

/** @brief Every tick: puts the red portal back where it was left, and sees when the hero steps into it. */
void CheckRedPortal();

/** @brief What he leaves behind: the hero's own five things, by the difficulty, then elixirs and gold. */
std::vector<Item> EndLootFor(const Player &player, int difficulty);

} // namespace devilution
