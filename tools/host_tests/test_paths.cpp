// host/paths.hpp against SDL_GetPrefPath / SDL_GetBasePath (plan item 87, Task 8): saves and diablo.ini must stay
// where they are.
#include "host_test.hpp"

#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <string>

#include <unistd.h>

#include <SDL.h>

#include "host/paths.hpp"

using namespace devilution;

namespace {

std::string TakeSdlString(char *s)
{
	const std::string result = s != nullptr ? s : "";
	SDL_free(s);
	return result;
}

// The system's SDL2 may be sdl2-compat, which reads the environment once per process: a changed HOME needs a fresh
// process. This program run with PrintPrefPathEnv set prints SDL's answer and stops before any test.
constexpr const char *PrintPrefPathEnv = "D1DE_HOST_TEST_PRINT_SDL_PREF_PATH";

const bool PrintPrefPathHook = [] {
	if (std::getenv(PrintPrefPathEnv) == nullptr)
		return false;
	std::fputs(TakeSdlString(SDL_GetPrefPath("diasurgical", "devilution")).c_str(), stdout);
	std::fflush(stdout);
	_exit(0);
}();

std::string SdlPrefPathInFreshProcess()
{
	const std::string command = std::string(PrintPrefPathEnv) + "=1 '" + std::filesystem::read_symlink("/proc/self/exe").string() + "'";
	std::FILE *pipe = popen(command.c_str(), "r");
	std::string result;
	char buffer[512];
	while (std::fgets(buffer, sizeof(buffer), pipe) != nullptr)
		result += buffer;
	CHECK(pclose(pipe) == 0);
	return result;
}

struct ScopedEnv {
	ScopedEnv(const char *name, const char *value)
	    : name(name)
	{
		const char *old = std::getenv(name);
		hadValue = old != nullptr;
		oldValue = hadValue ? old : "";
		if (value != nullptr)
			setenv(name, value, 1);
		else
			unsetenv(name);
	}
	~ScopedEnv()
	{
		if (hadValue)
			setenv(name, oldValue.c_str(), 1);
		else
			unsetenv(name);
	}
	const char *name;
	std::string oldValue;
	bool hadValue;
};

struct TempDir {
	TempDir()
	{
		char pattern[] = "/tmp/d1de_host_paths.XXXXXX";
		path = mkdtemp(pattern);
	}
	~TempDir()
	{
		std::filesystem::remove_all(path);
	}
	std::string path;
};

// host:: runs first, so the folders it returns are the ones it made.
void CheckPrefPathMatches(const std::string &expectedPrefix)
{
	const std::string ours = host::DefaultPrefPath("diasurgical", "devilution");
	CHECK(std::filesystem::is_directory(ours));
	CHECK(ours == SdlPrefPathInFreshProcess());
	CHECK(ours == expectedPrefix + "diasurgical/devilution/");
}

} // namespace

HOST_TEST(paths_pref_matches_sdl_xdg_unset)
{
	const TempDir home;
	const ScopedEnv xdg("XDG_DATA_HOME", nullptr);
	const ScopedEnv homeEnv("HOME", home.path.c_str());
	CheckPrefPathMatches(home.path + "/.local/share/");
}

HOST_TEST(paths_pref_matches_sdl_xdg_set)
{
	const TempDir data;
	const ScopedEnv xdg("XDG_DATA_HOME", data.path.c_str());
	CheckPrefPathMatches(data.path + "/");
}

HOST_TEST(paths_pref_matches_sdl_xdg_trailing_slash)
{
	const TempDir data;
	const ScopedEnv xdg("XDG_DATA_HOME", (data.path + "/").c_str());
	CheckPrefPathMatches(data.path + "/");
}

HOST_TEST(paths_pref_empty_without_any_home)
{
	const ScopedEnv xdg("XDG_DATA_HOME", nullptr);
	const ScopedEnv homeEnv("HOME", nullptr);
	CHECK(host::DefaultPrefPath("diasurgical", "devilution").empty());
	CHECK(SdlPrefPathInFreshProcess().empty());
}

HOST_TEST(paths_executable_dir_matches_sdl_base)
{
	const std::string ours = host::ExecutableDir();
	CHECK(!ours.empty() && ours.back() == '/');
	CHECK(ours == TakeSdlString(SDL_GetBasePath()));
}
