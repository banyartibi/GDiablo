/**
 * @file host/paths.hpp
 *
 * Folder lookups for the core without SDL (plan item 87). Same results as SDL2's Linux code, so saves and
 * diablo.ini stay where they are.
 */
#pragma once

#include <string>
#include <string_view>

namespace devilution::host {

/**
 * `$XDG_DATA_HOME/<org>/<app>/`, else `$HOME/.local/share/<org>/<app>/`. Creates the folders. Empty when neither
 * variable is set or a folder cannot be made.
 */
std::string DefaultPrefPath(std::string_view org, std::string_view app);

/** The folder of the running program with a trailing `/`; empty when it cannot be read. */
std::string ExecutableDir();

} // namespace devilution::host
