#pragma once

#include "engine/clx_sprite.hpp"
#include "engine/surface.hpp"
#include "spelldat.h"

namespace devilution {

/** How many pages the hero's book has. */
size_t SpellBookPageCount();
SpellID GetSpellFromSpellPage(size_t page, size_t entry);
SpellType GetSBookTrans(SpellID ii, bool townok);

} // namespace devilution
