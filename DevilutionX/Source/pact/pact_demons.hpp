/**
 * @file pact/pact_demons.hpp
 *
 * The Warlock's demons (plan item 105): his own one, which comes along everywhere but to Town, and those he has bound, which
 * fight for him until they die or he lets them go. They stay behind when he leaves their level and are his again when he comes
 * back (plan item 163). His own lives in the first place of the monsters, where the Golem of the other classes is, so he can
 * have no Golem; a bound one keeps the place it had as his enemy.
 */
#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

#include "engine/clx_sprite.hpp"
#include "engine/point.hpp"
#include "monster.h"

namespace devilution {

struct Player;

/** Its pictures stand behind those of the level's monsters, whose list and dice know nothing of it. */
constexpr size_t PactMonsterType = MaxLvlMTypes;

/** A freshly loaded sprite in the colour of all that is his. */
void PaintDarkRed(ClxSpriteListOrSheet sprites);

/** The hero of this game is a Warlock. */
bool IsWarlockGame();

/** His own demon lives, on this level or waiting outside of Town. */
bool HasDemon(const Player &player);

/** The one that is always his: it has no corpse, does not stagger and waits for him outside of Town. */
bool IsOwnDemon(const Monster &monster);

/** What fights for him, his own demon or a bound one: led by MinionAi(), its blows give him life, it and he do not hurt each other. */
bool IsPactMinion(const Monster &monster);

/** The Fallen, the Horned Demon and its kin, the Necromorb and the Firebat are animals, but to a Warlock they are demons as well. */
bool IsDemonFor(const Player &player, _monster_id type);
bool IsDemonFor(const Player &player, const Monster &monster);

/** The player a monster with MFLAG_GOLEM fights for. */
Player &MinionOwner(const Monster &monster);

/** For a new hero: alive and well. */
void NewDemon();

/** For the save. Life in 1/64 points; more than it can have means all of it. */
struct DemonState {
	bool alive;
	int life;
};
DemonState GetDemonState();
void SetDemonState(DemonState state);

/** What he sees of it: life, most life, shape (0 to 2). */
struct DemonView {
	bool here; // on this level
	int life;
	int maxLife;
	int stage;
};
DemonView ViewDemon(const Player &player);

/** The end of loading a level, after the last throw of its dice. */
void DemonEntersLevel(bool fromSave);
/** The end of loading a game: the monsters are those of the save. */
void DemonAfterLoad();
/** Before he leaves a level: his own is gone from it, no corpse, no death. */
void PutDemonAway();
/** Once in every tick of the game. */
void ProcessPact();
/** He has reached a new level: more life for it, at once. */
void DemonGrows();
/** One of the monsters dies: if it was his, the life it held is his again. */
void DemonDied(Monster &demon);

/** One of his stands idle on `cell` and would let him through, so that it never locks him in. */
bool LetsPass(const Player &player, Point cell);
/** He steps on `cell`: the one that stands there takes the one he leaves. */
void StepAside(const Player &player, Point cell);

/** Bind on a free cell: it comes there, back from the dead for a tenth of his life. */
void CallDemon(Player &player, Point position);

enum class BindResult : uint8_t {
	Ok,
	NotADemon,
	TooStrong, // yet
	NoPlace,   // he has as many as he can
	Never,     // it has a name, it talks or it is his already
	NotNow,    // hidden, in stone, dying
};
BindResult CanBind(const Player &player, const Monster &monster);
void BindMonster(Player &player, Monster &monster);
/** The one way a bond ends. `enemyAgain`: alive and hostile; else it is dying. */
void FreeMonster(Player &player, Monster &monster, bool enemyAgain);
/** Before he leaves a level: its file knows only common monsters and his life is free, but the bond is remembered. */
void LeaveBoundBehind();
int BoundCount();
/** The bound ones by their places among the monsters; for the save too. */
const std::vector<int> &BoundDemons();
void SetBoundDemons(std::vector<int> places);

/** One that waits for him on a level he has left. */
struct LeftDemon {
	uint8_t level; // LeftOnSetLevel is added for a quest's level
	uint8_t place; // among its monsters
	uint16_t type; // whether it is still the same
};
constexpr uint8_t LeftOnSetLevel = 0x80;
/** For the save. */
const std::vector<LeftDemon> &LeftDemons();
void SetLeftDemons(std::vector<LeftDemon> left);

/** The key or button for Bind goes down: over this monster, -1 for none. It may have walked on before the spell is cast. */
void AimBind(int monsterId);
/** His movement for it begins: what was aimed at last is what it is for. The next press may come before it ends. */
void StartBind();
/**
 * Bind is cast: on an enemy, on one that was bound already when he aimed at it, to let it go, or on a free cell to call his
 * own demon there. While that one is dead, whatever is no demon is as good as a free cell.
 */
void CastBind(Player &player, Point position);
/** The nearest he sees that could be bound now, or -1. */
int NearestToBind(const Player &player);

/** The bound one nearest to the cell, nullptr if he has none. */
Monster *NearestBound(Point cell);

/** One of his demons is on this level. */
bool HasMinionHere(const Player &player);

/** Demonic Fury: his demons strike half as fast again, and harder: how much says the spell's level. A second one starts anew; it ends with the level. */
void StartFury(Player &player, int ticks, int spellLevel);
bool FuryActive(const Player &player);
/** Ticks that are left. */
int FuryLeft();
/** What the fury that is on makes of a blow, of a demon's and of his own with a flail. */
int DamageInFury(int damage);
/** This one's blow gets a second step in this tick. */
bool FuryHurries(const Monster &monster);
/** What a blow or shot of `damage` by this monster really does. */
int FuryDamage(const Monster &monster, int damage);

/** He and his own demon change places, in one step. False if they cannot: then nothing has happened. */
bool ChangePlaces(Player &player);

/**
 * A random level on which the dice put no demon he could bind gets one kind more of those that live at its depth, and a pack
 * of it. For no other class, and the rest of the level stays what it was. `place` is false on a level he has been on.
 */
void AddDemonPack(bool place);

/**
 * The enemy it goes for, on what a phone shows of his surroundings: seen by him or by itself, and the nearest of those it can get at;
 * nullptr if there is none. One that he could bind is left alone for a few seconds.
 */
Monster *FindPrey(const Monster &minion, const Player &owner);

/** Weak, in his sight and not for long: his demons leave it alone, so that he can bind it. */
bool IsLeftToBind(const Monster &monster, const Player &owner);
void MinionAi(Monster &minion);
/** A blow of `damage` has hit an enemy. */
void MinionStrikes(const Monster &minion, int damage);

} // namespace devilution
