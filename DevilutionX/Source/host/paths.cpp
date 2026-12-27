#include "host/paths.hpp"

#ifdef _WIN32

#include "host/environment.hpp"
#include "host/windows_text.hpp"

namespace devilution::host {

std::string DefaultPrefPath(std::string_view org, std::string_view app)
{
	const std::optional<std::string> data = Environment("APPDATA");
	if (!data)
		return {};
	std::string path = *data;
	for (const std::string_view folder : { org, app }) {
		path.append("\\").append(folder);
		if (::CreateDirectoryW(Wide(path).c_str(), nullptr) == 0 && ::GetLastError() != ERROR_ALREADY_EXISTS)
			return {};
	}
	return path + "\\";
}

std::string ExecutableDir()
{
	std::wstring path(32768, L'\0'); // the longest name that Windows knows
	path.resize(::GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size())));
	const std::string name = Utf8(path);
	return name.substr(0, name.rfind('\\') + 1);
}

} // namespace devilution::host

#else

#include <cerrno>
#include <cstdlib>

#include <climits>
#include <sys/stat.h>
#include <unistd.h>

namespace devilution::host {

std::string DefaultPrefPath(std::string_view org, std::string_view app)
{
	std::string path;
	if (const char *xdg = std::getenv("XDG_DATA_HOME"); xdg != nullptr) {
		path = xdg;
		if (path.empty() || path.back() != '/')
			path += '/';
	} else if (const char *home = std::getenv("HOME"); home != nullptr) {
		path = home;
		if (path.empty() || path.back() != '/')
			path += '/';
		path += ".local/share/";
	} else {
		return {};
	}
	path.append(org).append("/").append(app).append("/");

	for (size_t slash = path.find('/', 1); slash != std::string::npos; slash = path.find('/', slash + 1)) {
		if (mkdir(path.substr(0, slash).c_str(), 0700) != 0 && errno != EEXIST)
			return {};
	}
	return path;
}

std::string ExecutableDir()
{
	char buffer[PATH_MAX];
	const ssize_t length = readlink("/proc/self/exe", buffer, sizeof(buffer));
	if (length <= 0 || static_cast<size_t>(length) == sizeof(buffer))
		return {};
	const std::string_view path(buffer, static_cast<size_t>(length));
	return std::string(path.substr(0, path.rfind('/') + 1));
}

} // namespace devilution::host

#endif
