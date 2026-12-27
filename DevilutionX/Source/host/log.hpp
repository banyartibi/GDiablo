/**
 * @file host/log.hpp
 *
 * Log output of the core without SDL (plan item 87). utils/log.hpp formats and calls this.
 */
#pragma once

#include <cstdint>
#include <string_view>

namespace devilution::host {

/** Values and order are SDL_LogPriority's. */
enum class LogPriority : uint8_t {
	Verbose = 1,
	Debug,
	Info,
	Warn,
	Error,
	Critical,
};

/** Called with one message at a time, from any engine thread. */
using LogSink = void (*)(int category, LogPriority priority, const char *message);

/** nullptr restores the default sink, which writes "<PRIORITY>: <message>" to stderr. */
void SetLogSink(LogSink sink);

/** Passes the message to the sink when its priority is at least the category's. */
void LogMessage(int category, LogPriority priority, std::string_view message);

/** The lowest priority that is logged for a category. */
LogPriority GetLogPriority(int category);
void SetAllLogPriorities(LogPriority priority);
void ResetLogPriorities();

/** Receives an error that the engine cannot show itself. Called on the engine thread. */
using FatalErrorHandler = void (*)(const char *title, const char *text);

/** The bridge hands the error to Godot, which shows it. nullptr = the error is only logged. */
void SetFatalErrorHandler(FatalErrorHandler handler);

/**
 * Logs the error and passes it to the handler. Returns at once: it does not wait for the player, and it does not end
 * the engine. After an error it cannot go on from, the caller quits (diablo_quit()).
 */
void ShowFatalError(const char *title, const char *text);

} // namespace devilution::host
