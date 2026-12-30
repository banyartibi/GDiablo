#include "pact/pact_demons.hpp"

#include <algorithm>
#include <array>
#include <climits>
#include <cstdint>
#include <cstdlib>
#include <optional>
#include <utility>
#include <vector>

#include "init.h"
#include "diablo.h"
#include "engine/palette.h"
#include "engine/path.h"
#include "engine/random.hpp"
#include "engine/render/clx_render.hpp"
#include "error.h"
#include "levels/gendung.h"
#include "levels/trigs.h"
#include "lighting.h"
#include "missiles.h"
#include "pact/pact_life.hpp"
#include "pact/pact_rules.hpp"
#include "pact/recolour.hpp"
#include "player.h"
#include "utils/language.h"

namespace devilution {

namespace {

constexpr int Reach = 10;       // cells from him where it may appear
constexpr int ScreenCells = 20; // along the two axes of the floor together: so far a phone shows his surroundings, that is where they hunt
constexpr int HuntSteps = 16;   // a longer way to an enemy leads through other rooms, away from him
constexpr int RoamCells = 8;    // around him, while there is nobody to fight
constexpr int LeftBehind = 22;  // farther than this it does not walk any more
constexpr int CloseBy = 2;
constexpr int RestTicks = 40;   // it stands where it has just appeared before it strolls off
constexpr int Patience = 4;     // ticks a bound one hesitates at most; as an enemy it did so for up to a second
constexpr int LostTicks = 100;  // no way to him for so long: it appears beside him
constexpr int RetryTicks = 20;
constexpr int SparedTicks = 60; // three seconds for him to bind a weak one before the others go for it
constexpr unsigned LeastPack = 4;
constexpr unsigned MostPack = 6;

DemonState Own { true, INT_MAX };
int Waited; // ticks since it last found no place
int Fury;                                   // ticks left
int FuryLevel = 1;                          // the spell level it was cast at
std::vector<int> Bound;                     // places among the monsters
std::vector<LeftDemon> Waiting;             // on the levels he is not on
struct BindAim {
	int monster = -1;
	bool his = false; // already then: only so does Bind let it go, not with a second press before the first has bound it
};
BindAim Pressed; // see AimBind()
BindAim Casting; // see StartBind()
std::array<uint8_t, MaxMonsters> Lost;      // by minion: ticks without a way to him
struct Stroll {
	bool comingHome = false;
	bool going = false;
	Point goal {};
	int rest = 0; // ticks until the next one
};
std::array<Stroll, MaxMonsters> Strolls;    // by minion: while there is nobody to fight
std::array<uint8_t, MaxMonsters> WeakSince; // by enemy: ticks in his sight while he could bind it

Monster &Slot()
{
	return Monsters[MyPlayerId];
}

bool IsHere()
{
	const Monster &demon = Slot(); // Death: the one before the new one, still falling
	return Own.alive && leveltype != DTYPE_TOWN && IsOwnDemon(demon) && demon.position.tile != GolemHoldingCell && demon.mode != MonsterMode::Death;
}

void LoadShape(int stage)
{
	CMonster &type = LevelMonsterTypes[PactMonsterType];
	type.type = static_cast<_monster_id>(MT_PACT1 + stage);
	InitMonsterGFX(type);
	InitMonsterSND(type);
	if (HeadlessMode)
		return;
	for (const AnimStruct &anim : type.anims) {
		if (anim.sprites)
			PaintDarkRed(*anim.sprites);
	}
}

void SetNumbers(Monster &demon)
{
	const DemonNumbers numbers = OwnDemon(MyPlayer->_pLevel);
	demon.maxHitPoints = numbers.life;
	demon.armorClass = numbers.armour;
	demon.golemToHit = numbers.toHit;
	demon.minDamage = numbers.leastDamage;
	demon.maxDamage = numbers.mostDamage;
}

/** A free cell for `minion` near `goal` that he could walk to, if nobody stood in the way. */
std::optional<Point> FreeCell(const Monster &minion, Point goal, int leastDistance)
{
	const Point start = MyPlayer->position.tile;
	return FindClosestValidPosition([&minion, start](Point cell) {
		if (!InDungeonBounds(cell) || !IsTileAvailable(minion, cell) || LeadsAway(cell))
			return false;
		int8_t path[MaxPathLength];
		return FindPath([](Point step) { return IsTileWalkable(step, true); }, start, cell, path) != 0;
	},
	    goal, leastDistance, Reach);
}

void StandUp(Point cell)
{
	Monster &demon = Slot();
	if (demon.position.tile != GolemHoldingCell)
		M_ClearSquares(demon);
	demon = {};
	demon.levelType = PactMonsterType;
	demon.rndItemSeed = AdvanceRndSeed(); // the dice go on from here when it dies
	demon.aiSeed = AdvanceRndSeed();
	demon.ai = MonsterAIID::Golem;
	demon.goal = MonsterGoal::Normal;
	demon.uniqueType = UniqueMonsterType::None;
	demon.lightId = NO_LIGHT;
	demon.leader = Monster::NoLeader;
	demon.talkMsg = TEXT_NONE;
	demon.flags = demon.data().abilityFlags | MFLAG_GOLEM;
	demon.activeForTicks = UINT8_MAX;
	SetNumbers(demon);
	demon.hitPoints = std::clamp(Own.life, 1 << 6, demon.maxHitPoints);
	demon.enemy = MyPlayerId;
	demon.enemyPosition = MyPlayer->position.tile;
	demon.position.tile = cell;
	demon.position.future = cell;
	demon.position.old = cell;
	dMonster[cell.x][cell.y] = demon.getId() + 1;
	M_StartStand(demon, GetDirection(cell, MyPlayer->position.tile));
	Strolls[MyPlayerId] = {};
	Strolls[MyPlayerId].rest = RestTicks;
	Waited = 0;
}

/** As InitGolems() leaves the place for a level without a Golem. */
void ClearSlot()
{
	Monster &demon = Slot();
	if (demon.position.tile != GolemHoldingCell)
		M_ClearSquares(demon);
	demon = {};
	demon.levelType = 0; // the Golem's
	demon.ai = MonsterAIID::Golem;
	demon.uniqueType = UniqueMonsterType::None;
	demon.lightId = NO_LIGHT;
	demon.leader = Monster::NoLeader;
	demon.talkMsg = TEXT_NONE;
	demon.position.tile = GolemHoldingCell;
	demon.changeAnimationData(MonsterGraphic::Walk);
}

bool Appear(Point goal, int leastDistance)
{
	const std::optional<Point> cell = FreeCell(Slot(), goal, leastDistance);
	if (!cell)
		return false;
	if (IsHere())
		Own.life = Slot().hitPoints;
	StandUp(*cell);
	return true;
}

/** It stands on `cell` now, whatever it was doing. */
void PutOn(Monster &monster, Point cell, Direction direction)
{
	M_ClearSquares(monster);
	monster.position.tile = cell;
	monster.position.future = cell;
	monster.position.old = cell;
	dMonster[cell.x][cell.y] = static_cast<int16_t>(monster.getId() + 1);
	M_StartStand(monster, direction);
}

/** It has lost him. */
void ComeBeside(Monster &minion, Point home)
{
	if (IsOwnDemon(minion)) {
		Appear(home, 1);
		return;
	}
	if (const std::optional<Point> cell = FreeCell(minion, home, 1); cell) {
		PutOn(minion, *cell, GetDirection(*cell, home));
		Strolls[minion.getId()] = {};
		Strolls[minion.getId()].rest = RestTicks;
	}
}

bool IsBound(const Monster &monster)
{
	return (monster.flags & MFLAG_BOUND) != 0;
}

/** Of a kind that he can bind at all. */
bool IsKindToBind(const Player &player, _monster_id type)
{
	return IsDemonFor(player, type) && MonstersData[type].availability != MonsterAvailability::Never;
}

uint8_t ThisLevel()
{
	return setlevel ? static_cast<uint8_t>(setlvlnum) | LeftOnSetLevel : currlevel;
}

/** Those he has left here are his again and come to him. */
void TakeBack(Player &player)
{
	const uint8_t here = ThisLevel();
	std::vector<LeftDemon> his;
	std::copy_if(Waiting.begin(), Waiting.end(), std::back_inserter(his), [here](const LeftDemon &left) { return left.level == here; });
	Waiting.erase(std::remove_if(Waiting.begin(), Waiting.end(), [here](const LeftDemon &left) { return left.level == here; }), Waiting.end());
	for (const LeftDemon &left : his) {
		const int *end = &ActiveMonsters[ActiveMonsterCount];
		if (std::find<const int *>(ActiveMonsters, end, left.place) == end || BoundCount() >= BindLimit(player._pLevel))
			continue;
		Monster &monster = Monsters[left.place];
		if (monster.hitPoints >> 6 <= 0 || monster.isInvalid || monster.isPlayerMinion() || static_cast<uint16_t>(monster.type().type) != left.type)
			continue;
		BindMonster(player, monster);
		ComeBeside(monster, player.position.tile);
	}
}

/** Hostile again, or common again: nothing is left of the bond. Its place on the list must be gone already. */
void Unbind(Monster &monster)
{
	monster.flags &= ~(MFLAG_GOLEM | MFLAG_BOUND | MFLAG_TARGETS_MONSTER | MFLAG_NO_ENEMY);
	if ((monster.data().abilityFlags & MFLAG_CAN_OPEN_DOOR) == 0)
		monster.flags &= ~MFLAG_CAN_OPEN_DOOR;
	monster.golemToHit = 0;
	monster.goal = MonsterGoal::Normal;
	monster.goalVar1 = 0;
	monster.goalVar2 = 0;
	monster.goalVar3 = 0;
	monster.enemy = MyPlayerId;
	monster.enemyPosition = MyPlayer->position.future;
	monster.position.last = MyPlayer->position.future;
	monster.activeForTicks = UINT8_MAX;
	PutOn(monster, monster.position.old, monster.direction);
}

/** Where a minion can walk from its cell and in how many steps, over his screen, past no closed door. */
class Ways {
public:
	Ways(const Monster &minion, const Player &owner)
	    : corner_(Point { minion.position.tile } - Displacement { HuntSteps, HuntSteps })
	{
		steps_.fill(-1);
		cells_.reserve(256);
		visit(minion.position.tile, 0);
		for (size_t i = 0; i < cells_.size(); i++) {
			const Point from = cells_[i];
			const int next = stepsTo(from) + 1;
			if (next > HuntSteps)
				break;
			for (const Displacement step : PathDirs) {
				const Point to = from + step;
				if (InDungeonBounds(to) && stepsTo(to) < 0 && IsOnHisScreen(owner, to) && IsTileAvailable(minion, to) && !LeadsAway(to) && path_solid_pieces(from, to))
					visit(to, next);
			}
		}
	}

