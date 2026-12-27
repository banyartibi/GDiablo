/**
 * @file touch_items.cpp
 *
 * Implementation of items without a pointer. The engine's own cut and paste do the work (inv.cpp, qol/stash.cpp); this file
 * runs both in one go, finds a place for what was in the way, and puts everything back if that does not work out.
 */
#include "controls/touch_items.h"

#include <algorithm>
#include <array>
#include <optional>
#include <utility>

#include "control.h"
#include "controls/plrctrls.h"
#include "cursor.h"
#include "inv.h"
#include "items.h"
#include "player.h"
#include "qol/stash.h"

namespace devilution {

namespace {

constexpr int BagWidth = 10;
constexpr int BagHeight = 4;
constexpr int StashSide = 10;

/** Marks the item in the hand while the engine pastes it: still marked afterwards means it was refused. */
constexpr Point InHand { -1, -1 };

/** All that an action may move, to put it back. */
class Belongings {
public:
	Belongings(const Player &player, bool withStash)
	    : count_(player._pNumInv)
	    , gold_(player._pGold)
	    , held_(player.HoldItem)
	{
		std::copy(std::begin(player.InvBody), std::end(player.InvBody), body_.begin());
		std::copy(std::begin(player.InvList), std::end(player.InvList), bag_.begin());
		std::copy(std::begin(player.InvGrid), std::end(player.InvGrid), grid_.begin());
		std::copy(std::begin(player.SpdList), std::end(player.SpdList), belt_.begin());
		if (withStash)
			stash_ = Stash;
	}

