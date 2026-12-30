/**
 * @file autosave.hpp
 *
 * A second save beside the hero's own (plan item 160; owner, 2026-12-30): a hero of its own in the list, "Biti_autosave" for Biti. It is
 * written when he reaches a level, his own or another of the dungeon, and every few minutes of play. The save that is being played is never
 * touched, nor is the stash that all heroes share: what he moved into it or out of it since the last save goes into the autosave.
 *
 * An autosave belongs to the save it was made from as long as nobody has played it on. From its first own save it is a hero like any other,
 * and the next autosave gets another name.
 */
#pragma once

#include <cstdint>

#include "pfile.h"

namespace devilution {

/** @brief A game begins or a saved one was loaded. */
void StartAutosaves();
/** @brief The hero's level rose: a save is due as soon as it can be made. */
void AskForAutosave();
/** @brief After each step of the game, on the engine's thread and outside the bridge's lock. */
void ProcessAutosave();

/** @brief The number of the save that this one is an autosave of, -1 for a hero of his own. */
int AutosaveOwner(SaveReader &archive);
/** @brief From now on it is a hero of his own. */
void ForgetAutosaveOwner(SaveWriter &saveWriter);
/** @brief This hero is gone, or another one has his number: his autosaves are heroes of their own. */
void FreeAutosavesOf(uint32_t saveNum);

} // namespace devilution
