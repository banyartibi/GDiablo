#include "pact/pact_spells.hpp"

#include <algorithm>
#include <cstdlib>
#include <optional>
#include <vector>

#include <fmt/format.h>

#include "engine/random.hpp"
#include "error.h"
#include "items.h"
#include "levels/gendung.h"
#include "lighting.h"
#include "missiles.h"
#include "monster.h"
#include "pact/pact_books.hpp"
#include "pact/pact_demons.hpp"
#include "pact/pact_life.hpp"
#include "pact/pact_rules.hpp"
#include "pact/pact_weapons.hpp"
#include "player.h"
#include "spells.h"
#include "utils/language.h"
#include "utils/str_cat.hpp"

namespace devilution {

namespace {

std::optional<PactSpell> PriceTag(SpellID spell)
{
	switch (spell) {
	case SpellID::BloodArrow: return PactSpell::BloodArrow;
	case SpellID::DrainLife: return PactSpell::DrainLife;
	case SpellID::DemonicFury: return PactSpell::DemonicFury;
	case SpellID::TradePlaces: return PactSpell::TradePlaces;
	case SpellID::BloodRitual: return PactSpell::BloodRitual;
	case SpellID::DoomSerpents: return PactSpell::DoomSerpents;
	default: return std::nullopt;
	}
}

constexpr int DrainReach = 8; // cells from the one he aims at

/** An enemy that a spell of his can strike without a throw of the dice. */
bool IsEnemy(const Monster &monster)
{
	return monster.position.tile != GolemHoldingCell && !monster.isPlayerMinion() && monster.isPossibleToHit() && !CanTalkToMonst(monster)
	    && (monster.flags & MFLAG_HIDDEN) == 0
	    && !(monster.ai == MonsterAIID::Gargoyle && (monster.flags & MFLAG_ALLOW_SPECIAL) != 0); // still a statue
}

/** The enemies seen from `eye` that stand at most so many cells from `aim`, the nearest to it first. */
std::vector<Monster *> EnemiesSeen(Point eye, Point aim, int reach)
{
	std::vector<Monster *> enemies;
	for (size_t i = 0; i < ActiveMonsterCount; i++) {
		Monster &monster = Monsters[ActiveMonsters[i]];
		const Point cell = monster.position.tile;
		if (IsEnemy(monster) && cell.WalkingDistance(aim) <= reach && LineClearMissile(eye, cell))
			enemies.push_back(&monster);
	}
	std::stable_sort(enemies.begin(), enemies.end(), [aim](const Monster *a, const Monster *b) {
		return a->position.tile.WalkingDistance(aim) < b->position.tile.WalkingDistance(aim);
	});
	return enemies;
}

/** One of his spells strikes: hurt, dead or awake. */
void Strike(Monster &monster, const Player &player, DamageType type, int damage, bool staggers)
{
	ApplyMonsterDamage(type, monster, damage);
	if (monster.hitPoints >> 6 <= 0) {
		M_StartKill(monster, player);
		return;
	}
	if (staggers) {
		M_StartHit(monster, player, damage);
	} else {
		monster.tag(player);
		PlayEffect(monster, MonsterSound::Hit);
	}
	if (monster.activeForTicks == 0) {
		monster.activeForTicks = UINT8_MAX;
		monster.position.last = player.position.tile;
	}
}

/** A burst of blood on a cell; `missile` lends it its owner. `reach`: as many cells round it are struck, for the picture. */
void Burst(Missile &missile, Point cell, PactLook look, int reach = 0)
{
	missile.position.tile = cell;
	missile.position.start = cell;
	Missile *burst = AddMissile(cell, cell, Direction::South, MissileID::BloodArrowExplosion, missile._micaster, missile._misource, 0, 0, &missile);
	if (burst != nullptr) {
		burst->var2 = static_cast<int>(look);
		burst->_mispllvl = reach;
	}
}

/** The spell does not start and costs nothing. */
void Refuse(Missile &missile, AddMissileParameter &parameter, string_view why)
{
	missile._miDelFlag = true;
	parameter.spellFizzled = true;
	InitDiabloMsg(why);
}

/** Those of his spells that fly and can miss. */
bool IsPactMissile(MissileID missile)
{
	return missile == MissileID::BloodArrow || missile == MissileID::DoomSerpents;
}

} // namespace

PactLook LookOf(const Missile &missile)
{
	if (missile._mitype == MissileID::BloodArrow)
		return PactLook::Arrow;
	if (missile._mitype != MissileID::BloodArrowExplosion)
		return PactLook::None;
	const bool named = missile.var2 > static_cast<int>(PactLook::Struck) && missile.var2 <= static_cast<int>(PactLook::Ritual);
	return named ? static_cast<PactLook>(missile.var2) : PactLook::Struck;
}

int ReachOf(const Missile &missile)
{
	return LookOf(missile) == PactLook::Ritual ? missile._mispllvl : 0;
}

bool IsPactSpell(SpellID spell)
{
	return spell == SpellID::Bind || PriceTag(spell).has_value();
}

bool PaysWithLife(const Player &player, SpellID spell)
{
	return IsPactSpell(spell) || (player._pClass == HeroClass::Warlock && spell == SpellID::BloodStar);
}

int BloodStarAttribute(const Player &player)
{
	return player._pClass == HeroClass::Warlock ? player._pVitality : player._pMagic;
}

int LifeCostOf(const Player &player, SpellID spell)
{
	if (spell == SpellID::BloodStar && PaysWithLife(player, spell))
		return GetManaAmount(player, spell); // as much as it costs others in mana (owner, 2026-12-28)
	const std::optional<PactSpell> tag = PriceTag(spell);
	return tag ? LifeCost(*tag, FullMaxLife(player), player.GetSpellLevel(spell)) : 0;
}

int LifePriceOf(const Player &player, SpellID spell)
{
	return (LifeCostOf(player, spell) + 63) >> 6;
}

bool MayCast(const Player &player, SpellID spell)
{
	return player._pClass == HeroClass::Warlock ? spell != SpellID::Golem : !IsPactSpell(spell);
}

std::string WhyNot(const Player &player, const Item &item)
{
	if (IsPactBook(item))
		return std::string(_("Warlock only")); // he reads it too: that it is his alone
	if (!MayHold(player, item))
		return std::string(_("The Warlock cannot hold this"));
	if (!MayCast(player, item._iSpell))
		return std::string(_("The Warlock's own demon bears no Golem beside it"));
	return {};
}

namespace {

std::string BindsEarlier()
{
	return fmt::format(fmt::runtime(_("You can bind a demon at {:d}% of its life")), WeakLife(100, 0, true));
}

std::string FuryWithFlail(int spellLevel)
{
	return fmt::format(fmt::runtime(_("Demonic Fury applies to you too: faster blows, {:d}% more damage, {:d}% back as life")), FuriousDamage(100, spellLevel) - 100, StolenByHero(100, true, true));
}

/** What a skill's card adds for the hero with a flail, whatever he holds now. */
std::string WithFlail(string_view line)
{
	return StrCat(" ", _("Flail"), ": ", line, ".");
}

/** The card shows whole percents, the rules count in tenths. */
int WholePercent(int tenths)
{
	return (tenths + 5) / 10;
}

} // namespace

std::vector<std::string> ClassLines(const Player &player, const Item &item)
{
	if (player._pClass != HeroClass::Warlock || !IsFlail(item))
		return {};
	return {
		fmt::format(fmt::runtime(_("Strikes both cells beside the enemy too, for {:d}% damage")), BesideWithFlail(100)),
		fmt::format(fmt::runtime(_("+{:d} damage from your Vitality")), FlailDamage(player._pLevel, player._pVitality)),
		fmt::format(fmt::runtime(_("{:d}% of its damage comes back as life")), StolenByHero(100, true)),
		std::string(_("Demonic Fury applies to you too")), // how much, its own card says
		BindsEarlier(),
	};
}

std::string SpellCard(const Player &player, SpellID spell)
{
	if (player._pClass != HeroClass::Warlock)
		return {};
	const int level = player.GetSpellLevel(spell);
	const int back = StolenByHero(100, HoldsFlail(player)); // percent
	const int demonsBack = StolenByDemon(100, false);
	const std::string most = " " + fmt::format(fmt::runtime(_("One cast gives at most {:d}% of the life your demons leave you.")), MostFromOneCast(100));
	switch (spell) {
	case SpellID::Bind:
		return fmt::format(fmt::runtime(_("Binds a weakened demon. On empty ground: calls your own demon. On a bound one: lets it go. You can have 1 bound, 2 from level 15, 3 from level 30. While they live, your own demon locks {:d}% of your life and each bound one {:d}%. You get {:d}% of the damage of your blows back as life, and {:d}% of your demons'. You hold only staves, flails and two-handed unique weapons; half of your Vitality (now +{:d}) counts towards what they need, but not towards what armor needs.")),
		    HeldLife(100, true, 0), HeldLife(100, false, 1), back, demonsBack, WeaponNeedBonus(player._pVitality))
		    + WithFlail(BindsEarlier());
	case SpellID::DrainLife:
		return fmt::format(fmt::runtime(_("Never misses. You get {:d}% of the life it takes; this share falls as the spell's level rises.")), WholePercent(DrainedByHero(1000, level))) + " " + std::string(_("The undead give none.")) + most;
	case SpellID::DoomSerpents:
		return fmt::format(fmt::runtime(_("Serpents in a circle: {:d} (16 from spell level 4, 24 from level 8, 32 from level 12). They fly through all enemies they strike. You get {:d}% of their damage back as life.")),
		           SerpentCount(level), StolenBySerpent(100))
		    + most;
	case SpellID::DemonicFury:
		return fmt::format(fmt::runtime(_("For {:d} seconds your demons are faster and do {:d}% more damage, and instead of {:d}% you get {:d}% of it back as life.")),
		           FuryTicks(level) / 20, FuriousDamage(100, level) - 100, demonsBack, StolenByDemon(100, true))
		    + WithFlail(FuryWithFlail(level));
	case SpellID::TradePlaces:
		return std::string(_("You and your own demon change places. The price falls as the spell's level rises: 5% of your life, 4% from level 4, 3% from level 8, 2% from level 12. It gives no life back."));
	case SpellID::BloodRitual:
		return fmt::format(fmt::runtime(_("Kills a bound demon. All enemies within {:d} cells of it lose a third of their life (3 cells from spell level 7, 4 from level 15). You get {:d}% of the life the demon had left.")),
		           RitualReach(level), RitualLife(100))
		    + most;
	case SpellID::BloodArrow:
		return fmt::format(fmt::runtime(_("You get {:d}% of its damage back as life; this share falls as the spell's level rises.")), WholePercent(StolenByBloodArrow(1000, level)));
	case SpellID::BloodStar:
		return std::string(_("You pay it with life instead of mana. Its damage, its chance to hit and what its book needs come from your Vitality instead of Magic. It gives no life back."));
	default:
		return {}; // a common spell gives nothing back (owner, 2026-12-28)
	}
}

void KnowFirstSpell(Player &player)
{
	player._pMemSpells |= GetSpellBitmask(SpellID::BloodArrow);
	uint8_t &level = player._pSplLvl[static_cast<int8_t>(SpellID::BloodArrow)];
	level = std::max<uint8_t>(level, 1);
}

void StealByMissile(Player &player, MissileID missile, int damage)
{
	if (missile == MissileID::BloodArrow)
		GiveLifeOfCast(player, StolenByBloodArrow(damage, player.GetSpellLevel(SpellID::BloodArrow)));
	else if (missile == MissileID::DoomSerpents)
		GiveLifeOfCast(player, StolenBySerpent(damage));
	else if (missile == MissileID::WeaponExplosion) // the fire or lightning of a blow with his weapon; no common spell (owner, 2026-12-28)
		GiveLife(player, StolenByHero(damage, HoldsFlail(player), FuryOnHim(player)));
}

bool IsWarlocksMagic(const Player &player, MissileID missile)
{
	return player._pClass == HeroClass::Warlock && (IsPactMissile(missile) || missile == MissileID::BloodStar);
}

int SpellToHit(const Player &player, MissileID missile)
{
	return player.GetMagicToHit() + (IsWarlocksMagic(player, missile) ? VitalityToHit(player._pVitality) : 0);
}

void AddBind(Missile &missile, AddMissileParameter &parameter)
{
	missile._miDelFlag = true;
	CastBind(*missile.sourcePlayer(), parameter.dst);
}

void AddBloodArrow(Missile &missile, AddMissileParameter &parameter)
{
	const Player &player = *missile.sourcePlayer();
	StartCast(player);
	const auto [least, most] = BloodArrowDamage(player._pVitality, player._pLevel, missile._mispllvl);
	missile._midam = least + GenerateRnd(most - least + 1);
	AddGenericMagicMissile(missile, parameter);
	missile.position.velocity *= 1.0F + std::min(missile._mispllvl, 16) / 8.0F; // as fast as a firebolt of that level
}

void AddDrainLife(Missile &missile, AddMissileParameter &parameter)
{
	const Player &player = *missile.sourcePlayer();
	const std::vector<Monster *> enemies = EnemiesSeen(player.position.tile, parameter.dst, DrainReach);
	const auto lit = std::find_if(enemies.begin(), enemies.end(), [](const Monster *enemy) { return IsTileLit(enemy->position.tile); });
	if (lit == enemies.end()) {
		Refuse(missile, parameter, _("No enemy in sight"));
		return;
	}
	Monster &monster = **lit;
	const auto [least, most] = DrainLifeDamage(player._pVitality, player._pLevel, missile._mispllvl);
	int damage = (least + GenerateRnd(most - least + 1)) << 6;
	const bool immune = monster.isImmune(missile._mitype, DamageType::Magic);
	const bool resists = immune || monster.isResistant(missile._mitype, DamageType::Magic);
	if (resists)
		damage = ThroughResistance(damage, immune);
	StartCast(player);
	const bool hasLife = monster.data().monsterClass != MonsterClass::Undead; // what is dead has none to give (owner, 2026-12-30)
	missile.var1 = hasLife ? DrainedByHero(std::min(damage, monster.hitPoints), missile._mispllvl) : 0;
	missile._mirange = 1;
	Burst(missile, monster.position.tile, PactLook::Drained);
	Strike(monster, player, DamageType::Magic, damage, !resists);
}

void AddBloodRitual(Missile &missile, AddMissileParameter &parameter)
{
	const Player &player = *missile.sourcePlayer();
	Monster *demon = &player == MyPlayer ? NearestBound(parameter.dst) : nullptr;
	if (demon == nullptr) {
		Refuse(missile, parameter, _("You have no bound demon"));
		return;
	}
	const Point cell = demon->position.tile;
	StartCast(player);
	missile.var1 = RitualLife(demon->hitPoints);
	missile._mirange = 1;
	M_StartKill(*demon, player); // and what it held of his life is free
	const int reach = RitualReach(missile._mispllvl);
	Burst(missile, cell, PactLook::Ritual, reach);
	for (Monster *enemy : EnemiesSeen(cell, cell, reach)) {
		const bool immune = enemy->isImmune(missile._mitype, DamageType::Magic);
		Strike(*enemy, player, DamageType::Physical, RitualDamage(enemy->hitPoints, immune), !immune);
	}
}

void ProcessGainedLife(Missile &missile)
{
	missile._miDelFlag = true;
	GiveLifeOfCast(*missile.sourcePlayer(), missile.var1);
}

void AddDemonicFury(Missile &missile, AddMissileParameter &parameter)
{
	Player &player = *missile.sourcePlayer();
	if (!HasMinionHere(player) && !HoldsFlail(player)) { // with a flail it is on him too, he needs no demon for it
		Refuse(missile, parameter, _("You have no demon here"));
		return;
	}
	missile._miDelFlag = true;
	StartFury(player, FuryTicks(missile._mispllvl), missile._mispllvl);
	if (FuryOnHim(player))
		Burst(missile, player.position.tile, PactLook::Raged);
	for (size_t i = 0; i < ActiveMonsterCount; i++) {
		const Monster &monster = Monsters[ActiveMonsters[i]];
		if (IsPactMinion(monster) && monster.position.tile != GolemHoldingCell)
			Burst(missile, monster.position.tile, PactLook::Raged);
	}
}

void AddTradePlaces(Missile &missile, AddMissileParameter &parameter)
{
	Player &player = *missile.sourcePlayer();
	const Point before = player.position.tile;
	if (!ChangePlaces(player)) {
		Refuse(missile, parameter, _("Your own demon is not here"));
		return;
	}
	missile._miDelFlag = true;
	Burst(missile, before, PactLook::Traded);
	Burst(missile, player.position.tile, PactLook::Traded);
}

void AddDoomSerpents(Missile &missile, AddMissileParameter &parameter)
{
	missile._mirange = 255; // on to the next wall
	missile._miAnimFrame = GenerateRnd(missile._miAnimLen) + 1;
	missile._miLightFlag = true;
	if (parameter.pParent != nullptr) {
		missile._midam = parameter.pParent->_midam;
		UpdateMissileVelocity(missile, parameter.dst, 16);
		return;
	}

	const Player &player = *missile.sourcePlayer();
	StartCast(player);
	const auto [least, most] = SerpentDamage(player._pVitality, player._pLevel, missile._mispllvl);
	missile._midam = least + GenerateRnd(most - least + 1);
	const Point middle = missile.position.start;
	const int ring = SerpentCount(missile._mispllvl) / 8; // so many cells off lie just eight times as many: one way for each
	bool first = true;
	for (int y = -ring; y <= ring; y++) {
		for (int x = -ring; x <= ring; x++) {
			if (std::max(std::abs(x), std::abs(y)) != ring)
				continue;
			const Point towards = middle + Displacement { x, y };
			if (first)
				UpdateMissileVelocity(missile, towards, 16);
			else
				AddMissile(middle, towards, parameter.midir, missile._mitype, missile._micaster, missile._misource, 0, missile._mispllvl, &missile, SFX_NONE);
			first = false;
		}
	}
}

void SerpentStruck(Missile &serpent)
{
	const Point cell = serpent.position.tile;
	AddMissile(cell, cell, Direction::South, MissileID::BloodArrowExplosion, serpent._micaster, serpent._misource, 0, 0, &serpent);
}

} // namespace devilution
