/**
 * @file pfile.h
 *
 * Interface of the save game encoding functionality.
 */
#pragma once

#include <cstdint>
#include <string>

#include "DiabloUI/diabloui.h"
#include "player.h"

#ifdef UNPACKED_SAVES
#include "utils/file_util.h"
#else
#include "mpq/mpq_reader.hpp"
#include "mpq/mpq_writer.hpp"
#endif

namespace devilution {

#define MAX_CHARACTERS 99

extern bool gbValidSaveFile;

#ifdef UNPACKED_SAVES
struct SaveReader {
	explicit SaveReader(std::string &&dir)
	    : dir_(std::move(dir))
	{
	}

	const std::string &dir() const
	{
		return dir_;
	}

	std::unique_ptr<byte[]> ReadFile(const char *filename, std::size_t &fileSize, int32_t &error);

	bool HasFile(const char *path)
	{
		return ::devilution::FileExists((dir_ + path).c_str());
	}

private:
	std::string dir_;
};

struct SaveWriter {
	explicit SaveWriter(std::string &&dir)
	    : dir_(std::move(dir))
	{
	}

	bool WriteFile(const char *filename, const byte *data, size_t size);

	bool HasFile(const char *path)
	{
		return ::devilution::FileExists((dir_ + path).c_str());
	}

	void RenameFile(const char *from, const char *to)
	{
		::devilution::RenameFile((dir_ + from).c_str(), (dir_ + to).c_str());
	}

	void RemoveHashEntry(const char *path)
	{
		RemoveFile((dir_ + path).c_str());
	}

	void RemoveHashEntries(bool (*fnGetName)(uint8_t, char *));

private:
	std::string dir_;
};

#else
using SaveReader = MpqArchive;
using SaveWriter = MpqWriter;
#endif

/**
 * @brief Comparsion result of pfile_compare_hero_demo
 */
struct HeroCompareResult {
	enum Status : uint8_t {
		ReferenceNotFound,
		Same,
		Difference,
	};
	Status status;
	std::string message;
};

std::optional<SaveReader> OpenSaveArchive(uint32_t saveNum);
std::optional<SaveReader> OpenStashArchive();
const char *pfile_get_password();
std::unique_ptr<byte[]> ReadArchive(SaveReader &archive, const char *pszName, size_t *pdwLen = nullptr);
void pfile_write_hero(bool writeGameData = false);

/**
 * @brief Writes into the hero's file, and nothing else of it, that Diablo is dead (plan item 153).
 * @param rank PlayerPack::pDiabloKillLevel; a higher one that stands there stays
 */
void pfile_write_rank(uint32_t saveNum, uint8_t rank);
/** @brief Where a hero's save and the stash of the present kind of game (Hellfire, multiplayer) are. */
std::string pfile_save_path(uint32_t saveNum);
std::string pfile_stash_path();
/** @brief The running game into a copy of its save, and the stash into a copy of its file (leave_save.cpp). */
void pfile_write_game_to(const std::string &path);
void pfile_write_stash_to(const std::string &path);
/** @brief The running game under another name into a copy of its save (autosave.cpp). */
void pfile_write_game_as(SaveWriter &saveWriter, const std::string &name);
/** @brief PlayerNameLength characters: the hero's name in the save that is being written. */
const char *pfile_name_in_save(const Player &player);
bool pfile_holds_game(const std::string &path);
/** @brief There is a new hero at this number, so that no other gets it. */
void pfile_note_hero(uint32_t saveNum, const std::string &name);

#ifdef _DEBUG
/**
 * @brief Dev only (D1DE hero clones): "save as" the running single-player game into a NEW slot.
 *
 * Copies the current save archive to @p targetSave, names the hero there `<name>_<suffix>` (the base name is
 * shortened so the whole name fits the 15-character hero list), runs the engine's own SaveGame() on it, then
 * goes back to the current slot and name. Never overwrites: an existing target file is refused.
 * Engine thread only (queued bridge action DevSaveHeroCopy).
 * @return 1 on success; negative on refusal or failure (see the definition).
 */
int pfile_dev_save_hero_copy(uint32_t targetSave, int suffix);
#endif


void sfile_write_stash();
bool pfile_ui_set_hero_infos(bool (*uiAddHeroInfo)(_uiheroinfo *));
void pfile_ui_set_class_stats(unsigned int playerClass, _uidefaultstats *classStats);
uint32_t pfile_ui_get_first_unused_save_num();
bool pfile_ui_save_create(_uiheroinfo *heroinfo);
bool pfile_delete_save(_uiheroinfo *heroInfo);
void pfile_read_player_from_save(uint32_t saveNum, Player &player);
void pfile_save_level();
void pfile_convert_levels();
void pfile_remove_temp_files();
std::unique_ptr<byte[]> pfile_read(const char *pszName, size_t *pdwLen);
void pfile_update(bool forceSave);

} // namespace devilution
