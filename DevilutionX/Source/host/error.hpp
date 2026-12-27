/**
 * @file host/error.hpp
 *
 * The last error message of the core without SDL (plan item 87), for the dialogs and logs that show why something
 * failed. Kept per thread, as SDL_SetError() and SDL_GetError() did.
 */
#pragma once

#include <string>
#include <utility>

namespace devilution::host {

inline std::string &LastError()
{
	thread_local std::string message;
	return message;
}

/** "" clears it. */
inline void SetError(std::string message)
{
	LastError() = std::move(message);
}

/** "" when the thread has no error. */
inline const std::string &GetError()
{
	return LastError();
}

} // namespace devilution::host
