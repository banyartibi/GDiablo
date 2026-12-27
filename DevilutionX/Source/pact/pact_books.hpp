/**
 * @file pact/pact_books.hpp
 *
 * The Warlock's five books (plan item 105). They are items of their own, so that one built from its seed is the same book in
 * every hero's game; they turn up in a Warlock's game only, and only he can read them.
 */
#pragma once

#include <cstdint>

#include "itemdat.h"

namespace devilution {

struct Item;

bool IsPactBook(int idx);
bool IsPactBook(const Item &item);

/**
 * The number of the item's picture and model in the Definitive Edition: his books and the scroll of Town Portal
 * have their own (item_models.gd); in the core they are red books and a scroll like any other.
 */
int PictureOf(const Item &item);

/** In a Warlock's game: what takes the place of a common book just rolled; IDI_NONE: the book stays. */
_item_indexes PactBookInsteadOf(const Item &item, int level);

/** In a Warlock's game: what Adria has for him; else IDI_NONE. */
_item_indexes PactBookForSale(uint32_t seed, int level);

} // namespace devilution
