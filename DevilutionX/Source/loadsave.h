/**
 * @file loadsave.h
 *
 * Interface of save game functionality.
 */
#pragma once

#include <cstdint>

#include "pfile.h"
#include "player.h"
#include "utils/attributes.h"

namespace devilution {

extern DVL_API_FOR_TEST bool gbIsHellfireSaveGame;
extern DVL_API_FOR_TEST uint8_t giNumberOfLevels;

void RemoveInvalidItem(Item &pItem);
_item_indexes RemapItemIdxFromDiablo(_item_indexes i);
_item_indexes RemapItemIdxToDiablo(_item_indexes i);
_item_indexes RemapItemIdxFromSpawn(_item_indexes i);
_item_indexes RemapItemIdxToSpawn(_item_indexes i);
bool IsHeaderValid(uint32_t magicNumber);
void LoadHotkeys();
void LoadHeroItems(Player &player);
/**
 * @brief Remove invalid inventory items from the inventory grid
 * @param player The player to remove invalid items from
 */
void RemoveEmptyInventory(Player &player);

/**
 * @brief Load game state
 * @param firstflag Can be set to false if we are simply reloading the current game
 */
/**
 * @brief The difficulty of the game in a hero's save (plan item 153): nothing else says it before the game is loaded.
 * @return 0 to 2, or -1 when there is no game in it
 */
int SavedDifficulty(std::optional<SaveReader> archive);
void LoadGame(bool firstflag);
/** One more file in the save, encoded as the others are. */
void SavePart(SaveWriter &saveWriter, const char *name, const uint8_t *data, size_t size);
void SaveHotkeys(SaveWriter &saveWriter, const Player &player);
void SaveHeroItems(SaveWriter &saveWriter, Player &player);
void SaveGameData(SaveWriter &saveWriter);
void SaveGame();
void SaveLevel(SaveWriter &saveWriter);
void LoadLevel();
void ConvertLevels(SaveWriter &saveWriter);
void LoadStash();
void SaveStash(SaveWriter &stashWriter);
/** @brief What the hero moved into the stash and out of it since it was last written, into the save of an autosave; nothing when it is the same. */
void SaveStashChanges(SaveWriter &saveWriter);
void ForgetStashChanges(SaveWriter &saveWriter);

} // namespace devilution
