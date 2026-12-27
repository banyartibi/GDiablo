// pact/pact_rules.hpp (plan item 105): the Warlock's numbers.
#include "host_test.hpp"

#include <utility>

#include "pact/pact_rules.hpp"

using namespace devilution;

HOST_TEST(pact_half_of_the_vitality_helps_with_weapons)
{
	CHECK(WeaponNeedBonus(35) == 17);
	CHECK(WeaponNeedBonus(200) == 100);
	CHECK(WeaponNeedBonus(0) == 0);
}

HOST_TEST(pact_half_of_the_vitality_helps_his_two_missiles_to_hit)
{
	CHECK(SpellHitBonus(35) == 17);
	CHECK(SpellHitBonus(200) == 100);
	CHECK(SpellHitBonus(0) == 0);
}

HOST_TEST(pact_books_by_the_level_and_the_seed)
{
	for (const auto &[level, kinds] : { std::pair { 0, 0 }, { 1, 0 }, { 2, 1 }, { 4, 2 }, { 7, 3 }, { 8, 4 }, { 12, 4 }, { 13, 5 }, { 24, 5 } }) {
		int his = 0;
		int seen[PactBookCount] {};
		for (uint32_t seed = 1; seed <= 3000; seed++) {
			const int book = PactBookInstead(seed, level);
			CHECK(book == PactBookInstead(seed, level));
			CHECK(book >= -1 && book < kinds);
			const int sold = PactBookFor(seed, level);
			CHECK(kinds == 0 ? sold == -1 : sold >= 0 && sold < kinds);
			if (book < 0)
				continue;
			his++;
			seen[book]++;
		}
		if (kinds == 0) {
			CHECK(his == 0);
			continue;
		}
		CHECK(his > 900 && his < 1100); // one in three
		for (int book = 0; book < kinds; book++)
			CHECK(seen[book] > his / kinds * 3 / 4); // none of them rare
	}
}

HOST_TEST(pact_life_that_demons_hold)
{
	CHECK(HeldLife(100 * 64, false, 0) == 0);
	CHECK(HeldLife(100 * 64, true, 0) == 20 * 64); // owner, 2026-12-27: 20% and 10%, before that 10% and 15%
	CHECK(HeldLife(100 * 64, true, 1) == 30 * 64);
	CHECK(HeldLife(100 * 64, true, 3) == 50 * 64);
	CHECK(BindLimit(1) == 1 && BindLimit(14) == 1 && BindLimit(15) == 2 && BindLimit(29) == 2 && BindLimit(30) == 3 && BindLimit(50) == 3); // owner, 2026-12-27
	CHECK(DemonStage(1) == 0 && DemonStage(14) == 0 && DemonStage(15) == 1 && DemonStage(29) == 1 && DemonStage(30) == 2);
}

HOST_TEST(pact_spells_cost_a_share_of_the_life)
{
	const std::pair<PactSpell, int> percent[] { { PactSpell::BloodArrow, 2 }, { PactSpell::DrainLife, 3 }, { PactSpell::DemonicFury, 8 },
		{ PactSpell::TradePlaces, 5 }, { PactSpell::BloodRitual, 3 }, { PactSpell::CallDemon, 10 } };
	for (const auto &[spell, cost] : percent)
		CHECK(LifeCost(spell, 100 * 64) == cost * 64);
	CHECK(LifeCost(PactSpell::BloodArrow, 10 * 64) == 64);    // never less than one point
	CHECK(!CanPay(5 * 64, 5 * 64) && CanPay(6 * 64, 5 * 64)); // one point is always left
	CHECK(!CanPay(6 * 64 - 1, 5 * 64));
}

HOST_TEST(pact_life_that_is_stolen)
{
	CHECK(StolenByHero(100 * 64) == 5 * 64 && StolenByDemon(100 * 64, false) == 10 * 64);
	CHECK(StolenByBloodArrow(100 * 64) == 15 * 64 && StolenByDemon(100 * 64, true) == 15 * 64); // owner, 2026-12-27
	CHECK(StolenByHero(0) == 0 && StolenByHero(-64) == 0 && StolenByDemon(-64, false) == 0 && StolenByDemon(-64, true) == 0 && StolenByBloodArrow(-64) == 0 && StolenBySerpent(-64, 1) == 0);
}

HOST_TEST(pact_a_weak_demon)
{
	CHECK(WeakLife(90 * 64, 35) == 30 * 64); // a third of its life
	CHECK(WeakLife(5 * 64, 35) == 8 * 64);   // or a quarter of his Vitality
}