	/** All it can reach, the nearest first. */
	const std::vector<Point> &cells() const
	{
		return cells_;
	}

	/** -1: it cannot get there. */
	int stepsTo(Point cell) const
	{
		const Displacement at = cell - corner_;
		if (at.deltaX < 0 || at.deltaY < 0 || at.deltaX >= Side || at.deltaY >= Side)
			return -1;
		return steps_[at.deltaY * Side + at.deltaX];
	}

	/** Until it stands beside the one on `cell`; -1: it cannot get there. */
	int stepsBeside(Point cell) const
	{
		int least = -1;
		for (const Displacement side : PathDirs) {
			const int steps = stepsTo(cell + side);
			if (steps >= 0 && (least < 0 || steps < least))
				least = steps;
		}
		return least;
	}

	static bool IsOnHisScreen(const Player &owner, Point cell)
	{
		const Displacement off = cell - Point { owner.position.tile };
		return std::abs(off.deltaX) + std::abs(off.deltaY) <= ScreenCells;
	}

private:
	static constexpr int Side = 2 * HuntSteps + 1;

	void visit(Point cell, int steps)
	{
		const Displacement at = cell - corner_;
		steps_[at.deltaY * Side + at.deltaX] = static_cast<int8_t>(steps);
		cells_.push_back(cell);
	}

