#include "pact/pact_rules.hpp"

#include <algorithm>
#include <iterator>

namespace devilution {

int WeaponNeedBonus(int vitality)
{
	return vitality / 2;
}

int VitalityToHit(int vitality)
{
	return vitality / 2;
}

namespace {

// To be tuned in play (item 105, task 14). Percent.
constexpr int OwnDemonHolds = 20;
constexpr int BoundDemonHolds = 10;
constexpr int HeroSteals = 5;
constexpr int FlailSteals = 15; // instead, with a flail in his hands (owner, 2026-12-29)
constexpr int DemonSteals = 10;
constexpr int FurySteals = 5; // more, while Demonic Fury lasts
constexpr int SerpentSteals = 10;
constexpr int OneCastGives = 50;
constexpr int Costs[] = { 0, 0, 0, 0, 3, 0, 10 }; // in the order of PactSpell; 0: with the spell's level, below

/**
 * What Blood Arrow and Drain Life give back and cost at spell levels 1 to 20, in tenths of a percent: the more they do, the smaller the share.
 * Every level brings more life than the one before, after the price too, for every hero from level 15 on (owner, 2026-12-30). Whole percents
 * cannot do that: damage grows by an eighth a level, and from 10 down a whole percent less is more than that.
 */
constexpr int MostLevels = 20;
constexpr int BloodArrowSteals[MostLevels] = { 150, 144, 138, 132, 126, 120, 117, 109, 105, 98, 94, 88, 84, 78, 74, 70, 66, 62, 58, 54 };
constexpr int BloodArrowCosts[MostLevels] = { 20, 20, 20, 20, 20, 20, 21, 21, 22, 22, 23, 23, 24, 24, 25, 26, 27, 28, 29, 30 };
constexpr int DrainSteals[MostLevels] = { 200, 200, 195, 190, 185, 180, 173, 166, 159, 152, 145, 138, 130, 123, 116, 108, 100, 93, 86, 80 };
constexpr int DrainCosts[MostLevels] = { 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 50 };

/** Percent of a Flash that Drain Life does: 60 at spell level 1, all of it from 16 on. */
constexpr int DrainShare(int spellLevel)
{
	return std::clamp(60 + (spellLevel - 1) * 8 / 3, 60, 100);
}

/** The full circle comes at 12: books end at 15, and it is the circle that puts the serpents above Nova (owner, 2026-12-28). */
struct CircleStep {
	int fromLevel;
	int serpents;
	int serpentCosts;
	int tradeCosts;
};
constexpr CircleStep CircleSteps[] = { { 1, 8, 4, 5 }, { 4, 16, 6, 4 }, { 8, 24, 8, 3 }, { 12, 32, 10, 2 } };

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

template <typename Step, size_t N>
const Step &StepAt(const Step (&steps)[N], int spellLevel)
{
	const Step *at = &steps[0];
	for (const Step &step : steps) {
		if (spellLevel >= step.fromLevel)
			at = &step;
	}
	return *at;
}

int AtLevel(const int (&numbers)[MostLevels], int spellLevel)
{
	return numbers[std::clamp(spellLevel, 1, MostLevels) - 1];
}

int Share(int damage, int percent)
{
	return std::max(damage, 0) * percent / 100;
}

int ShareInTenths(int damage, int tenths)
{
	return std::max(damage, 0) * tenths / 1000;
}

/** An eighth more for each level, as ScaleSpellEffect() has it for the spells of 1996. */
int Scaled(int base, int spellLevel)
{
	for (int i = 0; i < spellLevel; i++)
		base += base / 8;
	return base;
}

/** In tenths of a percent. */
int CostTenths(PactSpell spell, int spellLevel)
{
	switch (spell) {
	case PactSpell::BloodArrow: return AtLevel(BloodArrowCosts, spellLevel);
	case PactSpell::DrainLife: return AtLevel(DrainCosts, spellLevel);
	case PactSpell::DemonicFury: return 80 - 2 * (std::clamp(spellLevel, 1, MostLevels) - 1); // 8% to 4.2% (owner, 2026-12-30)
	case PactSpell::DoomSerpents: return StepAt(CircleSteps, spellLevel).serpentCosts * 10;
	case PactSpell::TradePlaces: return StepAt(CircleSteps, spellLevel).tradeCosts * 10;
	default: return Costs[static_cast<int>(spell)] * 10;
	}
}

} // namespace

int HeldLife(int fullMaxLife, bool ownDemon, int boundCount)
{
	return fullMaxLife * ((ownDemon ? OwnDemonHolds : 0) + boundCount * BoundDemonHolds) / 100;
}

int LifeCost(PactSpell spell, int fullMaxLife, int spellLevel)
{
	return std::max(ShareInTenths(fullMaxLife, CostTenths(spell, spellLevel)), OnePoint);
}

bool CanPay(int life, int cost)
{
	return life - cost >= OnePoint;
}

int StolenByHero(int damage, bool flail, bool furious)
{
	return Share(damage, flail ? FlailSteals + (furious ? FurySteals : 0) : HeroSteals);
}

int StolenByBloodArrow(int damage, int spellLevel)
{
	return ShareInTenths(damage, AtLevel(BloodArrowSteals, spellLevel));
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
	return ShareInTenths(damage, AtLevel(DrainSteals, spellLevel));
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
	return { Share(his + flash, DrainShare(spellLevel)), Share(his + 2 * flash, DrainShare(spellLevel)) };
}

int BloodStarDamage(int attribute, int spellLevel)
{
	return attribute / 2 + 3 * spellLevel - attribute / 8;
}

int FuryTicks(int spellLevel)
{
	return (10 + spellLevel) * TicksInSecond;
}

int FuriousDamage(int damage, int spellLevel)
{
	return damage + Share(damage, 33 + (33 * (std::clamp(spellLevel, 1, MostLevels) - 1) + 9) / 19); // 33% to 66%, in even steps (owner, 2026-12-30)
}

int ThroughResistance(int damage, bool immune)
{
	return damage / (immune ? 4 : 2);
}

int RitualDamage(int enemyLife, bool immune)
{
	return enemyLife / (immune ? 6 : 3);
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
	return StepAt(CircleSteps, spellLevel).serpents;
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

int WeakLife(int monsterMaxLife, int vitality, bool flail)
{
	return std::max(monsterMaxLife / (flail ? 2 : 3), vitality / 4 * OnePoint);
}

int FlailDamage(int heroLevel, int vitality)
{
	return heroLevel * vitality / 100;
}

int BesideWithFlail(int damage)
{
	return damage / 2;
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
