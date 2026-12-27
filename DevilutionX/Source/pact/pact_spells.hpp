/**
 * @file pact/pact_spells.hpp
 *
 * The Warlock's skill and spells (plan item 105). They are paid with life, never with mana.
 */
#pragma once

#include <cstdint>
#include <string>

#include "engine/point.hpp"
#include "spelldat.h"

namespace devilution {

struct AddMissileParameter;
struct Missile;
struct Monster;
struct Item;
struct Player;

/** Which spell of his a missile belongs to, for the picture: the core has one burst of blood for them all. */
enum class PactLook : uint8_t {
	None,
	Arrow,
	Struck, // where an arrow or a serpent ends
	Drained,
	Raged,
	Traded,
	Ritual,
};
PactLook LookOf(const Missile &missile);

/** His skill and his six spells. */
bool IsPactSpell(SpellID spell);

/** What a cast costs him now, in 1/64 points of life; 0 for what is not paid with life. */
int LifeCostOf(const Player &player, SpellID spell);

/** The same as the HUD shows life: whole points, rounded up. */
int LifePriceOf(const Player &player, SpellID spell);

/** False for a Warlock's Golem: its place belongs to his own demon. From book, scroll and staff alike. */
bool MayCast(const Player &player, SpellID spell);

/** Why this hero cannot hold or use the item, in his language; empty if nothing forbids it. */
std::string WhyNot(const Player &player, const Item &item);

/** What a Warlock's skill or spell does and what of its damage comes back to him as life; empty for other heroes and for spells that do neither. */
std::string SpellCard(const Player &player, SpellID spell);

/** He knows Blood Arrow from the start, and always. */
void KnowFirstSpell(Player &player);

/** What of the damage of a missile of his comes back to him as life. */
int StolenByMissile(const Player &player, MissileID missile, int damage);

/** A pact spell hurts what is immune or resistant to magic too, but only half as much. */
bool PiercesImmunity(MissileID missile);

/** The hero's chance to hit with a missile that is no arrow, before the monster's level and the distance: a pact spell of the Warlock counts his Vitality too. */
int SpellToHit(const Player &player, MissileID missile);

void AddBind(Missile &missile, AddMissileParameter &parameter);
void AddBloodArrow(Missile &missile, AddMissileParameter &parameter);

/** Hurts the enemy nearest to the aimed cell at once; what is his of it comes with ProcessGainedLife(). */
void AddDrainLife(Missile &missile, AddMissileParameter &parameter);
/** The bound demon nearest to the aimed cell dies and hurts who stands around it; a part of its life is his, as above. */
void AddBloodRitual(Missile &missile, AddMissileParameter &parameter);
/** The life a spell has brought him, a tick after it: when the spell is paid. */
void ProcessGainedLife(Missile &missile);
void AddDemonicFury(Missile &missile, AddMissileParameter &parameter);
void AddTradePlaces(Missile &missile, AddMissileParameter &parameter);

/** The first of them brings the others. Each has an enemy of its own as long as there are enough. */
void AddDoomSerpents(Missile &missile, AddMissileParameter &parameter);
void TurnSerpent(Missile &serpent, Point towards);
/** The enemy this serpent seeks now: its own, or the nearest it sees when that one is dead. nullptr if there is none. */
Monster *SerpentPrey(Missile &serpent);
/** It has struck, or its time is over. */
void EndSerpent(Missile &serpent);

} // namespace devilution
