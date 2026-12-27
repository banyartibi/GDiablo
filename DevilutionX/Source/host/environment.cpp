#include "host/environment.hpp"

#ifdef _WIN32
#include "host/windows_text.hpp"
#else
#include <cstdlib>
#endif

namespace devilution::host {

std::optional<std::string> Environment(const char *name)
{
#ifdef _WIN32
	const std::wstring wideName = Wide(name);
	std::wstring value;
	DWORD size = ::GetEnvironmentVariableW(wideName.c_str(), nullptr, 0);
	while (size > value.size()) { // with the end's zero; another thread can make it longer in between
		value.resize(size);
		size = ::GetEnvironmentVariableW(wideName.c_str(), value.data(), static_cast<DWORD>(value.size()));
	}
	if (size == 0)
		return std::nullopt;
	value.resize(size);
	return Utf8(value);
#else
	const char *value = std::getenv(name);
	if (value == nullptr || value[0] == '\0')
		return std::nullopt;
	return value;
#endif
}

} // namespace devilution::host