	Point corner_;
	std::array<int8_t, static_cast<size_t>(Side) * Side> steps_;
	std::vector<Point> cells_;
};

/** It fights from where it stands, if what it throws gets there. */
bool CanShootAt(const Monster &minion, Point goal)
{
	if (IsNoneOf(minion.ai, MonsterAIID::GoatRanged, MonsterAIID::Succubus, MonsterAIID::FireBat, MonsterAIID::Torchant, MonsterAIID::Necromorb,
	        MonsterAIID::Counselor, MonsterAIID::Magma, MonsterAIID::Storm, MonsterAIID::Mega))
		return false;
	const int cells = minion.position.tile.WalkingDistance(goal);
	return (minion.ai != MonsterAIID::Mega || cells < 5) // its fire is short
	    && LineClearMissile(minion.position.tile, goal);
}

void FightBound(Monster &minion, Monster &prey)
{
	const Point goal = prey.position.future;
	minion.flags |= MFLAG_TARGETS_MONSTER;
	minion.flags &= ~MFLAG_NO_ENEMY;
	minion.enemy = static_cast<uint8_t>(prey.getId());
	minion.enemyPosition = goal;
	minion.position.last = goal;
	if (prey.activeForTicks == 0) {
		prey.activeForTicks = UINT8_MAX;
		prey.position.last = minion.position.tile;
	}
	const unsigned cells = minion.distanceToEnemy();
	if (!CanShootAt(minion, goal)) {
		// as an enemy it circles, waits and backs away; as his it goes straight for them
		minion.goal = MonsterGoal::Normal;
		if (cells >= 5 && minion.ai == MonsterAIID::Rhino && ChargeAtEnemy(minion))
			return;
		const bool leaps = cells == 2 && minion.ai == MonsterAIID::Snake;
		if (cells >= 2 && !leaps && WalkTowards(minion, goal, false))
			return;
	}
	FightLikeItsKind(minion);
	if (minion.mode == MonsterMode::Delay)
		minion.var2 = std::min<int>(minion.var2, Patience);
}

/** Back to him, all the way. */
void ComeHome(Monster &minion, Point home)
{
	uint8_t &lost = Lost[minion.getId()];
	if (lost % 5 == 0 && WalkTowards(minion, home, true)) {
		lost = 0;
		return;
	}
	if (++lost >= LostTicks) {
		lost = 0;
		ComeBeside(minion, home);
	}
}

/** Nobody to fight: it looks for some where he sees it, and comes along when he walks on. */
void Roam(Monster &minion, const Player &owner)
{
	const Point home = owner.position.future;
	const int away = minion.position.tile.WalkingDistance(home);
	Stroll &stroll = Strolls[minion.getId()];
	if (owner.isWalking() || away > RoamCells) {
		stroll.comingHome = true;
		stroll.going = false;
	}
	if (stroll.comingHome) {
		if (away > CloseBy) {
			ComeHome(minion, home);
			return;
		}
		stroll.comingHome = false;
		stroll.rest = GenerateRnd(20) + 10;
	}
	Lost[minion.getId()] = 0;
	if (stroll.rest > 0) {
		stroll.rest--;
		return;
	}
	if (!stroll.going) {
		std::vector<Point> goals = Ways(minion, owner).cells();
		goals.erase(std::remove_if(goals.begin(), goals.end(), [&](Point cell) {
			return cell.WalkingDistance(home) > RoamCells || cell.WalkingDistance(minion.position.tile) < 3 || !IsTileVisible(cell);
		}),
		    goals.end());
		stroll.going = !goals.empty();
		if (stroll.going)
			stroll.goal = goals[GenerateRnd(static_cast<int>(goals.size()))];
	}
	if (!stroll.going || minion.position.tile == stroll.goal || !WalkTowards(minion, stroll.goal, false, false)) {
		stroll.going = false;
		stroll.rest = GenerateRnd(40) + 10;
	}
}

/** For how long he has seen each of those that he could bind now. */
void CountWeakOnes(const Player &player)
{
	for (size_t i = 0; i < ActiveMonsterCount; i++) {
		const int id = ActiveMonsters[i];
		const Monster &monster = Monsters[id];
		uint8_t &ticks = WeakSince[id];
		if (CanBind(player, monster) != BindResult::Ok || !LineClearMissile(player.position.tile, monster.position.tile))
			ticks = 0;
		else if (ticks < UINT8_MAX)
			ticks++;
	}
}

} // namespace

void PaintDarkRed(ClxSpriteListOrSheet sprites)
{
	const std::array<uint8_t, 256> red = DarkRedTable(orig_palette);
	if (sprites.isSheet())
		ClxApplyTrans(ClxSpriteSheet { sprites.sheet() }, red.data());
	else
		ClxApplyTrans(ClxSpriteList { sprites.list() }, red.data());
}

bool IsWarlockGame()
{
	return MyPlayer != nullptr && MyPlayer->_pClass == HeroClass::Warlock;
}

bool HasDemon(const Player &player)
{
	return &player == MyPlayer && player._pClass == HeroClass::Warlock && Own.alive;
}

bool IsOwnDemon(const Monster &monster)
{
	return monster.levelType == PactMonsterType;
}

bool IsPactMinion(const Monster &monster)
{
	return IsOwnDemon(monster) || IsBound(monster);
}

/** The shape he has at a level. The free demo holds only the first one's pictures (item 149). */
static int ShapeAt(int heroLevel)
{
	return OnlyDemo() ? 0 : DemonStage(heroLevel);
}

bool IsDemonFor(const Player &player, _monster_id type)
{
	if (MonstersData[type].monsterClass == MonsterClass::Demon)
		return true;
	return player._pClass == HeroClass::Warlock
	    && IsAnyOf(type, MT_RFALLSP, MT_DFALLSP, MT_YFALLSP, MT_BFALLSP, MT_RFALLSD, MT_DFALLSD, MT_YFALLSD, MT_BFALLSD, MT_BIGFALL,
	        MT_HORNED, MT_MUDRUN, MT_FROSTC, MT_OBLORD, MT_NECRMORB, MT_FIREBAT);
}

bool IsDemonFor(const Player &player, const Monster &monster)
{
	return IsDemonFor(player, monster.type().type);
}

Player &MinionOwner(const Monster &monster)
{
	return IsPactMinion(monster) ? *MyPlayer : Players[monster.getId()];
}

void NewDemon()
{
	Own = { true, INT_MAX };
	Bound.clear();
	Waiting.clear();
	Pressed = {};
	Casting = {};
}

DemonState GetDemonState()
{
	return { Own.alive, IsHere() ? Slot().hitPoints : Own.life };
}

void SetDemonState(DemonState state)
{
	Own = state;
}

DemonView ViewDemon(const Player &player)
{
	const bool dungeon = leveltype != DTYPE_TOWN;
	DemonView view { false, 0, 0, dungeon ? LevelMonsterTypes[PactMonsterType].type - MT_PACT1 : ShapeAt(player._pLevel) };
	if (!HasDemon(player))
		return view;
	view.here = IsHere();
	view.maxLife = OwnDemon(player._pLevel).life;
	view.life = std::min(GetDemonState().life, view.maxLife);
	return view;
}

void DemonEntersLevel(bool fromSave)
{
	Waited = 0;
	Fury = 0;
	Pressed = {};
	Casting = {};
	Lost = {};
	Strolls = {};
	WeakSince = {};
	if (!IsWarlockGame())
		return;
	if (!fromSave && !Bound.empty()) { // the save of a hero whose game is not the one that goes on
		Bound.clear();
		UpdateHeldLife(*MyPlayer);
	}
	if (leveltype == DTYPE_TOWN)
		return;
	LoadShape(ShapeAt(MyPlayer->_pLevel));
	if (fromSave)
		return;
	if (Own.alive)
		Appear(MyPlayer->position.tile, 1);
	TakeBack(*MyPlayer);
}

void DemonAfterLoad()
{
	if (!IsWarlockGame())
		return;
	// both the list and the monster have to say it
	const std::vector<int> listed = std::exchange(Bound, {});
	for (size_t i = 0; leveltype != DTYPE_TOWN && i < ActiveMonsterCount; i++) {
		Monster &monster = Monsters[ActiveMonsters[i]];
		if (!IsBound(monster))
			continue;
		const int id = static_cast<int>(monster.getId());
		if (monster.hitPoints >> 6 <= 0)
			continue; // dying
		if (std::find(listed.begin(), listed.end(), id) != listed.end())
			Bound.push_back(id);
		else
			Unbind(monster);
	}
	UpdateHeldLife(*MyPlayer);
	if (leveltype == DTYPE_TOWN)
		return;
	const bool stood = IsHere();
	const Point cell = Slot().position.tile;
	if (stood)
		StandUp(cell); // the save may be from before it changed its shape
	else
		ClearSlot();
	if (Own.alive && !stood)
		Appear(MyPlayer->position.tile, 1);
}

void PutDemonAway()
{
	if (IsHere())
		Own.life = Slot().hitPoints;
	ClearSlot();
}

void ProcessPact()
{
	if (!IsWarlockGame() || leveltype == DTYPE_TOWN)
		return;
	CountWeakOnes(*MyPlayer);
	if (Fury > 0)
		Fury--;
	if (!Own.alive || IsHere() || MyPlayer->_pLvlChanging || MyPlayer->_pHitPoints >> 6 <= 0)
		return;
	if (++Waited < RetryTicks)
		return;
	Waited = 0;
	Appear(MyPlayer->position.tile, 1);
}

void DemonGrows()
{
	if (!IsWarlockGame() || !IsHere())
		return;
	Monster &demon = Slot();
	const int before = demon.maxHitPoints;
	SetNumbers(demon);
	demon.hitPoints += demon.maxHitPoints - before;
}

void DemonDied(Monster &demon)
{
	if (IsBound(demon))
		FreeMonster(*MyPlayer, demon, false);
	if (!IsOwnDemon(demon) || !Own.alive)
		return;
	Own = { false, 0 };
	UpdateHeldLife(*MyPlayer);
}

bool LetsPass(const Player &player, Point cell)
{
	if (&player != MyPlayer || !IsWarlockGame() || leveltype == DTYPE_TOWN || dMonster[cell.x][cell.y] <= 0)
		return false;
	const Monster &minion = Monsters[dMonster[cell.x][cell.y] - 1];
	return IsPactMinion(minion) && minion.mode == MonsterMode::Stand && minion.position.tile == cell;
}

void StepAside(const Player &player, Point cell)
{
	if (!LetsPass(player, cell))
		return;
	const Point left = player.position.tile;
	PutOn(Monsters[dMonster[cell.x][cell.y] - 1], left, GetDirection(left, cell));
}

void CallDemon(Player &player, Point position)
{
	if (&player != MyPlayer || leveltype == DTYPE_TOWN)
		return;
	if (Own.alive) {
		Appear(position, 0);
		return;
	}
	if (!PayLife(player, LifeCost(PactSpell::CallDemon, FullMaxLife(player)))) {
		InitDiabloMsg(_("Not enough life"));
		return;
	}
	Own = { true, OwnDemon(player._pLevel).life / 2 };
	UpdateHeldLife(player);
	Appear(position, 0); // without a free cell it comes as soon as there is one
}

BindResult CanBind(const Player &player, const Monster &monster)
{
	if (&player != MyPlayer || player._pClass != HeroClass::Warlock)
		return BindResult::NotNow;
	if (monster.hitPoints >> 6 <= 0 || monster.isInvalid || monster.position.tile == GolemHoldingCell)
		return BindResult::NotNow;
	const _monster_id type = monster.type().type;
	if (!IsDemonFor(player, type))
		return BindResult::NotADemon;
	if (!IsKindToBind(player, type) || monster.isUnique() || monster.talkMsg != TEXT_NONE || monster.isPlayerMinion())
		return BindResult::Never;
	if (!monster.isPossibleToHit() || (monster.flags & (MFLAG_HIDDEN | MFLAG_BERSERK)) != 0 || monster.mode == MonsterMode::Petrified)
		return BindResult::NotNow;
	if (BoundCount() >= BindLimit(player._pLevel))
		return BindResult::NoPlace; // first: weakening it would be for nothing
	if (monster.hitPoints > WeakLife(monster.maxHitPoints, player._pVitality, HoldsFlail(player)))
		return BindResult::TooStrong;
	return BindResult::Ok;
}

void BindMonster(Player &player, Monster &monster)
{
	M_UpdateRelations(monster); // it leaves its pack
	monster.setLeader(nullptr);
	monster.leader = Monster::NoLeader;
	monster.golemToHit = monster.toHit(sgGameInitInfo.nDifficulty); // before it is a minion
	monster.flags &= ~(MFLAG_LOCK_ANIMATION | MFLAG_ALLOW_SPECIAL | MFLAG_TARGETS_MONSTER);
	monster.flags |= MFLAG_GOLEM | MFLAG_BOUND | MFLAG_CAN_OPEN_DOOR;
	monster.goal = MonsterGoal::Normal;
	monster.goalVar1 = 0;
	monster.goalVar2 = 0;
	monster.goalVar3 = 0;
	monster.enemy = MyPlayerId;
	monster.enemyPosition = player.position.future;
	monster.activeForTicks = UINT8_MAX;
	PutOn(monster, monster.position.old, monster.direction);
	const size_t id = monster.getId();
	Lost[id] = 0;
	Strolls[id] = {};
	Bound.push_back(static_cast<int>(id));
	UpdateHeldLife(player);
}

void FreeMonster(Player &player, Monster &monster, bool enemyAgain)
{
	const auto place = std::find(Bound.begin(), Bound.end(), static_cast<int>(monster.getId()));
	if (place == Bound.end())
		return;
	Bound.erase(place); // first of all, so that a second call does nothing
	if (enemyAgain)
		Unbind(monster); // a dying one stays his: what it has thrown does not hurt him
	UpdateHeldLife(player);
}

void LeaveBoundBehind()
{
	const uint8_t here = ThisLevel();
	Waiting.erase(std::remove_if(Waiting.begin(), Waiting.end(), [here](const LeftDemon &left) { return left.level == here; }), Waiting.end());
	for (int place : Bound)
		Waiting.push_back({ here, static_cast<uint8_t>(place), static_cast<uint16_t>(Monsters[place].type().type) });
	while (!Bound.empty())
		FreeMonster(*MyPlayer, Monsters[Bound.back()], true);
}

int BoundCount()
{
	return static_cast<int>(Bound.size());
}

const std::vector<int> &BoundDemons()
{
	return Bound;
}

void SetBoundDemons(std::vector<int> places)
{
	Bound = std::move(places);
}

const std::vector<LeftDemon> &LeftDemons()
{
	return Waiting;
}

void SetLeftDemons(std::vector<LeftDemon> left)
{
	Waiting = std::move(left);
}

void AimBind(int monsterId)
{
	Pressed = { monsterId, monsterId >= 0 && IsBound(Monsters[monsterId]) };
}

void StartBind()
{
	Casting = std::exchange(Pressed, {});
}

void CastBind(Player &player, Point position)
{
	if (&player != MyPlayer || leveltype == DTYPE_TOWN)
		return;
	const BindAim aim = std::exchange(Casting, {});
	const int target = aim.monster >= 0 ? aim.monster : std::abs(dMonster[position.x][position.y]) - 1;
	if (target < 0 || IsOwnDemon(Monsters[target]) || (aim.monster < 0 && IsBound(Monsters[target]))) {
		CallDemon(player, position);
		return;
	}
	Monster &monster = Monsters[target];
	if (IsBound(monster)) {
		if (aim.his)
			FreeMonster(player, monster, true);
		return;
	}
	switch (CanBind(player, monster)) {
	case BindResult::Ok:
		BindMonster(player, monster);
		break;
	case BindResult::NotADemon:
		if (!Own.alive) { // in a crowd there is no free cell to call it to
			CallDemon(player, position);
			return;
		}
		InitDiabloMsg(_("Only demons can be bound"));
		break;
	case BindResult::TooStrong:
		InitDiabloMsg(_("This demon is still too strong"));
		break;
	case BindResult::NoPlace:
		InitDiabloMsg(_("You cannot bind any more demons"));
		break;
	case BindResult::Never:
		InitDiabloMsg(_("This demon cannot be bound"));
		break;
	case BindResult::NotNow:
		break;
	}
}

int NearestToBind(const Player &player)
{
	int nearest = -1;
	int distance = INT_MAX;
	for (size_t i = 0; i < ActiveMonsterCount; i++) {
		const Monster &monster = Monsters[ActiveMonsters[i]];
		const Point cell = monster.position.tile;
		const int cells = cell.WalkingDistance(player.position.tile);
		if (cells >= distance || CanBind(player, monster) != BindResult::Ok || !IsTileLit(cell) || !LineClearMissile(player.position.tile, cell))
			continue;
		distance = cells;
		nearest = ActiveMonsters[i];
	}
	return nearest;
}

Monster *NearestBound(Point cell)
{
	const auto distance = [cell](int id) { return Monsters[id].position.tile.WalkingDistance(cell); };
	const auto nearest = std::min_element(Bound.begin(), Bound.end(), [&](int a, int b) { return distance(a) < distance(b); });
	return nearest != Bound.end() ? &Monsters[*nearest] : nullptr;
}

bool HasMinionHere(const Player &player)
{
	return &player == MyPlayer && IsWarlockGame() && (IsHere() || BoundCount() > 0);
}

void StartFury(Player &player, int ticks, int spellLevel)
{
	if (&player != MyPlayer)
		return;
	Fury = ticks;
	FuryLevel = spellLevel;
}

bool FuryActive(const Player &player)
{
	return &player == MyPlayer && Fury > 0;
}

int FuryLeft()
{
	return Fury;
}

int DamageInFury(int damage)
{
	return FuriousDamage(damage, FuryLevel);
}

bool FuryHurries(const Monster &monster)
{
	return Fury % 2 != 0 && IsPactMinion(monster)
	    && IsAnyOf(monster.mode, MonsterMode::MeleeAttack, MonsterMode::RangedAttack, MonsterMode::SpecialMeleeAttack, MonsterMode::SpecialRangedAttack);
}

int FuryDamage(const Monster &monster, int damage)
{
	return Fury > 0 && IsPactMinion(monster) ? DamageInFury(damage) : damage;
}

bool ChangePlaces(Player &player)
{
	if (&player != MyPlayer || !IsWarlockGame() || !IsHere())
		return false;
	Monster &demon = Slot();
	const Point his = player.position.tile;
	const Point its = demon.position.tile;
	if (player.position.future != his || !IsTileWalkable(its) || dPlayer[its.x][its.y] != 0)
		return false;
	PutOn(demon, his, GetDirection(his, its));
	FixPlrWalkTags(player);
	dPlayer[his.x][his.y] = 0;
	PlrClrTrans(his);
	player.position.tile = its;
	player.position.future = its;
	player.position.old = its;
	PlrDoTrans(its);
	dPlayer[its.x][its.y] = static_cast<int8_t>(player.getId() + 1);
	ChangeLightXY(player.lightId, its);
	ChangeVisionXY(player.getId(), its);
	ViewPosition = its;
	return true;
}

void AddDemonPack(bool place)
{
	if (!IsWarlockGame() || gbIsMultiplayer || setlevel || leveltype == DTYPE_TOWN)
		return;
	std::vector<size_t> onList;
	for (size_t i = 0; i < LevelMonsterTypeCount; i++) {
		const CMonster &type = LevelMonsterTypes[i];
		if ((type.placeFlags & PLACE_SCATTER) != 0 && IsKindToBind(*MyPlayer, type.type))
			onList.push_back(i);
	}
	for (size_t i = 0; place && !onList.empty() && i < ActiveMonsterCount; i++) {
		const Monster &monster = Monsters[ActiveMonsters[i]];
		if (!monster.isUnique() && IsKindToBind(*MyPlayer, monster.type().type) && monster.position.tile != GolemHoldingCell)
			return; // there is one
	}
	if (!place && !onList.empty())
		return;

	const uint32_t dice = GetLCGEngineState();
	SetRndSeed(glSeedTbl[currlevel] ^ 0x57A10C4B); // throws of its own, the same every time
	if (onList.empty() && LevelMonsterTypeCount < MaxLvlMTypes) {
		std::vector<_monster_id> kinds;
		for (int i = MT_NZOMBIE; i < NUM_MTYPES; i++) {
			const auto type = static_cast<_monster_id>(i);
			if (IsKindToBind(*MyPlayer, type) && IsLevelMonsterType(type))
				kinds.push_back(type);
		}
		if (!kinds.empty())
			onList.push_back(AddLevelMonsterType(kinds[GenerateRnd(static_cast<int>(kinds.size()))]));
	}
	if (place && !onList.empty() && ActiveMonsterCount + MostPack <= MaxMonsters - 10) {
		const size_t type = onList[GenerateRnd(static_cast<int>(onList.size()))];
		PlacePack(type, LeastPack + GenerateRnd(MostPack - LeastPack + 1));
	}
	SetRndSeed(dice);
}

bool IsLeftToBind(const Monster &monster, const Player &owner)
{
	return WeakSince[monster.getId()] < SparedTicks && CanBind(owner, monster) == BindResult::Ok
	    && LineClearMissile(owner.position.tile, monster.position.tile);
}

Monster *FindPrey(const Monster &minion, const Player &owner)
{
	Monster *nearest = nullptr;
	int distance = INT_MAX;
	std::vector<Monster *> onFoot;
	for (size_t i = 0; i < ActiveMonsterCount; i++) {
		Monster &monster = Monsters[ActiveMonsters[i]];
		const Point cell = monster.position.tile;
		if (monster.isPlayerMinion() || cell == GolemHoldingCell || !monster.isPossibleToHit() || (monster.flags & MFLAG_HIDDEN) != 0)
			continue;
		if (monster.ai == MonsterAIID::Gargoyle && (monster.flags & MFLAG_ALLOW_SPECIAL) != 0)
			continue; // still a statue
		if (!Ways::IsOnHisScreen(owner, cell))
			continue;
		if (!LineClearMissile(owner.position.tile, cell) && !LineClearMissile(minion.position.tile, cell))
			continue; // neither of them sees it
		if (IsLeftToBind(monster, owner))
			continue;
		const int cells = cell.WalkingDistance(minion.position.tile);
		if (cells >= 2 && !CanShootAt(minion, monster.position.future))
			onFoot.push_back(&monster);
		else if (cells < distance) {
			distance = cells;
			nearest = &monster;
		}
	}
	if (nearest != nullptr || onFoot.empty())
		return nearest;
	// the nearest may stand beyond a river of lava, or in the middle of its pack
	const Ways ways(minion, owner);
	for (Monster *monster : onFoot) {
		const int steps = ways.stepsBeside(monster->position.future);
		if (steps >= 0 && steps < distance) {
			distance = steps;
			nearest = monster;
		}
	}
	return nearest;
}

void MinionAi(Monster &minion)
{
	if (minion.position.tile == GolemHoldingCell || minion.mode != MonsterMode::Stand)
		return;
	const Player &owner = MinionOwner(minion);
	const Point home = owner.position.future;
	minion.activeForTicks = UINT8_MAX;

	if (minion.position.tile.WalkingDistance(home) > LeftBehind) {
		ComeBeside(minion, home);
		return;
	}
	if (Monster *prey = FindPrey(minion, owner); prey != nullptr) {
		Lost[minion.getId()] = 0;
		Strolls[minion.getId()] = {};
		if (IsBound(minion)) {
			FightBound(minion, *prey);
			return;
		}
		if (minion.position.tile.WalkingDistance(prey->position.future) < 2) {
			AttackMonster(minion, *prey);
			return;
		}
		if (WalkTowards(minion, prey->position.future, false))
			return;
	}
	minion.goal = MonsterGoal::Normal;
	Roam(minion, owner);
}

void MinionStrikes(const Monster &minion, int damage)
{
	if (IsPactMinion(minion))
		GiveLife(MinionOwner(minion), StolenByDemon(damage, Fury > 0));
}

} // namespace devilution
