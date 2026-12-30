/**
 * @file autosave.cpp
 */
#include "autosave.hpp"

#include <cstring>
#include <memory>
#include <string>
#include <vector>

#include "autosave_rules.hpp"
#include "cursor.h"
#include "diablo.h"
#include "engine/render_bridge.hpp"
#include "gmenu.h"
#include "host/time.hpp"
#include "leave_save.h"
#include "levels/gendung.h"
#include "loadsave.h"
#include "menu.h"
#include "movie.h"
#include "multi.h"
#include "options.h"
#include "pack.h"
#include "player.h"
#include "plrmsg.h"
#include "utils/endian_read.hpp"
#include "utils/endian_write.hpp"
#include "utils/file_util.h"
#include "utils/language.h"
#include "utils/log.hpp"
#include "utils/str_cat.hpp"
#include "utils/utf8.hpp"

namespace devilution {

namespace {

constexpr const char *PartName = "autosave";
constexpr uint32_t Version = 1;

/** What the part says: the number and the name of the save it was made from. */
struct Owner {
	int number = -1;
	std::string name;
};

struct Slot {
	int number = -1;
	std::string name;
};

AutosaveClock Clock;
int LastLevel;
bool HasFailed;

int LevelNow()
{
	return setlevel ? NUMLEVELS + static_cast<int>(setlvlnum) : currlevel;
}

std::string NameOf(const char *name)
{
	return { name, strnlen(name, PlayerNameLength) };
}

Owner OwnerOf(SaveReader &archive)
{
	size_t size = 0;
	const std::unique_ptr<byte[]> part = archive.HasFile(PartName) ? ReadArchive(archive, PartName, &size) : nullptr;
	if (part == nullptr || size < 2 * sizeof(uint32_t) + PlayerNameLength || LoadLE32(part.get()) != Version)
		return {};
	const byte *data = part.get() + sizeof(uint32_t);
	return { static_cast<int>(LoadLE32(data)), NameOf(reinterpret_cast<const char *>(data + sizeof(uint32_t))) };
}

void WriteOwner(SaveWriter &saveWriter, const Owner &owner)
{
	uint8_t part[2 * sizeof(uint32_t) + PlayerNameLength] {};
	WriteLE32(part, Version);
	WriteLE32(part + sizeof(uint32_t), static_cast<uint32_t>(owner.number));
	CopyUtf8(reinterpret_cast<char *>(part + 2 * sizeof(uint32_t)), owner.name, PlayerNameLength);
	SavePart(saveWriter, PartName, part, sizeof(part));
}

std::string HeroNameIn(SaveReader &archive)
{
	size_t size = 0;
	const std::unique_ptr<byte[]> hero = ReadArchive(archive, "hero", &size);
	PlayerPack pack;
	if (hero == nullptr || size != sizeof(pack))
		return {};
	std::memcpy(&pack, hero.get(), sizeof(pack));
	return NameOf(pack.pName);
}

/** The autosave that this hero has, else a free number and a name that nobody has. */
Slot SlotFor(const Owner &owner)
{
	int free = -1;
	std::vector<std::string> taken;
	for (int i = 0; i < MAX_CHARACTERS; i++) {
		if (!FileExists(pfile_save_path(i))) {
			if (free < 0)
				free = i;
			continue;
		}
		std::optional<SaveReader> archive = OpenSaveArchive(i);
		if (!archive)
			continue;
		std::string name = HeroNameIn(*archive);
		const Owner its = OwnerOf(*archive);
		if (i != owner.number && its.number == owner.number && its.name == owner.name && !name.empty())
			return { i, std::move(name) };
		taken.push_back(std::move(name));
	}
	return { free, AutosaveName(owner.name, taken) };
}

/** Written beside the old one and then put in its place: a cut leaves the old one whole. */
bool Write()
{
	const Owner owner { static_cast<int>(gSaveNumber), NameOf(MyPlayer->_pName) };
	const Slot slot = SlotFor(owner);
	if (slot.number < 0) {
		LogError("Autosave: all {} places for heroes are taken", MAX_CHARACTERS);
		return false;
	}
	const std::string path = pfile_save_path(slot.number);
	const std::string newSave = StrCat(path, ".new");
	CopyFileOverwrite(pfile_save_path(gSaveNumber).c_str(), newSave.c_str());
	{
		SaveWriter saveWriter(newSave.c_str());
		pfile_write_game_as(saveWriter, slot.name);
		SaveStashChanges(saveWriter);
		WriteOwner(saveWriter, owner);
	}
	if (!pfile_holds_game(newSave)) {
		LogError("Autosave: {} could not be written", newSave);
		RemoveFile(newSave.c_str());
		return false;
	}
	ForgetLeaveCopy(slot.number);
	RenameFile(newSave.c_str(), path.c_str());
	if (FileExists(newSave)) {
		LogError("Autosave: {} could not take the place of the old one", newSave);
		RemoveFile(newSave.c_str());
		return false;
	}
	pfile_note_hero(slot.number, slot.name);
	return true;
}

/** Nothing is lost by it: he lives, he is on a level, and what hangs on the mouse is in no save. */
bool CanSaveNow()
{
	ScopedBridgeStateLock lock;
	return IsBridgeSafeToRead() && !MyPlayerIsDead && MyPlayer->_pmode != PM_DEATH && (MyPlayer->_pHitPoints >> 6) > 0
	    && pcurs == CURSOR_HAND && MyPlayer->HoldItem.isEmpty();
}

} // namespace

void StartAutosaves()
{
	Clock.Start();
	LastLevel = LevelNow();
	HasFailed = false;
}

void AskForAutosave()
{
	Clock.Ask();
}

void ProcessAutosave()
{
	if (!gbRunGame || gbIsMultiplayer)
		return;
	if (LevelNow() != LastLevel) {
		LastLevel = LevelNow();
		Clock.Ask();
	}
	if (!*sgOptions.Gameplay.autosave) {
		Clock.Start(); // switched on later it begins then
		return;
	}
	if (PauseMode != 0 || gmenu_is_active() || !gbProcessPlayers || movie_playing) {
		Clock.Pause();
		return;
	}
	if (!Clock.Tick(host::GetTicks(), *sgOptions.Gameplay.autosaveInterval) || !CanSaveNow())
		return;
	const bool isWritten = Write();
	Clock.Done();
	if (isWritten)
		EventPlrMsg(_("Autosaved"));
	else if (!HasFailed)
		EventPlrMsg(_("Autosave failed"), UiFlags::ColorRed);
	HasFailed = !isWritten;
}

int AutosaveOwner(SaveReader &archive)
{
	return OwnerOf(archive).number;
}

void ForgetAutosaveOwner(SaveWriter &saveWriter)
{
	saveWriter.RemoveHashEntry(PartName);
}

void FreeAutosavesOf(uint32_t saveNum)
{
	for (uint32_t i = 0; i < MAX_CHARACTERS; i++) {
		{
			std::optional<SaveReader> archive = OpenSaveArchive(i);
			if (!archive || AutosaveOwner(*archive) != static_cast<int>(saveNum))
				continue;
		}
		SaveWriter saveWriter(pfile_save_path(i).c_str());
		ForgetAutosaveOwner(saveWriter);
	}
}

} // namespace devilution
