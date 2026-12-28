/**
 * @file pact/pact_weapons.hpp
 *
 * What a Warlock may hold (plan item 105): staves and two-handed unique swords, axes and mauls, no bow, no shield. Half of
 * his Vitality counts towards what a weapon needs. The other classes hold everything, by the engine's old rule.
 */
#pragma once

namespace devilution {

struct Item;
struct Player;

/** False for a weapon or shield that this hero never holds, whatever his attributes are. */
bool MayHold(const Player &player, const Item &item);

/** A book of Blood Star asks a Warlock for as much Vitality as it asks others for Magic (owner, 2026-12-28). */
bool NeedsVitality(const Player &player, const Item &item);

/** Whether these attributes are enough for the item in this hero's hands. */
bool MeetsNeeds(const Player &player, const Item &item, int strength, int magic, int dexterity, int vitality);

} // namespace devilution
