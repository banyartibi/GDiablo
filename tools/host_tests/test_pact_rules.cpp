// pact/pact_rules.hpp (plan item 105): the Warlock's numbers.
#include "host_test.hpp"

#include <algorithm>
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
	CHECK(VitalityToHit(35) == 17);
	CHECK(VitalityToHit(200) == 100);
	CHECK(VitalityToHit(0) == 0);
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
	CHECK(LifeCost(PactSpell::BloodArrow, 1000 * 64, 10) == 22 * 64 && LifeCost(PactSpell::BloodArrow, 1000 * 64, 20) == 30 * 64); // 2.2 and 3%
	CHECK(LifeCost(PactSpell::DrainLife, 1000 * 64, 6) == 35 * 64 && LifeCost(PactSpell::DrainLife, 1000 * 64, 20) == 50 * 64);
	CHECK(LifeCost(PactSpell::BloodArrow, 10 * 64) == 64);    // never less than one point
	CHECK(!CanPay(5 * 64, 5 * 64) && CanPay(6 * 64, 5 * 64)); // one point is always left
	CHECK(!CanPay(6 * 64 - 1, 5 * 64));
}

HOST_TEST(pact_life_that_is_stolen)
{
	CHECK(StolenByHero(100 * 64) == 5 * 64 && StolenByDemon(100 * 64, false) == 10 * 64);
	CHECK(StolenByDemon(100 * 64, true) == 15 * 64 && StolenBySerpent(100 * 64) == 10 * 64); // owner, 2026-12-27 and 28
	// Blood Arrow and Drain Life: the more they do the smaller his share, 15 to 5.4 and 20 to 8 percent at spell level 20
	CHECK(StolenByBloodArrow(1000 * 64, 1) == 150 * 64 && StolenByBloodArrow(1000 * 64, 6) == 120 * 64 && StolenByBloodArrow(1000 * 64, 20) == 54 * 64);
	CHECK(DrainedByHero(1000 * 64, 1) == 200 * 64 && DrainedByHero(1000 * 64, 6) == 180 * 64 && DrainedByHero(1000 * 64, 20) == 80 * 64);
	CHECK(StolenByBloodArrow(100 * 64, 0) == 15 * 64 && StolenByBloodArrow(100 * 64, 99) == StolenByBloodArrow(100 * 64, 20));
	CHECK(DrainedByHero(100 * 64, 0) == 20 * 64 && DrainedByHero(100 * 64, 99) == DrainedByHero(100 * 64, 20));
	// with a flail in his hands, and in the fury (owner, 2026-12-29, item 152)
	CHECK(StolenByHero(100 * 64, true) == 15 * 64 && StolenByHero(100 * 64, true, true) == 20 * 64 && StolenByHero(100 * 64, false, true) == 5 * 64);
	CHECK(StolenByHero(-64) == 0 && StolenByDemon(-64, true) == 0 && StolenByBloodArrow(-64, 1) == 0 && StolenBySerpent(-64) == 0 && DrainedByHero(-64, 1) == 0);
	CHECK(MostFromOneCast(259 * 64) == 259 * 32); // half of what his demons leave him
}

HOST_TEST(pact_a_weak_demon)
{
	CHECK(WeakLife(90 * 64, 35) == 30 * 64); // a third of its life
	CHECK(WeakLife(5 * 64, 35) == 8 * 64);   // or a quarter of his Vitality
	CHECK(WeakLife(90 * 64, 35, true) == 45 * 64 && WeakLife(5 * 64, 35, true) == 8 * 64); // with a flail in his hands half of it
}

HOST_TEST(pact_vitality_in_a_blow_with_the_flail)
{
	CHECK(BesideWithFlail(100) == 50 && BesideWithFlail(64 + 1) == 32); // what stands beside the enemy gets
	CHECK(FlailDamage(1, 35) == 0 && FlailDamage(30, 100) == 30 && FlailDamage(50, 140) == 70 && FlailDamage(50, 200) == 100);
}

HOST_TEST(pact_blood_arrow_grows)
{
	CHECK(BloodArrowDamage(35, 1, 1) == std::make_pair(5, 10)); // Vitality, hero level, spell level
	CHECK(BloodArrowDamage(140, 50, 16) == std::make_pair(222, 458)); // about half a Flash of the same level, 463 to 926
	for (int level = 2; level <= 20; level++)
		CHECK(BloodArrowDamage(140, 50, level).first > BloodArrowDamage(140, 50, level - 1).first);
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
	CHECK(DrainLifeDamage(35, 1, 1) == std::make_pair(2, 3)); // Vitality, hero level, spell level: 60% of a Flash
	CHECK(DrainLifeDamage(140, 50, 1) == std::make_pair(58, 109));
	CHECK(DrainLifeDamage(140, 50, 8) == std::make_pair(153, 296)); // 78% of 197 and 380
	CHECK(DrainLifeDamage(140, 50, 16) == std::make_pair(477, 940)); // a Flash
}

