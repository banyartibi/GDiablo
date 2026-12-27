#pragma once

#include <optional>
#include <string>

namespace devilution::host {

/**
 * An environment variable as it is now; none if it is not set or empty. On Windows std::getenv() only knows what was there
 * when the program started, not what Godot's OS.set_environment() has set since (plan item 22).
 */
std::optional<std::string> Environment(const char *name);

} // namespace devilution::host
