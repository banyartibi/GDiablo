#pragma once

#include <fmt/core.h>
#include <fmt/ranges.h>

#include "host/log.hpp"
#include "utils/stdcompat/string_view.hpp"
#include "utils/str_cat.hpp"


namespace devilution {

// Local definition to fix compilation issue due to header conflict.
[[noreturn]] void app_fatal(string_view);

// The numbers are SDL's log categories; host/log.cpp keys its default priorities on them.
enum class LogCategory {
	Application = 0,
	Error = 1,
	Assert = 2,
	System = 3,
	Audio = 4,
	Video = 5,
	Render = 6,
	Input = 7,
	Test = 8,
};

constexpr auto defaultCategory = LogCategory::Application;

using LogPriority = host::LogPriority;

namespace detail {

template <typename... Args>
std::string format(string_view fmt, Args &&...args)
{
	FMT_TRY
	{
		return fmt::format(fmt::runtime(fmt), std::forward<Args>(args)...);
	}
	FMT_CATCH(const fmt::format_error &e)
	{
#if FMT_EXCEPTIONS
		// e.what() is undefined if exceptions are disabled, so we wrap the whole block
		// with an `FMT_EXCEPTIONS` check.
		std::string error = StrCat("Format error, fmt: ", fmt, " error: ", e.what());
		host::LogMessage(static_cast<int>(defaultCategory), LogPriority::Critical, error);
		app_fatal(error);
#endif
	}
}

} // namespace detail

template <typename... Args>
void Log(string_view fmt, Args &&...args)
{
	auto str = detail::format(fmt, std::forward<Args>(args)...);
	host::LogMessage(static_cast<int>(defaultCategory), LogPriority::Info, str);
}

template <typename... Args>
void LogVerbose(LogCategory category, string_view fmt, Args &&...args)
{
	auto str = detail::format(fmt, std::forward<Args>(args)...);
	host::LogMessage(static_cast<int>(category), LogPriority::Verbose, str);
}

template <typename... Args>
void LogVerbose(string_view fmt, Args &&...args)
{
	LogVerbose(defaultCategory, fmt, std::forward<Args>(args)...);
}

template <typename... Args>
void LogDebug(LogCategory category, string_view fmt, Args &&...args)
{
	auto str = detail::format(fmt, std::forward<Args>(args)...);
	host::LogMessage(static_cast<int>(category), LogPriority::Debug, str);
}

template <typename... Args>
void LogDebug(string_view fmt, Args &&...args)
{
	LogDebug(defaultCategory, fmt, std::forward<Args>(args)...);
}

template <typename... Args>
void LogInfo(LogCategory category, string_view fmt, Args &&...args)
{
	auto str = detail::format(fmt, std::forward<Args>(args)...);
	host::LogMessage(static_cast<int>(category), LogPriority::Info, str);
}

template <typename... Args>
void LogInfo(string_view fmt, Args &&...args)
{
	LogInfo(defaultCategory, fmt, std::forward<Args>(args)...);
}

template <typename... Args>
void LogWarn(LogCategory category, string_view fmt, Args &&...args)
{
	auto str = detail::format(fmt, std::forward<Args>(args)...);
	host::LogMessage(static_cast<int>(category), LogPriority::Warn, str);
}

template <typename... Args>
void LogWarn(string_view fmt, Args &&...args)
{
	LogWarn(defaultCategory, fmt, std::forward<Args>(args)...);
}

template <typename... Args>
void LogError(LogCategory category, string_view fmt, Args &&...args)
{
	auto str = detail::format(fmt, std::forward<Args>(args)...);
	host::LogMessage(static_cast<int>(category), LogPriority::Error, str);
}

template <typename... Args>
void LogError(string_view fmt, Args &&...args)
{
	LogError(defaultCategory, fmt, std::forward<Args>(args)...);
}

template <typename... Args>
void LogCritical(LogCategory category, string_view fmt, Args &&...args)
{
	auto str = detail::format(fmt, std::forward<Args>(args)...);
	host::LogMessage(static_cast<int>(category), LogPriority::Critical, str);
}

template <typename... Args>
void LogCritical(string_view fmt, Args &&...args)
{
	LogCritical(defaultCategory, fmt, std::forward<Args>(args)...);
}

template <typename... Args>
void LogMessageV(LogCategory category, LogPriority priority, string_view fmt, Args &&...args)
{
	auto str = detail::format(fmt, std::forward<Args>(args)...);
	host::LogMessage(static_cast<int>(category), priority, str);
}

template <typename... Args>
void LogMessageV(string_view fmt, Args &&...args)
{
	LogMessageV(defaultCategory, fmt, std::forward<Args>(args)...);
}

} // namespace devilution
