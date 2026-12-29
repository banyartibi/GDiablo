/**
 * @file diablo_end.cpp
 *
 * Implementation of Diablo's end in a single player game.
 */
#include "diablo_end.hpp"

#include <algorithm>
#include <array>
#include <iterator>
#include <limits>
#include <optional>

#include "controls/touch_items.h"
#include "diablo.h"
#include "diablo_end_rules.hpp"
#include "effects.h"
#include "engine/path.h"
#include "engine/random.hpp"
#include "engine/render_bridge.hpp"
#include "error.h"
#include "itemdat.h"
#include "leave_save.h"
#include "levels/gendung.h"
#include "levels/trigs.h"
#include "lighting.h"
#include "loadsave.h"
#include "menu.h"
#include "missiles.h"
#include "monster.h"
#include "multi.h"
#include "objects.h"
#include "pact/pact_books.hpp"
#include "pact/pact_spells.hpp"
#include "pact/pact_weapons.hpp"
#include "pfile.h"
#include "player.h"
#include "quests.h"
#include "spells.h"
#include "utils/language.h"

namespace devilution {

namespace {

/** The hero has been away from the portal since the game was saved in it: loaded there, he is not sent off at once. */
bool PortalArmed = false;

/** Where he stands; his quest's own level is 15, with the gate to him. */
constexpr int DiabloLevel = 16;

/** Attributes he may still have to gain for what falls. */
constexpr int Reach = 10;

struct Attributes {
	int strength;
	int magic;
	int dexterity;
	int vitality;
};

Attributes HighestOf(const Player &player)
{
	return { player.GetMaximumAttributeValue(CharacterAttribute::Strength), player.GetMaximumAttributeValue(CharacterAttribute::Magic),
		player.GetMaximumAttributeValue(CharacterAttribute::Dexterity), player.GetMaximumAttributeValue(CharacterAttribute::Vitality) };
}

Attributes InReachOf(const Player &player)
{
	const Attributes most = HighestOf(player);
	const auto soon = [](int now, int most) { return std::max(now, std::min(now + Reach, most)); };
	return { soon(player._pStrength, most.strength), soon(player._pMagic, most.magic), soon(player._pDexterity, most.dexterity), soon(player._pVitality, most.vitality) };
}

bool Fits(const Player &player, const Item &item, const Attributes &has)
{
	return MayHold(player, item) && MeetsNeeds(player, item, has.strength, has.magic, has.dexterity, has.vitality);
}

/** What the hero's file and a new game build again from the seed: the same way as RecreateItem() will. */
Item Rolled(const Player &player, _item_indexes idx, int level, uint16_t uper)
{
	Item item = {};
	// CF_UNIQUE: the unique items found before do not change what the dice give.
	RecreateItem(player, item, idx, static_cast<uint16_t>(level | CF_ONLYGOOD | CF_UNIQUE | uper), AdvanceRndSeed(), 0, gbIsHellfire);
	return item;
}

template <typename Wanted>
std::vector<Item> KindsOf(Wanted wanted)
{
	std::vector<Item> kinds;
	for (int i = IDI_GOLD; i <= IDI_LAST; i++) {
		if (!IsItemAvailable(i) || AllItemsList[i].iRnd == IDROP_NEVER)
			continue;
		Item item;
		InitializeItem(item, static_cast<_item_indexes>(i));
		if (wanted(item))
			kinds.push_back(item);
	}
	return kinds;
}

int BaseLevel(const Item &item)
{
	return AllItemsList[item.IDidx].iMinMLvl;
}

/** The best kind that he can carry now or soon; when there is none, the one that asks for the least. */
std::optional<Item> BestKind(const Player &player, const std::vector<Item> &kinds)
{
	const Attributes has = InReachOf(player);
	const Item *best = nullptr;
	for (const Item &kind : kinds) {
		if (Fits(player, kind, has) && (best == nullptr || BaseLevel(kind) >= BaseLevel(*best)))
			best = &kind;
	}
	if (best == nullptr && !kinds.empty())
		best = &*std::min_element(kinds.begin(), kinds.end(), [](const Item &a, const Item &b) { return BaseLevel(a) < BaseLevel(b); });
	return best == nullptr ? std::nullopt : std::optional<Item>(*best);
}

/** A magic item of this kind: the most precious of many. The spell in a staff is one that he can cast. */
Item BestMagic(const Player &player, const Item &kind, const EndLoot &loot)
{
	const Attributes has = InReachOf(player);
	const bool canBeHis = Fits(player, kind, has);
	Item best = {};
	for (int roll = 0, tries = 0; roll < loot.rolls && tries < 1000; tries++) {
		const Item item = Rolled(player, kind.IDidx, loot.itemLevel, CF_UPER1);
		if (item._iMagical != ITEM_QUALITY_MAGIC || !MayCast(player, item._iSpell) || (canBeHis && !Fits(player, item, has)))
			continue;
		roll++;
		if (best.isEmpty() || item._iIvalue > best._iIvalue)
			best = item;
	}
	return best;
}

bool IsHisWeapon(const Player &player, const Item &item)
{
	if (item._iClass != ICLASS_WEAPON)
		return false;
	switch (player._pClass) {
	case HeroClass::Warrior:
	case HeroClass::Barbarian:
		return IsAnyOf(item._itype, ItemType::Sword, ItemType::Axe, ItemType::Mace);
	case HeroClass::Rogue:
		return item._itype == ItemType::Bow;
	case HeroClass::Bard:
		return item._itype == ItemType::Sword;
	case HeroClass::Warlock:
		return item._itype == ItemType::Staff || IsFlail(item);
	default:
		return item._itype == ItemType::Staff;
	}
}

/** Of the kind he fights with now, when that is one of his class; else the class's first. */
Item WeaponFor(const Player &player, const EndLoot &loot)
{
	const Item *held = nullptr;
	for (const int hand : { INVLOC_HAND_RIGHT, INVLOC_HAND_LEFT }) {
		if (!player.InvBody[hand].isEmpty() && IsHisWeapon(player, player.InvBody[hand]))
			held = &player.InvBody[hand];
	}
	const ItemType first = player._pClass == HeroClass::Barbarian ? ItemType::Axe : player._pClass == HeroClass::Warlock ? ItemType::Staff : ItemType::None;
	const auto kinds = KindsOf([&](const Item &item) {
		if (!IsHisWeapon(player, item))
			return false;
		if (held != nullptr)
			return item._itype == held->_itype && item._iLoc == held->_iLoc && IsFlail(item) == IsFlail(*held);
		return first == ItemType::None ? IsAnyOf(item._itype, ItemType::Sword, ItemType::Bow, ItemType::Staff) : item._itype == first;
	});
	const std::optional<Item> kind = BestKind(player, kinds);
	return kind ? BestMagic(player, *kind, loot) : Item {};
}

Item ArmorFor(const Player &player, const EndLoot &loot)
{
	const auto kinds = KindsOf([&player](const Item &item) {
		// Heavy armor takes from a Monk what he can do without.
		return IsAnyOf(item._itype, ItemType::LightArmor, ItemType::MediumArmor) || (item._itype == ItemType::HeavyArmor && player._pClass != HeroClass::Monk);
	});
	const std::optional<Item> kind = BestKind(player, kinds);
	return kind ? BestMagic(player, *kind, loot) : Item {};
}

Item JewelFor(const Player &player, const EndLoot &loot)
{
	const ItemType type = FlipCoin() ? ItemType::Ring : ItemType::Amulet;
	const std::optional<Item> kind = BestKind(player, KindsOf([type](const Item &item) { return item._itype == type; }));
	return kind ? BestMagic(player, *kind, loot) : Item {};
}

/** The strongest spells that a class learns from books. */
std::vector<SpellID> StrongSpells(HeroClass heroClass)
{
	switch (heroClass) {
	case HeroClass::Warrior:
		return { SpellID::StoneCurse, SpellID::ManaShield, SpellID::Fireball };
	case HeroClass::Rogue:
		return { SpellID::BloodStar, SpellID::Guardian, SpellID::ChainLightning, SpellID::StoneCurse };
	case HeroClass::Sorcerer:
		return { SpellID::Apocalypse, SpellID::Nova, SpellID::Teleport, SpellID::BloodStar };
	case HeroClass::Monk:
		return { SpellID::BloodStar, SpellID::Guardian, SpellID::StoneCurse };
	case HeroClass::Bard:
		return { SpellID::Teleport, SpellID::Nova, SpellID::BloodStar };
	case HeroClass::Warlock:
		return { SpellID::DoomSerpents, SpellID::BloodRitual, SpellID::DemonicFury, SpellID::BloodStar };
	default:
		return {}; // a Barbarian reads nothing
	}
}

Item BookOf(const Player &player, SpellID spell)
{
	constexpr int Level = 40; // the book of Apocalypse asks for the most, 19, and a book's spell is rolled at half its level
	for (int i = IDI_PACTBOOK1; i <= IDI_PACTBOOK5; i++) {
		if (AllItemsList[i].iSpell == spell)
			return Rolled(player, static_cast<_item_indexes>(i), Level, CF_UPER1);
	}
	const auto kinds = KindsOf([](const Item &item) { return item._iMiscId == IMISC_BOOK; });
	for (int tries = 0; !kinds.empty() && tries < 5000; tries++) {
		const Item item = Rolled(player, kinds.front().IDidx, Level, CF_UPER1);
		if (item._iSpell == spell)
			return item;
	}
	return {};
}

/** One that he can read, if there is such a one, and that still teaches him. */
Item BookFor(const Player &player)
{
	std::vector<Item> books;
	for (const SpellID spell : StrongSpells(player._pClass)) {
		if (player._pSplLvl[static_cast<int8_t>(spell)] >= MaxSpellLevel)
			continue;
		Item book = BookOf(player, spell);
		if (book.isEmpty())
			continue;
		book.updateRequiredStatsCacheForPlayer(player);
		books.push_back(book);
	}
	for (const Attributes &has : { InReachOf(player), HighestOf(player) }) {
		std::vector<Item> readable;
		std::copy_if(books.begin(), books.end(), std::back_inserter(readable), [&](const Item &book) { return Fits(player, book, has); });
		if (!readable.empty())
			return readable[GenerateRnd(static_cast<int>(readable.size()))];
	}
	return books.empty() ? Item {} : books[GenerateRnd(static_cast<int>(books.size()))];
}

struct UniqueKind {
	int uid;
	int level;
	_item_indexes idx;
};

/** All that may fall: no quest's reward (their base items are never dropped), what he can use, and what stays itself in his file. */
std::vector<UniqueKind> UniquesFor(const Player &player, const EndLoot &loot)
{
	std::vector<UniqueKind> found;
	const Attributes has = HighestOf(player);
	for (const Item &kind : KindsOf([](const Item &item) { return AllItemsList[item.IDidx].iItemId != UITYPE_NONE; })) {
		std::vector<int> uids;
		std::vector<int> levels;
		for (int uid = 0; UniqueItems[uid].UIItemId != UITYPE_INVALID && IsUniqueAvailable(uid); uid++) {
			if (UniqueItems[uid].UIItemId == AllItemsList[kind.IDidx].iItemId) {
				uids.push_back(uid);
				levels.push_back(UniqueItems[uid].UIMinLvl);
			}
		}
		Item unique = kind;
		unique._iMagical = ITEM_QUALITY_UNIQUE; // a Warlock may hold more of them than of the common ones
		if (!Fits(player, unique, has))
			continue;
		for (size_t i = 0; i < uids.size(); i++) {
			const int level = UniqueLevel(levels, static_cast<int>(i));
			const bool listed = std::any_of(found.begin(), found.end(), [&](const UniqueKind &other) { return other.uid == uids[i]; });
			if (level > 0 && !listed && levels[i] >= loot.uniqueFrom && levels[i] <= loot.uniqueTo)
				found.push_back({ uids[i], level, kind.IDidx });
		}
	}
	return found;
}

Item UniqueFor(const Player &player, const EndLoot &loot, const std::array<bool, std::size(UniqueItemFlags)> &hasSeen)
{
	const std::vector<UniqueKind> all = UniquesFor(player, loot);
	std::vector<UniqueKind> unseen;
	std::copy_if(all.begin(), all.end(), std::back_inserter(unseen), [&hasSeen](const UniqueKind &kind) { return !hasSeen[kind.uid]; });
	std::vector<UniqueKind> choice = unseen.empty() ? all : unseen;
	while (!choice.empty()) {
		const int chosen = GenerateRnd(static_cast<int>(choice.size()));
		const UniqueKind kind = choice[chosen];
		choice.erase(choice.begin() + chosen);
		for (int tries = 0; tries < 5000; tries++) {
			const Item item = Rolled(player, kind.idx, kind.level, CF_UPER15);
			if (item._iMagical != ITEM_QUALITY_UNIQUE || item._iUid != kind.uid)
				continue;
			if (Fits(player, item, HighestOf(player)))
				return item;
			break; // its powers changed what it asks for, or the hands it takes
		}
	}
	return {};
}

Item PlainItem(_item_indexes idx)
{
	Item item;
	InitializeItem(item, idx);
	item._iSeed = AdvanceRndSeed();
	return item;
}

bool IsNearStairs(Point cell, int steps)
{
	return std::any_of(trigs, trigs + numtrigs, [cell, steps](const TriggerStruct &stairs) { return stairs.position.WalkingDistance(cell) < steps; });
}

/** A few steps on foot: not behind the thin wall that the light goes round, and not over the stairs, which would take him away. */
bool IsShortWalk(Point from, Point to, int steps)
{
	if (from == to)
		return true;
	int8_t path[MaxPathLength];
	const int length = FindPath([](Point cell) { return IsTileWalkable(cell) && !IsNearStairs(cell, 1); }, from, to, path);
	return length > 0 && length <= steps;
}

/** Where the way to what Diablo leaves is counted from: the hero, or the body when he struck from afar. */
Point WayBegins(Point body)
{
	const Point hero = MyPlayer->position.tile;
	return hero.WalkingDistance(body) <= 2 ? hero : body;
}

/** Round Diablo's body, where the hero can pick it up at once. */
Point PlaceForItem(Point position)
{
	constexpr int Steps = 6;
	const Point start = WayBegins(position);
	const auto isFree = [start](Point cell) { return ItemSpaceOk(cell) && !IsNearStairs(cell, 1) && IsShortWalk(start, cell, Steps); };
	const auto isAlone = [&isFree](Point cell) { // so that one name does not cover the next
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				const Point beside = cell + Displacement { x, y };
				if (InDungeonBounds(beside) && dItem[beside.x][beside.y] != 0)
					return false;
			}
		}
		return isFree(cell);
	};
	std::optional<Point> place = FindClosestValidPosition(isAlone, position, 1, Steps);
	if (!place)
		place = FindClosestValidPosition(isFree, position, 1, Steps);
	return place ? *place : GetSuperItemLoc(position);
}