/** Each spell level gives more life than the last, after the price too (owner, 2026-12-30), and none makes him immortal. */
HOST_TEST(pact_what_a_cast_brings)
{
	constexpr int Heroes[][3] = { { 15, 80, 208 }, { 20, 110, 278 }, { 32, 150, 382 }, { 50, 140, 398 }, { 50, 200, 518 } }; // level, Vitality, life
	for (const auto &[heroLevel, vitality, life] : Heroes) {
		int arrowBefore = 0;
		int arrowLeftBefore = -life * 64;
		int drainBefore = 0;
		int drainLeftBefore = -life * 64;
		for (int level = 1; level <= 20; level++) {
			const auto [arrowLeast, arrowMost] = BloodArrowDamage(vitality, heroLevel, level);
			const int arrow = StolenByBloodArrow((arrowLeast + arrowMost) * 32, level);
			const int arrowLeft = arrow - LifeCost(PactSpell::BloodArrow, life * 64, level);
			const auto [drainLeast, drainMost] = DrainLifeDamage(vitality, heroLevel, level);
			const int drain = DrainedByHero((drainLeast + drainMost) * 32, level);
			const int drainLeft = drain - LifeCost(PactSpell::DrainLife, life * 64, level);
			CHECK(arrow > arrowBefore && arrowLeft > arrowLeftBefore);
			CHECK(drain > drainBefore && drainLeft > drainLeftBefore);
			CHECK(arrowLeft < life * 64 / 20 && drainLeft < life * 64 / 5);
			arrowBefore = arrow;
			arrowLeftBefore = arrowLeft;
			drainBefore = drain;
			drainLeftBefore = drainLeft;
		}
	}
}

HOST_TEST(pact_demonic_fury)
{
	CHECK(FuryTicks(1) == 11 * 20 && FuryTicks(5) == 15 * 20); // 20 ticks are a second
	CHECK(FuriousDamage(1000 * 64, 1) == 1330 * 64 && FuriousDamage(1000 * 64, 11) == 1500 * 64 && FuriousDamage(1000 * 64, 20) == 1660 * 64);
	CHECK(LifeCost(PactSpell::DemonicFury, 1000 * 64, 1) == 80 * 64 && LifeCost(PactSpell::DemonicFury, 1000 * 64, 20) == 42 * 64);
	for (int level = 2; level <= 20; level++) { // longer, stronger and cheaper with every level (owner, 2026-12-30)
		CHECK(FuryTicks(level) > FuryTicks(level - 1));
		CHECK(FuriousDamage(1000 * 64, level) > FuriousDamage(1000 * 64, level - 1));
		CHECK(LifeCost(PactSpell::DemonicFury, 1000 * 64, level) < LifeCost(PactSpell::DemonicFury, 1000 * 64, level - 1));
	}
	CHECK(FuriousDamage(1000, 0) == FuriousDamage(1000, 1) && FuriousDamage(1000, 99) == FuriousDamage(1000, 20));
}

HOST_TEST(pact_blood_ritual)
{
	CHECK(RitualDamage(300 * 64) == 100 * 64 && RitualDamage(0) == 0); // of each enemy its third, as Bone Spirit
	CHECK(RitualDamage(300 * 64, true) == 50 * 64); // half of that from one immune to magic (owner, 2026-12-30)
	CHECK(ThroughResistance(100 * 64, false) == 50 * 64 && ThroughResistance(100 * 64, true) == 25 * 64);
	CHECK(RitualReach(1) == 2 && RitualReach(6) == 2 && RitualReach(7) == 3 && RitualReach(14) == 3 && RitualReach(15) == 4 && RitualReach(30) == 4);
	CHECK(RitualLife(40 * 64) == 10 * 64 && RitualLife(3) == 0);
}

HOST_TEST(pact_doom_serpents)
{
	// a full circle has eight ways; from which spell level, how many and their price in percent (owner, 2026-12-28)
	constexpr int Steps[][3] = { { 1, 8, 4 }, { 4, 16, 6 }, { 8, 24, 8 }, { 12, 32, 10 } };
	for (int level = 0; level <= 25; level++) {
		const int *step = Steps[0];
		for (const auto &next : Steps) {
			if (level >= next[0])
				step = next;
		}
		CHECK(SerpentCount(level) == step[1]);
		CHECK(LifeCost(PactSpell::DoomSerpents, 100 * 64, level) == step[2] * 64);
	}
	CHECK(SerpentDamage(140, 50, 16) == std::make_pair(203, 298)); // each; Vitality, hero level, spell level
	// what the card says, as Nova's does: those that strike one who stands beside him. Nova there: 810 to 1225
	CHECK(SerpentCardDamage(140, 50, 16) == std::make_pair(902, 1324));
	CHECK(SerpentCardDamage(70, 8, 1).first >= SerpentDamage(70, 8, 1).first);
	// Books end at spell level 15: from 12 on he is a little above Nova without any item (owner, 2026-12-28), from 8 on close to it.
	constexpr int Heroes[][2] = { { 22, 149 }, { 32, 150 }, { 50, 140 }, { 50, 200 } }; // level, Vitality
	for (const auto &[heroLevel, vitality] : Heroes) {
		for (int level = 8; level <= 20; level++) {
			const auto up = [level](int base) { for (int i = 0; i < level; i++) base += base / 8; return base * 5; };
			const auto [least, most] = SerpentCardDamage(vitality, heroLevel, level);
			const double ratio = static_cast<double>(least + most) / (up((heroLevel + 5) / 2) + up((heroLevel + 30) / 2));
			CHECK(level >= 12 ? ratio > 1.05 && ratio < 1.35 : ratio > 0.8 && ratio < 1.2);
		}
	}
}

/** The one thing its level changes (owner, 2026-12-28). */
HOST_TEST(pact_trade_places_gets_cheaper)
{
	constexpr int Steps[][2] = { { 1, 5 }, { 4, 4 }, { 8, 3 }, { 12, 2 } }; // from which spell level, percent
	for (int level = 0; level <= 25; level++) {
		int percent = Steps[0][1];
		for (const auto &next : Steps) {
			if (level >= next[0])
				percent = next[1];
		}
		CHECK(LifeCost(PactSpell::TradePlaces, 100 * 64, level) == percent * 64);
	}
}

HOST_TEST(pact_blood_star)
{
	CHECK(BloodStarDamage(140, 16) == 70 + 48 - 17); // as the others' with Magic
}
