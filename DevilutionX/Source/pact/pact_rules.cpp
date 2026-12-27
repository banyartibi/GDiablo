#include "pact/pact_rules.hpp"

#include <algorithm>
#include <iterator>

namespace devilution {

int WeaponNeedBonus(int vitality)
{
	return vitality / 2;
}

int SpellHitBonus(int vitality)
{
	return vitality / 2;
}

namespace {

// To be tuned in play (item 105, task 14). Percent.
constexpr int OwnDemonHolds = 20;
constexpr int BoundDemonHolds = 10;
constexpr int HeroSteals = 5;
constexpr int BloodArrowSteals = 15;
constexpr int DemonSteals = 10;
constexpr int FurySteals = 5; // more, while Demonic Fury lasts
constexpr int Costs[] = { 2, 3, 8, 5, 3, 0, 10 }; // in the order of PactSpell; Doom Serpents below

/**
 * Doom Serpents from a spell level on: how many, their price and what they give back. The more there are the less comes back
 * (owner, 2026-12-28); the prices are chosen so that a cast pays as Blood Arrow does: a loss at first, about even at level 20.
 */
struct SerpentStep {
	int fromLevel;
	int count;
	int costs;
	int steals;
};
constexpr SerpentStep SerpentSteps[] = { { 1, 1, 4, 20 }, { 3, 2, 7, 18 }, { 7, 3, 9, 15 }, { 15, 4, 10, 12 }, { 20, 5, 11, 10 } };

constexpr int PactBookLevels[PactBookCount] = { 2, 4, 7, 8, 13 };
constexpr uint32_t OneBookIn = 3;

constexpr int OnePoint = 64;
constexpr int TicksInSecond = 20;

/** Spreads a seed: the item was rolled with it, so its next numbers are not free of what the item became. */
uint32_t Mixed(uint32_t seed)
{
	seed = (seed ^ seed >> 16) * 0x85EBCA6BU;
	seed = (seed ^ seed >> 13) * 0xC2B2AE35U;
	return seed ^ seed >> 16;
}

const SerpentStep &SerpentsAt(int spellLevel)
{
	const SerpentStep *at = &SerpentSteps[0];
	for (const SerpentStep &step : SerpentSteps) {
		if (spellLevel >= step.fromLevel)
			at = &step;
	}
	return *at;
}

} // namespace

int HeldLife(int fullMaxLife, bool ownDemon, int boundCount)
{
	return fullMaxLife * ((ownDemon ? OwnDemonHolds : 0) + boundCount * BoundDemonHolds) / 100;
}

int LifeCost(PactSpell spell, int fullMaxLife, int spellLevel)
{
	const int percent = spell == PactSpell::DoomSerpents ? SerpentsAt(spellLevel).costs : Costs[static_cast<int>(spell)];
	return std::max(fullMaxLife * percent / 100, OnePoint);
}

bool CanPay(int life, int cost)
{
	return life - cost >= OnePoint;
}

int StolenByHero(int damage)
{
	return std::max(damage, 0) * HeroSteals / 100;
}

int StolenByBloodArrow(int damage)
{
	return std::max(damage, 0) * BloodArrowSteals / 100;
}

int StolenBySerpent(int damage, int spellLevel)
{
	return std::max(damage, 0) * SerpentsAt(spellLevel).steals / 100;
}

int StolenByDemon(int damage, bool furious)
{
	return std::max(damage, 0) * (DemonSteals + (furious ? FurySteals : 0)) / 100;
}

std::pair<int, int> BloodArrowDamage(int vitality, int heroLevel, int spellLevel)
{
	const int least = vitality / 8 + heroLevel / 2 + spellLevel + 1;
	return { least, least + 5 };
}

std::pair<int, int> DrainLifeDamage(int vitality, int heroLevel, int spellLevel)
{
	const int least = vitality / 10 + heroLevel / 2 + 2 * spellLevel + 1;
	return { least, least + 4 };
}

int DrainedByHero(int damage)
{
	return std::max(damage, 0) / 2;
}

int FuryTicks(int spellLevel)
{
	return (10 + spellLevel) * TicksInSecond;
}

int FuriousDamage(int damage)
{
	return damage * 3 / 2;
}

int RitualDamage(int demonLife, int heroLevel, int spellLevel)
{
	return demonLife / 2 + (heroLevel + 4 * spellLevel) * OnePoint;
}

int RitualLife(int demonLife)
{
	return demonLife / 4;
}

int SerpentCount(int spellLevel)
{
	return SerpentsAt(spellLevel).count;
}

std::pair<int, int> SerpentDamage(int vitality, int heroLevel, int spellLevel)
{
	const int least = vitality / 8 + heroLevel + 2 * spellLevel;
	return { least, least + 10 };
}

int BindLimit(int heroLevel)
{
	return heroLevel >= 30 ? 3 : heroLevel >= 15 ? 2 : 1;
}

int WeakLife(int monsterMaxLife, int vitality)
{
	return std::max(monsterMaxLife / 3, vitality / 4 * OnePoint);
}

DemonNumbers OwnDemon(int heroLevel)
{
	const int up = heroLevel - 1;
	return {
		(20 + 6 * up + up * up / 10) * OnePoint,
		5 + heroLevel,
		std::min(50 + heroLevel * 3 / 2, 95),
		2 + up / 2,
		6 + up * 5 / 4,
	};
}

int ChanceToHitDemon(int chance, int armour)
{
	return std::max(chance - armour, 10);
}

int PactBookFor(uint32_t seed, int level)
{
	const auto kinds = static_cast<uint32_t>(std::count_if(std::begin(PactBookLevels), std::end(PactBookLevels), [level](int from) { return from <= level; }));
	return kinds == 0 ? -1 : static_cast<int>(Mixed(seed) / OneBookIn % kinds);
}

int PactBookInstead(uint32_t seed, int level)
{
	return Mixed(seed) % OneBookIn == 0 ? PactBookFor(seed, level) : -1;
}

int DemonStage(int heroLevel)
{
	return heroLevel >= 30 ? 2 : heroLevel >= 15 ? 1 : 0;
}

} // namespace devilution