/** Some steps away, so that nobody walks into it while he gathers what lies there, with room around it. */
Point PlaceForPortal(Point position)
{
	constexpr int Steps = 10;
	const Point start = WayBegins(position);
	const auto isFree = [position](Point cell) {
		return InDungeonBounds(cell) && !IsNearStairs(cell, 3) && dTransVal[cell.x][cell.y] == dTransVal[position.x][position.y] && ItemSpaceOk(cell);
	};
	const auto hasRoom = [&isFree, start](Point cell) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				if (!isFree(cell + Displacement { x, y }))
					return false;
			}
		}
		return IsShortWalk(start, cell, Steps);
	};
	std::optional<Point> place = FindClosestValidPosition(hasRoom, position, 4, Steps);
	if (!place) // in a narrow place it may stand at a wall
		place = FindClosestValidPosition([&](Point cell) { return isFree(cell) && IsShortWalk(start, cell, Steps); }, position, 2, Steps);
	if (!place)
		place = FindClosestValidPosition(isFree, position, 2, 18);
	return place.value_or(position);
}

bool IsHeroDead()
{
	return MyPlayerIsDead || MyPlayer->_pmode == PM_DEATH || (MyPlayer->_pHitPoints >> 6) <= 0;
}

/** His game as it stands here: "Continue" brings him back to this place. */
void SaveVictory()
{
	if (StowHeldItem(/*onFloor=*/false) != ItemAnswer::Done)
		StowHeldItem(/*onFloor=*/true);
	SaveGame();
	ForgetLeaveCopy(gSaveNumber);
}

} // namespace

