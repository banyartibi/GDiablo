/**
 * @file pact/pact_save.hpp
 *
 * The Warlock's own part of a save, the file "pact" (plan item 105). The hero file keeps the levels of the spells of Diablo and
 * Hellfire only. Other heroes' saves have no such part, and a save without it loads.
 */
#pragma once

#include <optional>

#include "pfile.h"

namespace devilution {

struct Player;

void SavePact(SaveWriter &saveWriter, const Player &player);
void LoadPact(std::optional<SaveReader> archive, Player &player);

#ifdef _DEBUG
/** Leaves the part out of saves, as in one that something else wrote. For tests. */
void DevSkipPact(bool skip);
#endif

} // namespace devilution
