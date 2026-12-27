/**
 * @file touch_items.h
 *
 * Items without a pointer (plan item 88): putting on, taking off, dropping and moving are one action from start to end.
 * What cannot be finished changes nothing, and the hero's hand is empty afterwards.
 */
#pragma once

#include <cstdint>

namespace devilution {

enum class ItemPlace : uint8_t {
	Body,  // index: inv_body_loc
	Bag,   // index: cell 0-39, any cell of the item
	Belt,  // index: 0-7
	Stash, // index: cell 0-99 of the page shown, any cell of the item
};

enum class ItemAnswer : uint8_t {
	Done,
	NoRoom,     // the bag (belt, stash) has no place for it, or for what it takes the place of
	NoFloor,    // nowhere to put it down beside the hero
	CannotWear, // strength, magic or dexterity
	Which,      // a ring for two full hands: the caller has to name the hand
	Busy,       // the hero is striking, casting or being hit
	Nothing,    // no item there, or no such place for it
};

/** The first free place of a container, instead of a cell. */
constexpr int FirstFree = -1;

/** Puts on what lies on a cell of the bag; what was worn goes into the bag. body: an inv_body_loc, or FirstFree. */
ItemAnswer EquipBagItem(int cell, int body = FirstFree);
/** Puts a worn item into the bag. */
ItemAnswer TakeOffItem(int body);
/** Lays an item on the floor beside the hero. */
ItemAnswer DropItemFrom(ItemPlace from, int index);
/** toIndex is the top left cell; an item too close to the edge is pushed back in. One item in the way changes places with it. */
ItemAnswer MoveItem(ItemPlace from, int fromIndex, ItemPlace to, int toIndex);
/** Puts what the hero still holds (a split pile of gold) into the bag, or on the floor. */
ItemAnswer StowHeldItem(bool onFloor);

} // namespace devilution
