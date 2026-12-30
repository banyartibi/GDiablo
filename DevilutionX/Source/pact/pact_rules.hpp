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

/** What a spell costs; at least one point. The prices of Blood Arrow, Drain Life and Doom Serpents grow with the spell's level, those of Trade Places and Demonic Fury fall. */
int LifeCost(PactSpell spell, int fullMaxLife, int spellLevel = 1);

/** One point is always left to him: no spell kills him. */
bool CanPay(int life, int cost);

/**
 * What his blows give back to him, three times as much with a flail and more still in the fury, what Blood Arrow and Doom Serpents, which he pays with life, and what the hits of his
 * demons, more in their fury. A common spell gives nothing. The share of Blood Arrow and of Drain Life falls with the
 * spell's level as its damage grows, so what comes back stays about the same.
 */
int StolenByHero(int damage, bool flail = false, bool furious = false);
int StolenByBloodArrow(int damage, int spellLevel);
int StolenBySerpent(int damage);
int StolenByDemon(int damage, bool furious);
int DrainedByHero(int damage, int spellLevel);

/** The most that a single cast gives him: half of the life his demons leave him (owner, 2026-12-28). */
int MostFromOneCast(int maxLife);

/** Least and most damage of a Blood Arrow, in whole points. */
std::pair<int, int> BloodArrowDamage(int vitality, int heroLevel, int spellLevel);

/** Least and most damage of Drain Life, in whole points: 60% of a Flash at spell level 1, all of it from 16 on. */
std::pair<int, int> DrainLifeDamage(int vitality, int heroLevel, int spellLevel);

/** Damage of a Blood Star in whole points, as the 1996 rules have it; what they take is Magic, for him Vitality. */
int BloodStarDamage(int attribute, int spellLevel);

/** How long Demonic Fury lasts, in ticks of the game, and what it makes of a blow. Both grow with the spell's level, and its price falls. */
int FuryTicks(int spellLevel);
int FuriousDamage(int damage, int spellLevel);

/**
 * What gets through to an enemy that resists the magic, or is immune to it, of the spells he pays with life and of his demons' missiles:
 * half, and a quarter (owner, 2026-12-30). Of a common spell it is a quarter, and nothing.
 */
int ThroughResistance(int damage, bool immune);

/** Blood Ritual: what it takes from an enemy with so much life left (half of it from one immune to magic), how many cells from the demon, and what of the demon's own life is his. */
int RitualDamage(int enemyLife, bool immune = false);
int RitualReach(int spellLevel);
int RitualLife(int demonLife);

/**
 * Doom Serpents go out in a full circle as the bolts of Nova do: how many (the card says the levels too, SpellCard()), least and
 * most damage of each in whole points, and of all that strike one who stands beside him, which is what the card of Nova says too.
 */
int SerpentCount(int spellLevel);
std::pair<int, int> SerpentDamage(int vitality, int heroLevel, int spellLevel);
std::pair<int, int> SerpentCardDamage(int vitality, int heroLevel, int spellLevel);

/** How many demons he can have bound at once; the card of Bind says the levels too (SpellCard()). */
int BindLimit(int heroLevel);

/**
 * At this life or below a demon is weak enough to be bound: a third of its own, half of it with a flail in his hands, or a quarter
 * of his Vitality if that is more.
 */
int WeakLife(int monsterMaxLife, int vitality, bool flail = false);

/** What his Vitality adds to a blow with a flail, in whole points: as much as to one of the Barbarian's (owner, 2026-12-29, item 152). */
int FlailDamage(int heroLevel, int vitality);

/** Of the damage of a blow with a flail, what the two cells beside the enemy get. */
int BesideWithFlail(int damage);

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

/** What his Vitality adds to the chance to hit of his blows (item 152), of Blood Arrow, Doom Serpents and Blood Star, in percent points. */
int VitalityToHit(int vitality);

} // namespace devilution
