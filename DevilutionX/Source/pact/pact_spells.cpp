#include "pact/pact_spells.hpp"

#include <algorithm>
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

constexpr int DrainReach = 8;  // cells from the one he aims at
constexpr int RitualReach = 2; // cells from the demon
constexpr int SerpentReach = 10;
constexpr int SerpentTicks = 5 * 20;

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

/** A burst of blood on a cell; `missile` lends it its owner. */
void Burst(Missile &missile, Point cell, PactLook look)
{
	missile.position.tile = cell;
	missile.position.start = cell;
	Missile *burst = AddMissile(cell, cell, Direction::South, MissileID::BloodArrowExplosion, missile._micaster, missile._misource, 0, 0, &missile);
	if (burst != nullptr)
		burst->var2 = static_cast<int>(look);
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

bool IsPactSpell(SpellID spell)
{
	return spell == SpellID::Bind || PriceTag(spell).has_value();
}

int LifeCostOf(const Player &player, SpellID spell)
{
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

std::string SpellCard(const Player &player, SpellID spell)
{
	if (player._pClass != HeroClass::Warlock)
		return {};
	const int level = player.GetSpellLevel(spell);
	const int back = StolenByHero(100); // percent
	const int demonsBack = StolenByDemon(100, false);
	switch (spell) {
	case SpellID::Bind:
		return fmt::format(fmt::runtime(_("Binds a weakened demon. On empty ground: calls your own demon. On a bound one: lets it go. You can have 1 bound, 2 from level 15, 3 from level 30. While they live, your own demon locks {:d}% of your life and each bound one {:d}%. You get {:d}% of the damage of your blows back as life, and {:d}% of your demons'. You hold only staves and two-handed unique weapons; half of your Vitality (now +{:d}) counts towards what they need, but not towards what armor needs.")),
		    HeldLife(100, true, 0), HeldLife(100, false, 1), back, demonsBack, WeaponNeedBonus(player._pVitality));
	case SpellID::DrainLife:
		return fmt::format(fmt::runtime(_("Never misses. You get {:d}% of the life it takes.")), DrainedByHero(100));
	case SpellID::DoomSerpents:
		return fmt::format(fmt::runtime(_("Serpents: {:d}, one more at spell levels 3, 7, 15 and 20. Each strikes one enemy. You get {:d}% of their damage back as life. With more serpents the price is higher and this share lower.")),
		    SerpentCount(level), StolenBySerpent(100, level));
	case SpellID::DemonicFury:
		return fmt::format(fmt::runtime(_("For {:d} seconds your demons are faster and do {:d}% more damage, and instead of {:d}% you get {:d}% of it back as life.")),
		    FuryTicks(level) / 20, FuriousDamage(100) - 100, demonsBack, StolenByDemon(100, true));
	case SpellID::TradePlaces:
		return std::string(_("You and your own demon change places. It gives no life back."));
	case SpellID::BloodRitual:
		return fmt::format(fmt::runtime(_("Kills a bound demon and strikes all enemies around it. You get {:d}% of the life it had left.")), RitualLife(100));
	default:
		break;
	}
	int least = -1;
	int most = -1;
	GetDamageAmt(spell, &least, &most);
	if (spell != SpellID::BoneSpirit && (least == -1 || IsAnyOf(spell, SpellID::Healing, SpellID::HealOther)))
		return {};
	return fmt::format(fmt::runtime(_("You get {:d}% of its damage back as life.")), spell == SpellID::BloodArrow ? StolenByBloodArrow(100) : back);
}

void KnowFirstSpell(Player &player)
{
	player._pMemSpells |= GetSpellBitmask(SpellID::BloodArrow);
	uint8_t &level = player._pSplLvl[static_cast<int8_t>(SpellID::BloodArrow)];
	level = std::max<uint8_t>(level, 1);
}

int StolenByMissile(const Player &player, MissileID missile, int damage)
{
	if (missile == MissileID::BloodArrow)
		return StolenByBloodArrow(damage);
	if (missile == MissileID::DoomSerpents)
		return StolenBySerpent(damage, player.GetSpellLevel(SpellID::DoomSerpents));
	return StolenByHero(damage);
}

bool PiercesImmunity(MissileID missile)
{
	return IsPactMissile(missile);
}

int SpellToHit(const Player &player, MissileID missile)
{
	const bool his = player._pClass == HeroClass::Warlock && IsPactMissile(missile);
	return player.GetMagicToHit() + (his ? SpellHitBonus(player._pVitality) : 0);
}

void AddBind(Missile &missile, AddMissileParameter &parameter)
{
	missile._miDelFlag = true;
	CastBind(*missile.sourcePlayer(), parameter.dst);
}

void AddBloodArrow(Missile &missile, AddMissileParameter &parameter)
{
	const Player &player = *missile.sourcePlayer();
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
	const bool resists = monster.isImmune(missile._mitype, DamageType::Magic) || monster.isResistant(missile._mitype, DamageType::Magic);
	if (resists)
		damage /= 2;
	missile.var1 = DrainedByHero(std::min(damage, monster.hitPoints));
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
	const int damage = RitualDamage(demon->hitPoints, player._pLevel, missile._mispllvl);
	missile.var1 = RitualLife(demon->hitPoints);
	missile._mirange = 1;
	M_StartKill(*demon, player); // and what it held of his life is free
	Burst(missile, cell, PactLook::Ritual);
	for (Monster *enemy : EnemiesSeen(cell, cell, RitualReach))
		Strike(*enemy, player, DamageType::Physical, damage, true);
}

void ProcessGainedLife(Missile &missile)
{
	missile._miDelFlag = true;
	GiveLife(*missile.sourcePlayer(), missile.var1);
}

void AddDemonicFury(Missile &missile, AddMissileParameter &parameter)
{
	Player &player = *missile.sourcePlayer();
	if (!HasMinionHere(player)) {
		Refuse(missile, parameter, _("You have no demon here"));
		return;
	}
	missile._miDelFlag = true;
	StartFury(player, FuryTicks(missile._mispllvl));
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
	const Player &player = *missile.sourcePlayer();
	const auto [least, most] = SerpentDamage(player._pVitality, player._pLevel, missile._mispllvl);
	missile._midam = least + GenerateRnd(most - least + 1);
	missile._mirange = SerpentTicks;
	missile._mlid = AddLight(missile.position.start, 5);
	missile.var1 = -1;
	const Direction ahead = missile.position.start == parameter.dst ? parameter.midir : GetDirection(missile.position.start, parameter.dst);
	TurnSerpent(missile, missile.position.start + ahead);
	if (parameter.pParent != nullptr)
		return;

	const std::vector<Monster *> enemies = EnemiesSeen(player.position.tile, parameter.dst, SerpentReach);
	const auto seek = [&enemies](Missile &serpent, size_t number) {
		if (enemies.empty())
			return;
		const Monster &prey = *enemies[number % enemies.size()];
		serpent.var1 = static_cast<int>(prey.getId());
		TurnSerpent(serpent, prey.position.tile); // from the first step on, or they would all strike the first one in the way
	};
	seek(missile, 0);
	for (int i = 1; i < SerpentCount(missile._mispllvl); i++) {
		// with nobody to seek they part to the left and right of the way he looks
		const Direction side = i % 2 != 0 ? Left(ahead) : Right(ahead);
		Missile *next = AddMissile(missile.position.start, missile.position.start + (enemies.empty() ? side : ahead), ahead, missile._mitype,
		    missile._micaster, missile._misource, 0, missile._mispllvl, &missile, SFX_NONE);
		if (next != nullptr)
			seek(*next, i);
	}
}

void TurnSerpent(Missile &serpent, Point towards)
{
	if (towards == serpent.position.tile)
		return; // there: on, and round again if it misses
	SetMissDir(serpent, GetDirection(serpent.position.tile, towards));
	UpdateMissileVelocity(serpent, towards, 16);
}

Monster *SerpentPrey(Missile &serpent)
{
	if (serpent.var1 >= 0 && serpent.var1 < static_cast<int>(MaxMonsters)) {
		Monster &monster = Monsters[serpent.var1];
		if (IsEnemy(monster) && LineClearMissile(serpent.position.tile, monster.position.tile))
			return &monster;
	}
	const std::vector<Monster *> enemies = EnemiesSeen(serpent.position.tile, serpent.position.tile, SerpentReach);
	serpent.var1 = enemies.empty() ? -1 : static_cast<int>(enemies.front()->getId());
	return enemies.empty() ? nullptr : enemies.front();
}

void EndSerpent(Missile &serpent)
{
	serpent._miDelFlag = true;
	AddUnLight(serpent._mlid);
	if (InDungeonBounds(serpent.position.tile))
		AddMissile(serpent.position.tile, serpent.position.tile, Direction::South, MissileID::BloodArrowExplosion, serpent._micaster, serpent._misource, 0, 0, &serpent);
}

} // namespace devilution