	void PutBack(Player &player)
	{
		std::copy(body_.begin(), body_.end(), std::begin(player.InvBody));
		std::copy(bag_.begin(), bag_.end(), std::begin(player.InvList));
		std::copy(grid_.begin(), grid_.end(), std::begin(player.InvGrid));
		std::copy(belt_.begin(), belt_.end(), std::begin(player.SpdList));
		player._pNumInv = count_;
		player._pGold = gold_;
		player.HoldItem = held_;
		if (stash_)
			Stash = *std::move(stash_);
	}

private:
	std::array<Item, NUM_INVLOC> body_;
	std::array<Item, InventoryGridCells> bag_;
	std::array<int8_t, InventoryGridCells> grid_;
	std::array<Item, MaxBeltItems> belt_;
	int count_;
	int gold_;
	Item held_;
	std::optional<StashStruct> stash_;
};

/** Index into InvList of what lies on a cell of the bag, or -1. */
int BagItemAt(const Player &player, int cell)
{
	if (cell < 0 || cell >= InventoryGridCells || player.InvGrid[cell] == 0)
		return -1;
	return std::abs(player.InvGrid[cell]) - 1;
}

/** Top left cell of an item in the bag. */
int BagOrigin(const Player &player, int item)
{
	for (int cell = 0; cell < InventoryGridCells; cell++) {
		if (std::abs(player.InvGrid[cell]) - 1 == item)
			return cell;
	}
	return -1;
}

const Item *ItemAt(const Player &player, ItemPlace place, int index)
{
	switch (place) {
	case ItemPlace::Body:
		return index >= INVLOC_HEAD && index < NUM_INVLOC && !player.InvBody[index].isEmpty() ? &player.InvBody[index] : nullptr;
	case ItemPlace::Bag: {
		const int item = BagItemAt(player, index);
		return item >= 0 ? &player.InvList[item] : nullptr;
	}
	case ItemPlace::Belt:
		return index >= 0 && index < MaxBeltItems && !player.SpdList[index].isEmpty() ? &player.SpdList[index] : nullptr;
	case ItemPlace::Stash: {
		if (!IsStashOpen || index < 0 || index >= StashSide * StashSide)
			return nullptr;
		const StashStruct::StashCell item = Stash.GetItemIdAtPosition({ index % StashSide, index / StashSide });
		return item != StashStruct::EmptyCell ? &Stash.stashList[item] : nullptr;
	}
	}
	return nullptr;
}

/** Takes an item into the hand. Returns the top left cell it lay on, or its slot. */
int TakeUp(Player &player, ItemPlace place, int index)
{
	player.HoldItem = *ItemAt(player, place, index);
	int origin = index;
	switch (place) {
	case ItemPlace::Body:
		RemoveEquipment(player, static_cast<inv_body_loc>(index), false);
		break;
	case ItemPlace::Bag: {
		const int item = BagItemAt(player, index);
		origin = BagOrigin(player, item);
		player.RemoveInvItem(item, false);
		break;
	}
	case ItemPlace::Belt:
		player.RemoveSpdBarItem(index);
		break;
	case ItemPlace::Stash: {
		const Point anchor = player.HoldItem.position; // bottom left
		origin = (anchor.y - GetInventorySize(player.HoldItem).height + 1) * StashSide + anchor.x;
		Stash.RemoveStashItem(Stash.GetItemIdAtPosition({ index % StashSide, index / StashSide }));
		break;
	}
	}
	player.HoldItem.position = InHand;
	CalcPlrInv(player, true);
	player.HoldItem._iStatFlag = player.CanUseItem(player.HoldItem);
	return origin;
}

/** The top left cell that keeps the whole item inside a grid. */
Point PushedIn(int index, Size size, int width, int height)
{
	return { std::clamp(index % width, 0, width - size.width), std::clamp(index / width, 0, height - size.height) };
}

/** A click on a slot of the engine's own panels, `shift` right of and below its middle. */
void PasteOnSlot(Player &player, int slot, Displacement shift = {})
{
	const Rectangle &panel = slot >= SLOTXY_BELT_FIRST ? GetMainPanel() : GetRightPanel();
	DoCheckInvPaste(player, InvRect[slot].Center() + Displacement { panel.position.x, panel.position.y } + shift);
}

bool Refused(const Player &player)
{
	return !player.HoldItem.isEmpty() && player.HoldItem.position == InHand;
}

/** What was pasted still carries the mark. (In the stash it has its place there instead.) */
void Unmark(Player &player)
{
	const auto unmark = [](Item &item) {
		if (item.position == InHand)
			item.position = {};
	};
	std::for_each(std::begin(player.InvBody), std::end(player.InvBody), unmark);
	std::for_each(std::begin(player.InvList), std::end(player.InvList), unmark);
	std::for_each(std::begin(player.SpdList), std::end(player.SpdList), unmark);
}

/** Puts the hand's item into a container's first free place. */
bool PutAnywhere(Player &player, ItemPlace place)
{
	bool placed = false;
	if (place == ItemPlace::Bag && player.HoldItem._itype == ItemType::Gold)
		placed = GoldAutoPlace(player, player.HoldItem);
	else if (place == ItemPlace::Bag)
		placed = AutoPlaceItemInInventory(player, player.HoldItem, true);
	else if (place == ItemPlace::Belt)
		placed = AutoPlaceItemInBelt(player, player.HoldItem, true);
	else if (place == ItemPlace::Stash)
		placed = AutoPlaceItemInStash(player, player.HoldItem, true);
	if (placed)
		player.HoldItem.clear();
	return placed;
}

/** Puts the hand's item where the caller says. What it takes the place of is in the hand then. */
ItemAnswer PutDown(Player &player, ItemPlace place, int index)
{
	const Size size = GetInventorySize(player.HoldItem);
	switch (place) {
	case ItemPlace::Body:
		if (!player.CanUseItem(player.HoldItem) && IsNoneOf(player.HoldItem._iLoc, ILOC_UNEQUIPABLE, ILOC_NONE)) {
			player.Say(HeroSpeech::ICantUseThisYet);
			return ItemAnswer::CannotWear;
		}
		PasteOnSlot(player, SLOTXY_EQUIPPED_FIRST + index);
		break;
	case ItemPlace::Bag: {
		const Point cell = PushedIn(index, size, BagWidth, BagHeight);
		const int middle = (cell.y + (size.height - 1) / 2) * BagWidth + cell.x + (size.width - 1) / 2;
		// An even size has no middle cell: a little right of and below the middle, the engine counts from the cell above left.
		constexpr int Shift = 4;
		PasteOnSlot(player, SLOTXY_INV_FIRST + middle, { size.width % 2 == 0 ? Shift : 0, size.height % 2 == 0 ? Shift : 0 });
		break;
	}
	case ItemPlace::Belt:
		if (!CanBePlacedOnBelt(player.HoldItem))
			return ItemAnswer::Nothing;
		PasteOnSlot(player, SLOTXY_BELT_FIRST + index);
		break;
	case ItemPlace::Stash:
		PasteItemToStashSlot(PushedIn(index, size, StashSide, StashSide));
		break;
	}
	return Refused(player) ? ItemAnswer::NoRoom : ItemAnswer::Done;
}

bool StashCellsFree(int origin, Size size)
{
	const Point first { origin % StashSide, origin / StashSide };
	if (first.x + size.width > StashSide || first.y + size.height > StashSide)
		return false;
	for (int y = 0; y < size.height; y++) {
		for (int x = 0; x < size.width; x++) {
			if (Stash.IsItemAtPosition(first + Displacement { x, y }))
				return false;
		}
	}
	return true;
}

/** Finds a place for what was in the way: where the moved item came from if it fits, else the first free one. */
bool PutAway(Player &player, ItemPlace from, int origin, const Item &moved)
{
	Item &held = player.HoldItem;
	switch (from) {
	case ItemPlace::Body:
		// Only like for like: a shield for a shield, never a sword into the hand that held one.
		if (held._iLoc == moved._iLoc && held._iClass == moved._iClass && player.CanUseItem(held)) {
			held.position = InHand;
			PasteOnSlot(player, SLOTXY_EQUIPPED_FIRST + origin);
		}
		break;
	case ItemPlace::Bag:
		if (held._itype != ItemType::Gold && AutoPlaceItemInInventorySlot(player, origin, held, true))
			held.clear();
		break;
	case ItemPlace::Belt:
		if (CanBePlacedOnBelt(held) && player.SpdList[origin].isEmpty())
			player.SpdList[origin] = held.pop();
		break;
	case ItemPlace::Stash:
		if (held._itype == ItemType::Gold || StashCellsFree(origin, GetInventorySize(held)))
			PasteItemToStashSlot({ origin % StashSide, origin / StashSide });
		if (!held.isEmpty())
			PutAnywhere(player, ItemPlace::Stash);
		break;
	}
	return held.isEmpty() || PutAnywhere(player, ItemPlace::Bag);
}

/** Runs one action on the hero's items: all of it, or nothing. */
template <typename Action>
ItemAnswer AllOrNothing(bool withStash, Action action)
{
	Player &player = *MyPlayer;
	if (player._pmode > PM_WALK_SIDEWAYS)
		return ItemAnswer::Busy;
	CloseGoldDrop();
	if (!player.HoldItem.isEmpty()) {
		const ItemAnswer stowed = StowHeldItem(false);
		if (!player.HoldItem.isEmpty())
			return stowed;
	}

	Belongings before(player, withStash);
	const ItemAnswer answer = action(player);
	if (answer != ItemAnswer::Done) {
		before.PutBack(player);
		if (answer == ItemAnswer::NoRoom)
			player.SaySpecific(HeroSpeech::IHaveNoRoom);
	}
	Unmark(player);
	player._pGold = CalculateGold(player);
	CalcPlrInv(player, true);
	player.CalcScrolls();
	NewCursor(CURSOR_HAND);
	return answer;
}

/** Where an item is worn. FirstFree: nowhere; NUM_INVLOC: on one of two full hands. */
int PlaceOnBody(const Player &player, const Item &item)
{
	switch (player.GetItemLocation(item)) {
	case ILOC_HELM:
		return INVLOC_HEAD;
	case ILOC_ARMOR:
		return INVLOC_CHEST;
	case ILOC_AMULET:
		return INVLOC_AMULET;
	case ILOC_RING:
		if (player.InvBody[INVLOC_RING_LEFT].isEmpty())
			return INVLOC_RING_LEFT;
		return player.InvBody[INVLOC_RING_RIGHT].isEmpty() ? INVLOC_RING_RIGHT : NUM_INVLOC;
	case ILOC_TWOHAND:
		return INVLOC_HAND_LEFT;
	case ILOC_ONEHAND: {
		if (item._iClass != ICLASS_WEAPON)
			return INVLOC_HAND_RIGHT;
		// The bard has a second sword or mace.
		const Item &left = player.InvBody[INVLOC_HAND_LEFT];
		const bool second = player._pClass == HeroClass::Bard && !left.isEmpty() && player.GetItemLocation(left) == ILOC_ONEHAND
		    && player.InvBody[INVLOC_HAND_RIGHT].isEmpty();
		return second ? INVLOC_HAND_RIGHT : INVLOC_HAND_LEFT;
	}
	default:
		return FirstFree;
	}
}

} // namespace

ItemAnswer MoveItem(ItemPlace from, int fromIndex, ItemPlace to, int toIndex)
{
	Player &player = *MyPlayer;
	const Item *item = ItemAt(player, from, fromIndex);
	constexpr int Places[] = { NUM_INVLOC, InventoryGridCells, MaxBeltItems, StashSide * StashSide };
	if (item == nullptr || toIndex >= Places[static_cast<size_t>(to)] || (to == ItemPlace::Stash && !IsStashOpen))
		return ItemAnswer::Nothing;
	if (to == ItemPlace::Body && toIndex < 0) {
		toIndex = PlaceOnBody(player, *item);
		if (toIndex == NUM_INVLOC)
			return ItemAnswer::Which;
		if (toIndex < 0)
			return ItemAnswer::Nothing;
	}

	return AllOrNothing(from == ItemPlace::Stash || to == ItemPlace::Stash, [=](Player &player) {
		const Item moved = *ItemAt(player, from, fromIndex);
		const int origin = TakeUp(player, from, fromIndex);
		if (toIndex < 0) {
			PlaySFX(ItemInvSnds[ItemCAnimTbl[moved._iCurs]]);
			return PutAnywhere(player, to) ? ItemAnswer::Done : ItemAnswer::NoRoom;
		}
		const ItemAnswer answer = PutDown(player, to, toIndex);
		if (answer != ItemAnswer::Done)
			return answer;
		if (!player.HoldItem.isEmpty() && !PutAway(player, from, origin, moved))
			return ItemAnswer::NoRoom;
		return ItemAnswer::Done;
	});
}

ItemAnswer EquipBagItem(int cell, int body)
{
	return MoveItem(ItemPlace::Bag, cell, ItemPlace::Body, body);
}

ItemAnswer TakeOffItem(int body)
{
	return MoveItem(ItemPlace::Body, body, ItemPlace::Bag, FirstFree);
}

ItemAnswer DropItemFrom(ItemPlace from, int index)
{
	if (ItemAt(*MyPlayer, from, index) == nullptr)
		return ItemAnswer::Nothing;
	return AllOrNothing(from == ItemPlace::Stash, [=](Player &player) {
		TakeUp(player, from, index);
		return TryDropItem() ? ItemAnswer::Done : ItemAnswer::NoFloor;
	});
}

ItemAnswer StowHeldItem(bool onFloor)
{
	Player &player = *MyPlayer;
	if (player.HoldItem.isEmpty())
		return ItemAnswer::Done;
	ItemAnswer answer = ItemAnswer::Done;
	if (onFloor)
		answer = TryDropItem() ? ItemAnswer::Done : ItemAnswer::NoFloor;
	else if (player.HoldItem._itype == ItemType::Gold ? !AutoPlaceItemInInventory(player, player.HoldItem, true) : !PutAnywhere(player, ItemPlace::Bag))
		answer = ItemAnswer::NoRoom;
	// Gold without a cell of its own goes back into the piles that are there.
	const bool merged = answer == ItemAnswer::NoRoom && player.HoldItem._itype == ItemType::Gold
	    && (player.HoldItem._ivalue = AddGoldToInventory(player, player.HoldItem._ivalue)) == 0;
	if (answer == ItemAnswer::Done || merged) {
		player.HoldItem.clear();
		NewCursor(CURSOR_HAND);
	}
	player._pGold = CalculateGold(player);
	CalcPlrInv(player, true);
	return answer;
}

} // namespace devilution
