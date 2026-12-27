#include "pact/pact_books.hpp"

#include "items.h"
#include "pact/pact_demons.hpp"
#include "pact/pact_rules.hpp"

namespace devilution {

static_assert(IDI_PACTBOOK5 - IDI_PACTBOOK1 + 1 == PactBookCount);

namespace {

_item_indexes Book(int book)
{
	return book < 0 ? IDI_NONE : static_cast<_item_indexes>(IDI_PACTBOOK1 + book);
}

} // namespace

bool IsPactBook(int idx)
{
	return idx >= IDI_PACTBOOK1 && idx <= IDI_PACTBOOK5;
}

bool IsPactBook(const Item &item)
{
	return !item.isEmpty() && IsPactBook(item.IDidx);
}

int PictureOf(const Item &item)
{
	constexpr int PactBook = 229; // after the last of the core's
	constexpr int PortalScroll = 230;
	if (!item.isEmpty() && item._iMiscId == IMISC_SCROLL && item._iSpell == SpellID::TownPortal)
		return PortalScroll;
	return IsPactBook(item) ? PactBook : item._iCurs;
}

_item_indexes PactBookInsteadOf(const Item &item, int level)
{
	if (item._iMiscId != IMISC_BOOK || IsPactBook(item) || !IsWarlockGame())
		return IDI_NONE;
	return Book(PactBookInstead(item._iSeed, level));
}

_item_indexes PactBookForSale(uint32_t seed, int level)
{
	return IsWarlockGame() ? Book(PactBookFor(seed, level)) : IDI_NONE;
}

} // namespace devilution
