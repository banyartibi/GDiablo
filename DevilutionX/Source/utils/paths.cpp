#include "utils/paths.h"

#include <cstdlib>
#include <string>

#include "appfat.h"
#include "host/environment.hpp"
#include "host/paths.hpp"
#include "utils/file_util.h"
#include "utils/log.hpp"
#include "utils/stdcompat/optional.hpp"




namespace devilution {

namespace paths {

namespace {

std::optional<std::string> basePath;
std::optional<std::string> prefPath;
std::optional<std::string> configPath;
std::optional<std::string> assetsPath;

void AddTrailingSlash(std::string &path)
{
	if (!path.empty() && path.back() != DirectorySeparator)
		path += DirectorySeparator;
}

std::string DefaultPrefPath()
{
	std::string result = host::DefaultPrefPath("diasurgical", "devilution");
	if (result.empty())
		Log("No folder for saves and settings: XDG_DATA_HOME and HOME are not set, or the folder cannot be made");
	return result;
}

std::string ExecutableDir()
{
	std::string result = host::ExecutableDir();
	if (result.empty())
		Log("Could not read the program's own folder");
	return result;
}

} // namespace

const std::string &BasePath()
{
	if (!basePath) {
		basePath = ExecutableDir();
	}
	return *basePath;
}

const std::string &PrefPath()
{
	if (!prefPath) {
		prefPath = DefaultPrefPath();
#if !defined(__amigaos__)
		if (FileExistsAndIsWriteable("diablo.ini")) {
			prefPath = std::string("." DIRECTORY_SEPARATOR_STR);
		}
#endif
	}
	return *prefPath;
}

const std::string &ConfigPath()
{
	if (!configPath) {
		configPath = DefaultPrefPath();
#if !defined(__amigaos__)
		if (FileExistsAndIsWriteable("diablo.ini")) {
			configPath = std::string("." DIRECTORY_SEPARATOR_STR);
		}
#endif
	}
	return *configPath;
}

const std::string &AssetsPath()
{
	if (!assetsPath) {
		if (std::optional<std::string> assets = host::Environment("D1_ASSETS_DIR")) {
			assetsPath = std::move(assets);
			AddTrailingSlash(*assetsPath);
			return *assetsPath;
		}
		assetsPath.emplace(ExecutableDir() + ("assets" DIRECTORY_SEPARATOR_STR));
	}
	return *assetsPath;
}

void SetBasePath(const std::string &path)
{
	basePath = path;
	AddTrailingSlash(*basePath);
}

void SetPrefPath(const std::string &path)
{
	prefPath = path;
	AddTrailingSlash(*prefPath);
}

void SetConfigPath(const std::string &path)
{
	configPath = path;
	AddTrailingSlash(*configPath);
}

void SetAssetsPath(const std::string &path)
{
	assetsPath = path;
	AddTrailingSlash(*assetsPath);
}

} // namespace paths

} // namespace devilution
