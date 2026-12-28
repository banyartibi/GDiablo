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
constexpr int DemonSteals = 10;
constexpr int FurySteals = 5; // more, while Demonic Fury lasts
constexpr int SerpentSteals = 10;
constexpr int OneCastGives = 50;
constexpr int Costs[] = { 0, 0, 8, 5, 3, 0, 10 }; // in the order of PactSpell; 0: with the spell's level, below

/** The share for spell levels 1 to 20 (owner, 2026-12-28: about 15 to 5 and 30 to 10 up to level 16). Damage grows by an eighth a level. */
constexpr int MostLevels = 20;
constexpr int BloodArrowSteals[MostLevels] = { 15, 14, 13, 12, 11, 11, 10, 9, 9, 8, 8, 7, 7, 6, 6, 5, 5, 5, 4, 4 };
constexpr int DrainSteals[MostLevels] = { 30, 28, 26, 24, 22, 21, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6 };

/** From a spell level on: the prices of the three, and how many serpents. */
struct LevelStep {
	int fromLevel;
	int arrowCosts;
	int drainCosts;
	int serpentCosts;
	int serpents;
};
constexpr LevelStep LevelSteps[] = { { 1, 2, 3, 4, 8 }, { 6, 2, 4, 6, 16 }, { 11, 3, 4, 8, 24 }, { 16, 3, 5, 10, 32 } };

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

const LevelStep &StepAt(int spellLevel)
{
	const LevelStep *at = &LevelSteps[0];
	for (const LevelStep &step : LevelSteps) {
		if (spellLevel >= step.fromLevel)
			at = &step;
	}
	return *at;
}

int ShareAt(const int (&shares)[MostLevels], int spellLevel)
{
	return shares[std::clamp(spellLevel, 1, MostLevels) - 1];
}

int Share(int damage, int percent)
{
	return std::max(damage, 0) * percent / 100;
}

/** An eighth more for each level, as ScaleSpellEffect() has it for the spells of 1996. */
int Scaled(int base, int spellLevel)
{
	for (int i = 0; i < spellLevel; i++)
		base += base / 8;
	return base;
}

int CostPercent(PactSpell spell, int spellLevel)
{
	switch (spell) {
	case PactSpell::BloodArrow: return StepAt(spellLevel).arrowCosts;
	case PactSpell::DrainLife: return StepAt(spellLevel).drainCosts;
	case PactSpell::DoomSerpents: return StepAt(spellLevel).serpentCosts;
	default: return Costs[static_cast<int>(spell)];
	}
}

} // namespace

int HeldLife(int fullMaxLife, bool ownDemon, int boundCount)
{
	return fullMaxLife * ((ownDemon ? OwnDemonHolds : 0) + boundCount * BoundDemonHolds) / 100;
}

int LifeCost(PactSpell spell, int fullMaxLife, int spellLevel)
{
	return std::max(fullMaxLife * CostPercent(spell, spellLevel) / 100, OnePoint);
}

bool CanPay(int life, int cost)
{
	return life - cost >= OnePoint;
}

int StolenByHero(int damage)
{
	return Share(damage, HeroSteals);
}

int StolenByBloodArrow(int damage, int spellLevel)
{
	return Share(damage, ShareAt(BloodArrowSteals, spellLevel));
}

int StolenBySerpent(int damage)
{
	return Share(damage, SerpentSteals);
}

int StolenByDemon(int damage, bool furious)
{
	return Share(damage, DemonSteals + (furious ? FurySteals : 0));
}

int DrainedByHero(int damage, int spellLevel)
{
	return Share(damage, ShareAt(DrainSteals, spellLevel));
}

int MostFromOneCast(int maxLife)
{
	return Share(maxLife, OneCastGives);
}

std::pair<int, int> BloodArrowDamage(int vitality, int heroLevel, int spellLevel)
{
	const int his = vitality / 8;
	return { his + Scaled(2 * heroLevel / 3 + 1, spellLevel), his + Scaled(4 * heroLevel / 3 + 5, spellLevel) };
}

std::pair<int, int> DrainLifeDamage(int vitality, int heroLevel, int spellLevel)
{
	const int his = vitality / 10;
	const int flash = Scaled(heroLevel, spellLevel) * 3 / 2;
	return { his + flash, his + 2 * flash };
}

int BloodStarDamage(int attribute, int spellLevel)
{
	return attribute / 2 + 3 * spellLevel - attribute / 8;
}

int FuryTicks(int spellLevel)
{
	return (10 + spellLevel) * TicksInSecond;
}

int FuriousDamage(int damage)
{
	return damage * 3 / 2;
}

int RitualDamage(int enemyLife)
{
	return enemyLife / 3;
}

int RitualReach(int spellLevel)
{
	return spellLevel >= 15 ? 4 : spellLevel >= 7 ? 3 : 2;
}

int RitualLife(int demonLife)
{
	return demonLife / 4;
}

int SerpentCount(int spellLevel)
{
	return StepAt(spellLevel).serpents;
}

std::pair<int, int> SerpentDamage(int vitality, int heroLevel, int spellLevel)
{
	const auto each = [&](int nova) { return Scaled(nova, spellLevel) * 23 / 20 + vitality / 8; };
	return { each((heroLevel + 5) / 2), each((heroLevel + 30) / 2) };
}

std::pair<int, int> SerpentCardDamage(int vitality, int heroLevel, int spellLevel)
{
	const auto [least, most] = SerpentDamage(vitality, heroLevel, spellLevel);
	const int count = SerpentCount(spellLevel);
	return { least * count * 5 / 36, most * count * 5 / 36 }; // Nova has 36 bolts, and its card counts five of them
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
