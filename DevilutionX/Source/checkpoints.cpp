#include "checkpoints.hpp"

#include <algorithm>
#include <array>
#include <cstring>
#include <memory>

#include <fmt/format.h>

#include "checkpoint_place.hpp"
#include "control.h"
#include "cursor.h"
#include "diablo.h"
#include "effects.h"
#include "engine/random.hpp"
#include "gamemenu.h"
#include "init.h"
#include "inv.h"
#include "levels/trigs.h"
#include "lighting.h"
#include "loadsave.h"
#include "minitext.h"
#include "missiles.h"
#include "monster.h"
#include "objects.h"
#include "options.h"
#include "pact/pact_spells.hpp"
#include "player.h"
#include "plrmsg.h"
#include "quests.h"
#include "spells.h"
#include "stores.h"
#include "utils/endian_read.hpp"
#include "utils/endian_write.hpp"
#include "utils/language.h"
#ifdef _DEBUG
#include "engine/render_bridge.hpp"
#include "items.h"
#include "levels/themes.h"
#endif

namespace devilution {

namespace {

constexpr const char *PartName = "checkpoints";
constexpr uint32_t Version = 1;
constexpr int Difficulties = 3;
constexpr int DiabloLevel = 16;
/** On the empty grass before the places of the Town Portals (portal.cpp, WarpDrop). */
constexpr Point TownPlace { 60, 44 };
/** Things keep so many cells away, and so far he may stand from its middle and still be on it. */
constexpr int KeptAround = 2;
constexpr int Reach = 1;
/** What came to life in sight of it would be on him when he comes; as from the stairs, but not so far. */
constexpr int SightFromHere = 10;
/** Ticks a hero who stands somewhere else still counts as on his way: his order is in the queue. */
constexpr int Patience = 10;

/** Where a level of the running game has its own; the seed says that it is still this level. */
struct KeptPlace {
	uint32_t seed;
	uint8_t x;
	uint8_t y;
};

/** For each difficulty, a bit for each level. */
std::array<uint32_t, Difficulties> Found;
std::array<KeptPlace, NUMLEVELS> Places;

std::optional<Point> Here;
bool ComesForList;
int WaitedElsewhere;
bool ListOpen;
int SetOutFor = -1;

uint32_t &FoundNow()
{
	return Found[std::clamp<int>(sgGameInitInfo.nDifficulty, 0, Difficulties - 1)];
}

bool IsWayIn(const TriggerStruct &trigger)
{
	return IsAnyOf(trigger._tmsg, WM_DIABPREVLVL, WM_DIABTWARPUP);
}

bool IsFloorForIt(Point cell, bool hasThings)
{
	if (TileHasAny(dPiece[cell.x][cell.y], TileProperties::Solid) || dSpecial[cell.x][cell.y] != 0)
		return false;
	if (HasAnyOf(dFlags[cell.x][cell.y], DungeonFlag::Populated) || TileContainsSetPiece(cell))
		return false;
	return !hasThings || !IsObjectAtPosition(cell);
}

/** A closed door is no wall to a hero (the pieces of objects.cpp, AddL1Objs() to AddCryptObjects()). */
bool IsDoor(Point cell)
{
	const int piece = dPiece[cell.x][cell.y];
	switch (leveltype) {
	case DTYPE_CATHEDRAL:
		return IsAnyOf(piece, 43, 45, 50, 55, 213);
	case DTYPE_CATACOMBS:
		return IsAnyOf(piece, 12, 16, 540, 541);
	case DTYPE_CAVES:
		return IsAnyOf(piece, 530, 533);
	case DTYPE_CRYPT:
		return IsAnyOf(piece, 76, 79);
	default:
		return false;
	}
}

CheckpointMap MapOfLevel(bool hasThings)
{
	CheckpointMap map;
	map.seed = glSeedTbl[currlevel];
	for (int y = 0; y < CheckpointMap::Wide; y++) {
		for (int x = 0; x < CheckpointMap::Wide; x++) {
			const Point cell { x, y };
			if (!InDungeonBounds(cell))
				continue;
			const bool isDoor = IsDoor(cell);
			if (!isDoor && TileHasAny(dPiece[x][y], TileProperties::Solid))
				continue;
			map.walk[CheckpointMap::At(cell)] = 1;
			map.free[CheckpointMap::At(cell)] = !isDoor && IsFloorForIt(cell, hasThings) ? 1 : 0;
		}
	}
	for (int i = 0; i < numtrigs; i++) {
		// Level 15's way down is there only once Lazarus is dead: the place must not depend on it.
		if (currlevel == DiabloLevel - 1 && trigs[i]._tmsg == WM_DIABNEXTLVL)
			continue;
		map.stairs.push_back(trigs[i].position);
		if (IsWayIn(trigs[i]))
			map.in.push_back(trigs[i].position);
	}
	for (const Quest &quest : Quests) { // the way into a quest's own map is a stairs too
		if (quest._qlevel != currlevel || quest._qslvl == 0 || quest._qactive == QUEST_NOTAVAIL)
			continue;
		for (int y = quest.position.y - KeptAround; y <= quest.position.y + KeptAround; y++) {
			for (int x = quest.position.x - KeptAround; x <= quest.position.x + KeptAround; x++) {
				if (InDungeonBounds({ x, y }))
					map.free[CheckpointMap::At({ x, y })] = 0;
			}
		}
	}
	return map;
}

/** The place that was found the first time, if this is still the same level. */
std::optional<Point> KeptPlaceHere()
{
	const KeptPlace &kept = Places[currlevel];
	const Point cell { kept.x, kept.y };
	if (kept.x == 0 || kept.seed != glSeedTbl[currlevel] || !InDungeonBounds(cell) || TileHasAny(dPiece[cell.x][cell.y], TileProperties::Solid))
		return {};
	return cell;
}

bool IsHeroOnIt(const Player &player)
{
	return Here && player.position.tile.WalkingDistance(*Here) <= Reach;
}

bool IsScroll(const Item &item)
{
	return !item.isEmpty() && item.isScrollOf(SpellID::TownPortal);
}

int CountScrolls(const Player &player)
{
	return static_cast<int>(std::count_if(player.InvList, player.InvList + player._pNumInv, IsScroll)
	    + std::count_if(std::begin(player.SpdList), std::end(player.SpdList), IsScroll));
}

/** As the spell itself would be paid. */
void Pay(Player &player, CheckpointPrice kind)
{
	const SpellCastInfo before = player.executedSpell;
	player.executedSpell.spellId = SpellID::TownPortal;
	player.executedSpell.spellFrom = 0;
	switch (kind) {
	case CheckpointPrice::Mana:
		player.executedSpell.spellType = SpellType::Spell;
		break;
	case CheckpointPrice::Charge:
		player.executedSpell.spellType = SpellType::Charges;
		break;
	case CheckpointPrice::Scroll:
		player.executedSpell.spellType = SpellType::Scroll;
		break;
	default:
		return;
	}
	ConsumeSpell(player, SpellID::TownPortal);
	player.executedSpell = before;
}

void Wake()
{
	FoundNow() |= 1U << currlevel;
	PlaySfxLoc(LS_SENTINEL, *Here);
	EventPlrMsg(_("Checkpoint found"));
}

void SetOut(Player &player, int level)
{
	const CheckpointFee fee = CheckpointFeeOf(player);
	if (fee.kind == CheckpointPrice::Missing)
		return;
	Pay(player, fee.kind);
	CloseCheckpointList();
	PlaySfxLoc(LS_TELEPORT, player.position.tile);
	StartNewLvl(player, WM_DIABCHECKPOINT, level);
}

} // namespace

bool LevelHasCheckpoint(int level)
{
	if (!*sgOptions.Gameplay.checkpoints || gbIsMultiplayer || level < 0 || level == DiabloLevel)
		return false;
	if (gbIsSpawn)
		return level <= 2;
	return level < (gbIsHellfire ? NUMLEVELS : DiabloLevel);
}

std::optional<Point> CheckpointHere()
{
	return Here;
}

bool IsCheckpointActive(int level)
{
	return level == 0 || (level < NUMLEVELS && (FoundNow() & (1U << level)) != 0);
}

void ForgetCheckpointHere()
{
	Here = {};
	ComesForList = false;
	ListOpen = false;
	SetOutFor = -1;
}

void PlaceCheckpoint(bool isFinal)
{
	Here = {};
	if (setlevel || !LevelHasCheckpoint(currlevel))
		return;
	if (leveltype == DTYPE_TOWN) {
		Here = TownPlace;
		return;
	}
	Here = KeptPlaceHere();
	if (!Here) {
		const std::optional<CheckpointPlace> place = FindCheckpointPlace(MapOfLevel(isFinal));
		if (!place)
			return;
		Here = place->cell;
	}
	if (isFinal)
		Places[currlevel] = { glSeedTbl[currlevel], static_cast<uint8_t>(Here->x), static_cast<uint8_t>(Here->y) };
}

void ArriveAtCheckpoint()
{
	if (!Here || MyPlayer == nullptr)
		return;
	MyPlayer->position.tile = *Here; // SyncInitPlrPos() finds him another cell if somebody stands there
	ViewPosition = *Here;
	if (leveltype != DTYPE_TOWN)
		ChangeVisionXY(MyPlayer->getId(), *Here);
}

bool IsKeptForCheckpoint(Point cell)
{
	return Here && leveltype != DTYPE_TOWN && cell.WalkingDistance(*Here) <= KeptAround;
}

void MarkSightFromCheckpoint(bool on)
{
	if (!Here || leveltype == DTYPE_TOWN)
		return;
	if (on)
		DoVision(*Here, SightFromHere, MAP_EXP_NONE, false);
	else
		DoUnVision(*Here, SightFromHere);
}

void ProcessCheckpoint()
{
	Player &player = *MyPlayer;
	if (!Here || player._pLvlChanging || player._pmode == PM_NEWLVL)
		return;
	if (player._pHitPoints >> 6 <= 0 || !IsHeroOnIt(player)) {
		ListOpen = false;
		SetOutFor = -1;
		const bool stands = player._pmode == PM_STAND && player.walkpath[0] == WALK_NONE;
		WaitedElsewhere = stands ? WaitedElsewhere + 1 : 0;
		if (WaitedElsewhere > Patience)
			ComesForList = false;
		return;
	}
	WaitedElsewhere = 0;
	if (!IsCheckpointActive(currlevel))
		Wake();
	if (SetOutFor >= 0) {
		const int level = SetOutFor;
		SetOutFor = -1;
		if (LevelHasCheckpoint(level) && IsCheckpointActive(level) && level != currlevel)
			SetOut(player, level);
		return;
	}
	if (ComesForList && player._pmode == PM_STAND && player.walkpath[0] == WALK_NONE) {
		ComesForList = false;
		ListOpen = true;
	}
}

void CheckCheckpointUnderCursor()
{
	if (!Here || trigflag || ListOpen)
		return;
	const Displacement away = cursPosition - *Here;
	if (std::abs(away.deltaX) + std::abs(away.deltaY) > 1)
		return;
	trigflag = true;
	InfoString = _("Checkpoint");
	if (!IsCheckpointActive(currlevel))
		AddPanelString(_("Not active yet"));
	cursPosition = *Here;
}

bool IsHeroNearCheckpoint()
{
	return Here && !ListOpen && MyPlayer->position.tile.WalkingDistance(*Here) <= 2;
}

Point WalkToCheckpoint(Point cell)
{
	ComesForList = Here && cell == *Here;
	WaitedElsewhere = 0;
	if (!ComesForList || MyPlayer->position.tile == cell || PosOkPlayer(*MyPlayer, cell))
		return cell;
	for (const Direction side : { Direction::South, Direction::SouthWest, Direction::SouthEast, Direction::West, Direction::East, Direction::NorthWest, Direction::NorthEast, Direction::North }) {
		if (PosOkPlayer(*MyPlayer, cell + side))
			return cell + side;
	}
	return cell;
}

bool IsCheckpointListOpen()
{
	return ListOpen;
}

void CloseCheckpointList()
{
	ListOpen = false;
	ComesForList = false;
}

std::vector<CheckpointWay> CheckpointWays()
{
	std::vector<CheckpointWay> ways;
	for (int level = 0; level < NUMLEVELS; level++) {
		if (LevelHasCheckpoint(level))
			ways.push_back({ level, IsCheckpointActive(level), !setlevel && level == currlevel });
	}
	return ways;
}

CheckpointFee CheckpointFeeOf(const Player &player)
{
	if (*sgOptions.Gameplay.freeCheckpoints)
		return { CheckpointPrice::Free, 0, 0 };
	constexpr SpellID Portal = SpellID::TownPortal;
	const int left = player._pMana >> 6;
	const int amount = GetManaAmount(player, Portal) >> 6;
	if ((player._pMemSpells & GetSpellBitmask(Portal)) != 0 && player.GetSpellLevel(Portal) > 0 && MayCast(player, Portal) && left >= amount)
		return { CheckpointPrice::Mana, amount, left };
	const Item &staff = player.InvBody[INVLOC_HAND_LEFT];
	if (MayCast(player, Portal) && staff._itype == ItemType::Staff && staff._iSpell == Portal && staff._iCharges > 0)
		return { CheckpointPrice::Charge, 1, staff._iCharges };
	if (const int scrolls = CountScrolls(player); scrolls > 0)
		return { CheckpointPrice::Scroll, 1, scrolls };
	return { CheckpointPrice::Missing, 0, 0 };
}

void TravelToCheckpoint(int level)
{
	if (ListOpen)
		SetOutFor = level;
}

void SaveCheckpoints(SaveWriter &saveWriter)
{
	constexpr size_t OfPlace = sizeof(uint32_t) + 2;
	std::vector<uint8_t> part(sizeof(uint32_t) * (1 + Difficulties) + NUMLEVELS * OfPlace);
	uint8_t *data = part.data();
	WriteLE32(data, Version);
	data += sizeof(uint32_t);
	for (const uint32_t found : Found) {
		WriteLE32(data, found);
		data += sizeof(uint32_t);
	}
	for (const KeptPlace &place : Places) {
		WriteLE32(data, place.seed);
		data[4] = place.x;
		data[5] = place.y;
		data += OfPlace;
	}
	SavePart(saveWriter, PartName, part.data(), part.size());
}

void LoadCheckpoints(std::optional<SaveReader> archive)
{
	Found = {};
	Places = {};
	size_t size = 0;
	const std::unique_ptr<byte[]> part = archive ? ReadArchive(*archive, PartName, &size) : nullptr;
	constexpr size_t OfPlace = sizeof(uint32_t) + 2;
	if (part == nullptr || size < sizeof(uint32_t) * (1 + Difficulties) + NUMLEVELS * OfPlace)
		return;
	const auto *data = reinterpret_cast<const uint8_t *>(part.get());
	if (LoadLE32(data) != Version)
		return;
	data += sizeof(uint32_t);
	for (uint32_t &found : Found) {
		found = LoadLE32(data);
		data += sizeof(uint32_t);
	}
	for (KeptPlace &place : Places) {
		place = { LoadLE32(data), data[4], data[5] };
		data += OfPlace;
	}
}

#ifdef _DEBUG
void DevCreateLevel(); // diablo.cpp

namespace {

CheckpointTrial Trial;

} // namespace

void DevTryCheckpoints(int levels, bool isFurnished)
{
	Trial = {};
	Trial.leastSteps = INT16_MAX;
	const uint32_t seedBefore = glSeedTbl[currlevel];
	std::array<quest_state, MAXQUESTS> questsBefore;
	for (int i = 0; i < MAXQUESTS; i++)
		questsBefore[i] = Quests[i]._qactive;
	const KeptPlace placeBefore = Places[currlevel];
	for (int n = 0; n <= levels; n++) {
		const bool isLast = n == levels; // the level that was there
		glSeedTbl[currlevel] = isLast ? seedBefore : static_cast<uint32_t>(n) * 2654435761U + 12345;
		for (int i = 0; i < MAXQUESTS; i++) { // each of its quests is there in half of them
			if (isLast)
				Quests[i]._qactive = questsBefore[i];
			else if (Quests[i]._qlevel == currlevel)
				Quests[i]._qactive = ((n >> (i % 3)) & 1) != 0 ? QUEST_INIT : QUEST_NOTAVAIL;
		}
		ForgetCheckpointHere();
		DevCreateLevel();
		LoadLevelSOLData();
		SetRndSeed(glSeedTbl[currlevel]);
		memset(dObject, 0, sizeof(dObject));
		memset(dMonster, 0, sizeof(dMonster));
		InitThemes();
		SetRndSeed(glSeedTbl[currlevel]);
		HoldThemeRooms();
		const std::optional<CheckpointPlace> place = FindCheckpointPlace(MapOfLevel(false));
		Places[currlevel] = {};
		PlaceCheckpoint(true);
		if (isFurnished || isLast) {
			ActiveMonsterCount = 0;
			InitGolems();
			InitObjects();
			InitMonsters();
		}
		if (isLast)
			break;
		Trial.levels++;
		if (!place || !Here || *Here != place->cell) {
			Trial.without++;
			continue;
		}
		Trial.room[place->room]++;
		Trial.leastSteps = std::min(Trial.leastSteps, place->steps);
		if (!isFurnished)
			continue;
		for (int y = Here->y - 1; y <= Here->y + 1; y++) {
			for (int x = Here->x - 1; x <= Here->x + 1; x++) {
				if (dObject[x][y] != 0)
					Trial.covered++;
			}
		}
		for (size_t i = 0; i < ActiveMonsterCount; i++) {
			const Point cell = Monsters[ActiveMonsters[i]].position.tile;
			if (cell.x > 1 && cell.WalkingDistance(*Here) <= 3)
				Trial.crowded++;
		}
	}
	Places[currlevel] = placeBefore;
	SyncInitPlrPos(*MyPlayer);
}

CheckpointTrial DevCheckpointTrial()
{
	return Trial;
}

void DevOpenCheckpoints(bool isOpen)
{
	FoundNow() = isOpen ? ~0U : 0U;
}
#endif

} // namespace devilution