std::vector<Item> EndLootFor(const Player &player, int difficulty)
{
	const EndLoot &loot = EndLootOf(difficulty);
	std::array<bool, std::size(UniqueItemFlags)> seen;
	std::copy(std::begin(UniqueItemFlags), std::end(UniqueItemFlags), seen.begin());

	std::vector<Item> items { BookFor(player), WeaponFor(player, loot), ArmorFor(player, loot), JewelFor(player, loot), UniqueFor(player, loot, seen) };
	const Item unique = items.back();
	const bool reads = !items.front().isEmpty();
	items.erase(std::remove_if(items.begin(), items.end(), [](const Item &item) { return item.isEmpty(); }), items.end());

	std::copy(seen.begin(), seen.end(), std::begin(UniqueItemFlags)); // the dice that were thrown away found nothing
	if (!unique.isEmpty())
		UniqueItemFlags[unique._iUid] = true;

	for (int i = 0; i < loot.elixirs + (reads ? 0 : 1); i++)
		items.push_back(PlainItem(IDI_SPECELIX));
	for (int i = 0; i < loot.goldPiles; i++) {
		Item gold = PlainItem(IDI_GOLD);
		gold._ivalue = GOLD_MAX_LIMIT;
		SetPlrHandGoldCurs(gold);
		items.push_back(gold);
	}
	for (Item &item : items)
		item._iIdentified = item._iMagical != ITEM_QUALITY_NORMAL;
	return items;
}

