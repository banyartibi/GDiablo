/**
 * @file hero_file.cpp
 *
 * Implementation of taking a hero out of the game and into it.
 */
#include "hero_file.h"

#include <cstdio>
#include <cstring>
#include <memory>
#include <optional>

#include "autosave.hpp"
#include "engine/render_bridge.hpp"
#include "init.h"
#include "leave_save.h"
#include "pack.h"
#include "pfile.h"
#include "utils/endian_read.hpp"
#include "utils/file_util.h"
#include "utils/log.hpp"
#include "utils/paths.h"
#include "utils/str_cat.hpp"
#include "utils/utf8.hpp"

namespace devilution {

namespace {

std::string WaitingPath()
{
	return StrCat(paths::PrefPath(), "hero.import");
}

void Forget()
{
	if (FileExists(WaitingPath()))
		RemoveFile(WaitingPath().c_str());
}

bool Store(const std::string &path, const std::string &bytes)
{
	FILE *file = OpenFile(path.c_str(), "wb");
	if (file == nullptr)
		return false;
	const bool done = std::fwrite(bytes.data(), 1, bytes.size(), file) == bytes.size();
	return std::fclose(file) == 0 && done;
}

/** A save says its own size, so one that a download or a cable cut short is found out. */
bool IsWhole(const std::string &bytes)
{
	return bytes.size() > 12 && bytes.compare(0, 4, "MPQ\x1A") == 0
	    && LoadLE32(bytes.data() + 8) == bytes.size();
}

HeroFile Look(const std::string &path)
{
	HeroFile hero;
	std::int32_t error;
	std::optional<SaveReader> archive = SaveReader::Open(path.c_str(), error);
	if (!archive)
		return hero;
	size_t size = 0;
	const std::unique_ptr<byte[]> data = ReadArchive(*archive, "hero", &size);
	PlayerPack pack;
	if (data == nullptr || size != sizeof(pack))
		return hero;
	std::memcpy(&pack, data.get(), sizeof(pack));
	char name[PlayerNameLength];
	std::memcpy(name, pack.pName, sizeof(name));
	name[sizeof(name) - 1] = '\0';
	if (name[0] == '\0' || pack.pLevel < 1 || pack.pLevel > MaxCharacterLevel || pack.pClass > static_cast<uint8_t>(HeroClass::LAST))
		return hero;
	hero.name = name;
	hero.level = pack.pLevel;
	hero.heroClass = pack.pClass;
	const auto heroClass = static_cast<HeroClass>(pack.pClass);
	const bool hellfireClass = IsAnyOf(heroClass, HeroClass::Monk, HeroClass::Bard, HeroClass::Barbarian);
	if (!gbIsHellfire && (pack.bIsHellfire != 0 || hellfireClass))
		hero.problem = HeroFileProblem::NeedsHellfire;
	else if (!IsClassAllowed(pack.pClass))
		hero.problem = HeroFileProblem::ClassIsOff;
	else
		hero.problem = HeroFileProblem::None;
	return hero;
}

int FreeNumber()
{
	for (uint32_t i = 0; i < MAX_CHARACTERS; i++) {
		if (!FileExists(pfile_save_path(i)))
			return static_cast<int>(i);
	}
	return -1;
}

} // namespace

std::string ReadHeroFile(uint32_t saveNum)
{
	std::string all;
	FILE *file = OpenFile(pfile_save_path(saveNum).c_str(), "rb");
	if (file == nullptr)
		return all;
	char part[4096];
	for (size_t got = std::fread(part, 1, sizeof(part), file); got != 0; got = std::fread(part, 1, sizeof(part), file))
		all.append(part, got);
	std::fclose(file);
	return all;
}

HeroFile LookAtHeroFile(const std::string &bytes)
{
	Forget();
	if (!IsWhole(bytes) || !Store(WaitingPath(), bytes)) {
		Forget();
		return {};
	}
	const HeroFile hero = Look(WaitingPath());
	if (hero.problem != HeroFileProblem::None)
		Forget();
	return hero;
}

int TakeHeroFile(int over)
{
	if (!FileExists(WaitingPath()) || Look(WaitingPath()).problem != HeroFileProblem::None)
		return -1;
	const int number = over >= 0 ? over : FreeNumber();
	if (number < 0 || number >= static_cast<int>(MAX_CHARACTERS))
		return -1;
	const std::string path = pfile_save_path(number);
	if (over >= 0) {
		if (!FileExists(path))
			return -1;
		const size_t name = path.find_last_of("/\\") + 1;
		const std::string dir = StrCat(path.substr(0, name), "before_import");
		RecursivelyCreateDir(dir.c_str());
		const std::string kept = StrCat(dir, "/", path.substr(name));
		CopyFileOverwrite(path.c_str(), kept.c_str());
		if (!FileExists(kept)) {
			LogError("Hero file: {} could not be kept, so nothing takes its place", path);
			return -1;
		}
	}
	RenameFile(WaitingPath().c_str(), path.c_str());
	if (FileExists(WaitingPath()))
		return -1;
	ForgetLeaveCopy(number); // what the phone saved by itself belonged to the hero who stood here
	FreeAutosavesOf(number);
	SaveWriter saveWriter(path.c_str());
	ForgetAutosaveOwner(saveWriter); // whose autosave he was elsewhere means nothing here
	return number;
}

} // namespace devilution
