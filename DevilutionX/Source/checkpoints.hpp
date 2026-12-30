/**
 * @file checkpoints.hpp
 *
 * A stone circle on every level and one in Town, and the ways between those the hero has found (plan item 155; owner, 2026-12-30).
 * What he found stays his, for each difficulty on its own, in new games too: the file "checkpoints" of his save. Nothing is written into the
 * levels, and with the setting off they are made as they always were.
 */
#pragma once

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

#include "engine/point.hpp"
#include "levels/gendung.h"
#include "pfile.h"

namespace devilution {

/** What the way costs. Missing: he has none of it, and the way is closed. */
enum class CheckpointPrice : uint8_t {
	Free,
	Mana,
	Charge,
	Scroll,
	Missing,
};

struct CheckpointFee {
	CheckpointPrice kind;
	/** Points of mana, else 1. */
	int amount;
	/** What he has of it. */
	int left;
};

struct CheckpointWay {
	/** 0: Town. */
	int level;
	bool isActive;
	bool isHere;
};

/** @brief Whether this level of this game has one: not Diablo's, no quest map, and only levels the game has. */
bool LevelHasCheckpoint(int level);

/** @brief Its middle on the level that is shown. */
std::optional<Point> CheckpointHere();
bool IsCheckpointActive(int level);

/** @brief Before a level is made or loaded: there is none yet. */
void ForgetCheckpointHere();
/**
 * @brief Finds its place on the level that is now there, always the same for the same level.
 * @param isFinal the things that stand on the level are there; false while a saved game is still being read
 */
void PlaceCheckpoint(bool isFinal);
/** @brief The hero came by one: he stands on it. */
void ArriveAtCheckpoint();
/** @brief Nothing of a new level may lie here. */
bool IsKeptForCheckpoint(Point cell);

/** @brief While what it sees is marked, no monster is placed there (monster.cpp, MarkSightFromStairs()). */
void MarkSightFromCheckpoint(bool on);

/** @brief Every tick: wakes it when the hero is there, opens the list when he came for it, sends him on his way. */
void ProcessCheckpoint();
/** @brief Under the mouse, or beside a hero who is led by a pad: its name, and cursPosition is its middle. */
void CheckCheckpointUnderCursor();
/** @brief Two steps from it or on it: a button leads him there. */
bool IsHeroNearCheckpoint();
/** @brief The hero is sent to this cell. On the circle: he comes for the list. Returns where he can go, if somebody stands on it. */
Point WalkToCheckpoint(Point cell);

bool IsCheckpointListOpen();
void CloseCheckpointList();
std::vector<CheckpointWay> CheckpointWays();
CheckpointFee CheckpointFeeOf(const Player &player);
/** @brief He chose this one in the list. */
void TravelToCheckpoint(int level);

void SaveCheckpoints(SaveWriter &saveWriter);
void LoadCheckpoints(std::optional<SaveReader> archive);

#ifdef _DEBUG
/** How the places of many levels of the kind that is loaded came out. For tests. */
struct CheckpointTrial {
	int levels;
	int without;
	/** By how many cells round it are free: none, one, two. */
	int room[3];
	/** With things and monsters on the level: something lay on it, a monster began beside it. */
	int covered;
	int crowded;
	int leastSteps;
};
void DevTryCheckpoints(int levels, bool isFurnished);
CheckpointTrial DevCheckpointTrial();
/** Every level of this difficulty is open, or none. */
void DevOpenCheckpoints(bool isOpen);
#endif

} // namespace devilution