void DiabloHasFallen()
{
	Quests[Q_DIABLO]._qvar1 = 0; // where the portal will be
	Quests[Q_DIABLO]._qvar2 = 0;
	pfile_write_rank(gSaveNumber, MyPlayer->pDiabloKillLevel);
	for (Missile &missile : Missiles) {
		if (missile._micaster != TARGET_MONSTERS && IsNoneOf(missile._mitype, MissileID::TownPortal, MissileID::RedPortal)) {
			missile._miDelFlag = true;
			AddUnLight(missile._mlid);
		}
	}
}

void EndDiabloScene(Point position)
{
	if (IsHeroDead()) { // he died with him: the end of 1996, and the victory is already in his file
		PrepDoEnding();
		return;
	}
	gbProcessPlayers = true;
	ViewPosition = MyPlayer->position.tile;
	for (Item &item : EndLootFor(*MyPlayer, sgGameInitInfo.nDifficulty)) {
		if (ActiveItemCount >= MAXITEMS)
			break;
		const bool identified = item._iIdentified;
		SetupItem(item); // it falls, with its sound
		item._iIdentified = identified;
		PlaceItemInWorld(std::move(item), PlaceForItem(position));
	}
	const Point portal = PlaceForPortal(position);
	Quests[Q_DIABLO]._qvar1 = static_cast<uint8_t>(portal.x);
	Quests[Q_DIABLO]._qvar2 = static_cast<uint8_t>(portal.y);
	PlaySfxLoc(IS_CAST6, portal);
	InitDiabloMsg(_("Diablo is dead! The red portal ends your quest."), 8000);
}

void CheckRedPortal()
{
	const Quest &quest = Quests[Q_DIABLO];
	if (gbIsMultiplayer || setlevel || currlevel != DiabloLevel || quest._qactive != QUEST_DONE || quest._qvar1 == 0)
		return;
	const Point portal { quest._qvar1, quest._qvar2 };
	const bool isThere = std::any_of(Missiles.begin(), Missiles.end(), [portal](const Missile &missile) { return missile._mitype == MissileID::RedPortal && missile.position.tile == portal; });
	if (!isThere)
		AddMissile(portal, portal, Direction::South, MissileID::RedPortal, TARGET_MONSTERS, MyPlayerId, 0, 0);

	if (MyPlayer->position.tile != portal) {
		PortalArmed = true;
		return;
	}
	if (!PortalArmed || MyPlayer->_pmode != PM_STAND || IsHeroDead())
		return;
	PortalArmed = false;
	SaveVictory();
	sgbSaveSoundOn = gbSoundOn;
	PrepDoEnding();
}

} // namespace devilution