HOST_TEST(pact_blood_arrow_grows)
{
	CHECK(BloodArrowDamage(35, 1, 1) == std::make_pair(6, 11)); // Vitality, hero level, spell level
	CHECK(BloodArrowDamage(120, 30, 6) == std::make_pair(37, 42));
	CHECK(BloodArrowDamage(35, 1, 2).first > BloodArrowDamage(35, 1, 1).first);
}

HOST_TEST(pact_his_own_demon_grows_with_him)
{
	const DemonNumbers first = OwnDemon(1);
	CHECK(first.life == 20 * 64 && first.armour == 6 && first.toHit == 51 && first.leastDamage == 2 && first.mostDamage == 6);
	for (int level = 2; level <= 50; level++) {
		const DemonNumbers before = OwnDemon(level - 1);
		const DemonNumbers now = OwnDemon(level);
		CHECK(now.life > before.life && now.armour > before.armour && now.toHit >= before.toHit);
		CHECK(now.leastDamage >= before.leastDamage && now.mostDamage > before.mostDamage && now.leastDamage < now.mostDamage);
	}
	CHECK(OwnDemon(50).toHit == 95 && OwnDemon(50).mostDamage < 100);
	CHECK(ChanceToHitDemon(100, 35) == 65 && ChanceToHitDemon(15, 6) == 10); // its armour counts, but something always gets through
}

HOST_TEST(pact_drain_life_grows)
{
	CHECK(DrainLifeDamage(35, 1, 1) == std::make_pair(6, 10)); // Vitality, hero level, spell level
	CHECK(DrainLifeDamage(120, 30, 6) == std::make_pair(40, 44));
	CHECK(DrainLifeDamage(35, 1, 2).first > DrainLifeDamage(35, 1, 1).first);
	CHECK(DrainedByHero(9 * 64) == 9 * 32 && DrainedByHero(1) == 0 && DrainedByHero(-64) == 0);
}

HOST_TEST(pact_demonic_fury)
{
	CHECK(FuryTicks(1) == 11 * 20 && FuryTicks(5) == 15 * 20); // 20 ticks are a second
	CHECK(FuriousDamage(10 * 64) == 15 * 64);
}

HOST_TEST(pact_blood_ritual)
{
	CHECK(RitualDamage(40 * 64, 8, 1) == (20 + 8 + 4) * 64); // life of the demon, hero level, spell level
	CHECK(RitualLife(40 * 64) == 10 * 64 && RitualLife(3) == 0);
}

HOST_TEST(pact_doom_serpents)
{
	// from which spell level, how many, their price and what they give back in percent (owner, 2026-12-28)
	constexpr int Steps[][4] = { { 1, 1, 4, 20 }, { 3, 2, 7, 18 }, { 7, 3, 9, 15 }, { 15, 4, 10, 12 }, { 20, 5, 11, 10 } };
	for (int level = 0; level <= 25; level++) {
		const int *step = Steps[0];
		for (const auto &next : Steps) {
			if (level >= next[0])
				step = next;
		}
		CHECK(SerpentCount(level) == step[1]);
		CHECK(LifeCost(PactSpell::DoomSerpents, 100 * 64, level) == step[2] * 64);
		CHECK(StolenBySerpent(100 * 64, level) == step[3] * 64);
	}
	CHECK(SerpentDamage(80, 13, 1) == std::make_pair(25, 35)); // Vitality, hero level, spell level
}

/** What all of them give back for the life they cost follows Blood Arrow: a loss at first, about even at the highest level. */
HOST_TEST(pact_doom_serpents_pay_like_blood_arrow)
{
	constexpr int Heroes[][3] = { { 22, 120, 330 }, { 30, 160, 438 }, { 40, 200, 558 }, { 50, 200, 598 } }; // level, Vitality, life
	for (const auto &[heroLevel, vitality, life] : Heroes) {
		for (int level = 1; level <= 20; level++) {
			const auto [arrowLeast, arrowMost] = BloodArrowDamage(vitality, heroLevel, level);
			const auto [least, most] = SerpentDamage(vitality, heroLevel, level);
			const double arrow = StolenByBloodArrow((arrowLeast + arrowMost) * 32) / static_cast<double>(LifeCost(PactSpell::BloodArrow, life * 64));
			const double serpents = SerpentCount(level) * StolenBySerpent((least + most) * 32, level) / static_cast<double>(LifeCost(PactSpell::DoomSerpents, life * 64, level));
			CHECK(serpents > arrow - 0.1 && serpents < arrow + 0.12);
		}
	}
}
