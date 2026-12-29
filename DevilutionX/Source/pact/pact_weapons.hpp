/**
 * @file pact/pact_weapons.hpp
 *
 * What a Warlock may hold (plan item 105): staves, flails (item 152) and two-handed unique swords, axes and mauls, no bow, no
 * shield. A flail takes both his hands, though it is a weapon for one (Player::GetItemLocation). Half of
 * his Vitality counts towards what a weapon needs. The other classes hold everything, by the engine's old rule.
 *
 * The flail is his weapon for close combat (owner, 2026-12-29): with it his Vitality adds damage, a blow strikes both cells beside
 * the enemy too, at half the damage, more life comes back, Demonic Fury is on him as well, and a demon can be bound from half its life.
 */
#pragma once

namespace devilution {

struct Item;
struct Player;

/** A flail of any kind: common, magic or the Celestial Star. */
bool IsFlail(const Item &item);

/** A Warlock with a flail in his hands that he can use. */
bool HoldsFlail(const Player &player);

/** Whether Demonic Fury is on him too: his blows are half as fast again and half as hard, as his demons' are. */
bool FuryOnHim(const Player &player);

/** Frames that a blow leaves out on the way to the hit: those his items skip, and what a Warlock is faster. */
int SkippedBySwing(const Player &player, int skippedByItems);

/** False for a weapon or shield that this hero never holds, whatever his attributes are. */
bool MayHold(const Player &player, const Item &item);

/** A book of Blood Star asks a Warlock for as much Vitality as it asks others for Magic (owner, 2026-12-28). */
bool NeedsVitality(const Player &player, const Item &item);

/** Whether these attributes are enough for the item in this hero's hands. */
bool MeetsNeeds(const Player &player, const Item &item, int strength, int magic, int dexterity, int vitality);

} // namespace devilution
