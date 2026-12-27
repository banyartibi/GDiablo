/**
 * @file leave_save.cpp
 *
 * Implementation of the save that a phone asks for when it takes the app away.
 */
#include "leave_save.h"

#include <cstdio>
#include <memory>
#include <string>

#include "controls/touch_items.h"
#include "diablo.h"
#include "engine/render_bridge.hpp"
#include "gamemenu.h"
#include "gmenu.h"
#include "loadsave.h"
#include "menu.h"
#include "minitext.h"
#include "movie.h"
#include "multi.h"
#include "options.h"
#include "pfile.h"
#include "player.h"
#include "qol/stash.h"
#include "stores.h"
#include "utils/file_util.h"
#include "utils/log.hpp"
#include "utils/paths.h"
#include "utils/str_cat.hpp"

namespace devilution {

namespace {

/** Where the hero's own save is kept, the stash as it was then, and what the stash was after the last leaving. */
struct Copies {
	std::string dir;
	std::string save;
	std::string stash;
	std::string mark;

	explicit Copies(const std::string &path)
	{
		const size_t name = path.find_last_of("/\\") + 1;
		dir = StrCat(path.substr(0, name), "before_leave");
		save = StrCat(dir, "/", path.substr(name));
		stash = StrCat(save, ".stash");
		mark = StrCat(save, ".mark");
	}
};

std::string ReadAll(const std::string &path)
{
	std::string all;
	FILE *file = OpenFile(path.c_str(), "rb");
	if (file == nullptr)
		return all;
	char part[4096];
	for (size_t got = std::fread(part, 1, sizeof(part), file); got != 0; got = std::fread(part, 1, sizeof(part), file))
		all.append(part, got);
	std::fclose(file);
	return all;
}

/** Tells one state of a file from another (FNV-1a); a missing one has its own. */
std::string Fingerprint(const std::string &path)
{
	uint64_t hash = 14695981039346656037ULL;
	for (const char c : ReadAll(path))
		hash = (hash ^ static_cast<uint8_t>(c)) * 1099511628211ULL;
	return std::to_string(hash);
}

bool Write(const std::string &path, const std::string &text)
{
	FILE *file = OpenFile(path.c_str(), "wb");
	if (file == nullptr)
		return false;
	const bool done = std::fwrite(text.data(), 1, text.size(), file) == text.size();
	return std::fclose(file) == 0 && done;
}

void CopyIfThere(const std::string &from, const std::string &to)
{
	if (FileExists(from))
		CopyFileOverwrite(from.c_str(), to.c_str());
}

bool HoldsGame(const std::string &path)
{
	std::int32_t error;
	std::optional<SaveReader> archive = SaveReader::Open(path.c_str(), error);
	return archive && archive->HasFile("hero") && archive->HasFile("game");
}

/** The leavings changed nothing in the stash, so it has nothing to do with putting the save back. */
bool StashIsTheSame(const Copies &copies)
{
	return ReadAll(copies.mark) == Fingerprint(copies.stash);
}

} // namespace

const char *SaveOnLeave()
{
	if (!gbRunGame)
		return "no game";
	if (movie_playing)
		return "video";
	if (gbIsMultiplayer)
		return "multiplayer";
	ScopedBridgeStateLock lock;
	if (!IsBridgeSafeToRead())
		return "loading";
	if (MyPlayerIsDead || MyPlayer->_pmode == PM_DEATH || (MyPlayer->_pHitPoints >> 6) <= 0)
		return "dead";
	if (StowHeldItem(/*onFloor=*/false) != ItemAnswer::Done)
		StowHeldItem(/*onFloor=*/true);

	const std::string path = pfile_save_path(gSaveNumber);
	const std::string stashPath = pfile_stash_path();
	const std::string newSave = StrCat(path, ".new");
	const std::string newStash = StrCat(stashPath, ".new");
	const Copies copies(path);
	RecursivelyCreateDir(copies.dir.c_str());

	// Written beside the old one and then put in its place: a cut leaves the old one whole.
	CopyFileOverwrite(path.c_str(), newSave.c_str());
	pfile_write_game_to(newSave);
	if (!HoldsGame(newSave)) {
		LogError("Leaving: {} could not be written", newSave);
		RemoveFile(newSave.c_str());
		return "failed";
	}
	const bool stashChanged = Stash.dirty;
	if (stashChanged) {
		CopyIfThere(stashPath, newStash);
		pfile_write_stash_to(newStash);
	}
	if (!FileExists(copies.mark)) { // the first leaving since he saved himself
		if (HoldsGame(path))
			CopyFileOverwrite(path.c_str(), copies.save.c_str());
		CopyIfThere(stashPath, copies.stash);
	}
	Write(copies.mark, Fingerprint(stashChanged ? newStash : stashPath));
	RenameFile(newSave.c_str(), path.c_str());
	if (stashChanged) {
		RenameFile(newStash.c_str(), stashPath.c_str());
		Stash.dirty = false;
	}
	gbValidSaveFile = true;
	if (CornerStone.activated)
		CornerstoneSave();
	SaveOptions();

	// The world stands still until he is back; a talk in Town can go on where it was.
	if (!gmenu_is_active() && stextflag == TalkID::None && !qtextflag)
		gamemenu_on();
	return "saved";
}

bool HasLeaveCopy(uint32_t saveNum)
{
	const Copies copies(pfile_save_path(saveNum));
	return FileExists(copies.save) && (StashIsTheSame(copies) || ReadAll(copies.mark) == Fingerprint(pfile_stash_path()));
}

bool TakeBackLeaveCopy(uint32_t saveNum)
{
	if (!HasLeaveCopy(saveNum))
		return false;
	const std::string path = pfile_save_path(saveNum);
	const std::string stashPath = pfile_stash_path();
	const Copies copies(path);
	if (!StashIsTheSame(copies)) {
		if (FileExists(copies.stash))
			RenameFile(copies.stash.c_str(), stashPath.c_str());
		else
			RemoveFile(stashPath.c_str());
	}
	RenameFile(copies.save.c_str(), path.c_str());
	ForgetLeaveCopy(saveNum);
	return true;
}

void ForgetLeaveCopy(uint32_t saveNum)
{
	const Copies copies(pfile_save_path(saveNum));
	for (const std::string &file : { copies.save, copies.stash, copies.mark }) {
		if (FileExists(file))
			RemoveFile(file.c_str());
	}
}

} // namespace devilution
