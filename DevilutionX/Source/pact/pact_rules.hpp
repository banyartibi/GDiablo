/**
 * @file pact/pact_rules.hpp
 *
 * The Warlock's numbers and arithmetic (plan item 105). All of them stand here; nothing of the engine does.
 */
#pragma once

#include <cstdint>
#include <utility>

namespace devilution {

// Life is in the engine's 1/64 points everywhere here.

/** What he pays for with life. */
enum class PactSpell {
	BloodArrow,
	DrainLife,
	DemonicFury,
	TradePlaces,
	BloodRitual,
	DoomSerpents,
	CallDemon, // his own demon back from the dead
};

/** The part of his full life that his demons hold while they live. */
int HeldLife(int fullMaxLife, bool ownDemon, int boundCount);

/** What a spell costs; at least one point. Only the price of Doom Serpents grows with the spell's level. */
int LifeCost(PactSpell spell, int fullMaxLife, int spellLevel = 1);

/** One point is always left to him: no spell kills him. */
bool CanPay(int life, int cost);

/** What his blows and common spells give back to him, what Blood Arrow and Doom Serpents, which he pays with life, and what the hits of his demons, more in their fury. */
int StolenByHero(int damage);
int StolenByBloodArrow(int damage);
int StolenBySerpent(int damage, int spellLevel);
int StolenByDemon(int damage, bool furious);

/** Least and most damage of a Blood Arrow, in whole points. */
std::pair<int, int> BloodArrowDamage(int vitality, int heroLevel, int spellLevel);

/** Least and most damage of Drain Life, in whole points; and what of the damage really done is his. */
std::pair<int, int> DrainLifeDamage(int vitality, int heroLevel, int spellLevel);
int DrainedByHero(int damage);

/** How long Demonic Fury lasts, in ticks of the game, and what it makes of a blow. */
int FuryTicks(int spellLevel);
int FuriousDamage(int damage);

/** Blood Ritual: what the end of a demon with so much life does to those around it, and what of it is his. */
int RitualDamage(int demonLife, int heroLevel, int spellLevel);
int RitualLife(int demonLife);

/** Doom Serpents: how many (the card says the levels too, SpellCard()), and least and most damage of each, in whole points. */
int SerpentCount(int spellLevel);
std::pair<int, int> SerpentDamage(int vitality, int heroLevel, int spellLevel);

/** How many demons he can have bound at once; the card of Bind says the levels too (SpellCard()). */
int BindLimit(int heroLevel);

/** At this life or below a demon is weak enough to be bound: a third of its own, or a quarter of his Vitality if that is more. */
int WeakLife(int monsterMaxLife, int vitality);

/** What his own demon is worth beside a hero of this level: a little more than the common monster he meets then. */
struct DemonNumbers {
	int life; // 1/64 points, as everywhere here
	int armour;
	int toHit;
	int leastDamage; // whole points
	int mostDamage;
};
DemonNumbers OwnDemon(int heroLevel);

/** Its armour takes from the chance to hit it; one blow in ten always gets through. */
int ChanceToHitDemon(int chance, int armour);

/** Which of its three shapes his own demon has. */
int DemonStage(int heroLevel);

/** His five books in the order of the levels they are found from. */
constexpr int PactBookCount = 5;

/** Which of his books a seed gives at this level, 0 to 4; -1: none is found so high up. */
int PactBookFor(uint32_t seed, int level);

/** The same, for a common book with this seed: it is one of his one time in three, else -1. */
int PactBookInstead(uint32_t seed, int level);

/** What his Vitality adds to his Strength, Magic and Dexterity when a weapon asks for them. */
int WeaponNeedBonus(int vitality);

/** What his Vitality adds to the chance to hit of Blood Arrow and Doom Serpents, in percent points. */
int SpellHitBonus(int vitality);

} // namespace devilution
