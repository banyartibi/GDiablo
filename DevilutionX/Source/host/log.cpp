#include "host/log.hpp"

#include <atomic>
#include <cstdio>
#include <mutex>
#include <string>

namespace devilution::host {

namespace {

// SDL's category numbers, which utils/log.hpp's LogCategory keeps.
constexpr int CategoryApplication = 0;
constexpr int CategoryAssert = 2;
constexpr int CategoryTest = 8;

void StderrSink(int /*category*/, LogPriority priority, const char *message)
{
	static constexpr const char *Prefixes[] = { "", "VERBOSE", "DEBUG", "INFO", "WARN", "ERROR", "CRITICAL" };
	std::fprintf(stderr, "%s: %s\n", Prefixes[static_cast<uint8_t>(priority)], message);
}

std::mutex g_sinkMutex;
LogSink g_sink = StderrSink;
std::atomic<uint8_t> g_forcedPriority { 0 }; // 0 = the per-category defaults apply
std::atomic<FatalErrorHandler> g_fatalErrorHandler { nullptr };

} // namespace

void SetLogSink(LogSink sink)
{
	const std::lock_guard<std::mutex> lock(g_sinkMutex);
	g_sink = sink != nullptr ? sink : StderrSink;
}

void LogMessage(int category, LogPriority priority, std::string_view message)
{
	if (priority < GetLogPriority(category))
		return;
	if (!message.empty() && message.back() == '\n') {
		message.remove_suffix(1);
		if (!message.empty() && message.back() == '\r')
			message.remove_suffix(1);
	}
	const std::string text(message);
	const std::lock_guard<std::mutex> lock(g_sinkMutex);
	g_sink(category, priority, text.c_str());
}

LogPriority GetLogPriority(int category)
{
	const uint8_t forced = g_forcedPriority.load(std::memory_order_relaxed);
	if (forced != 0)
		return static_cast<LogPriority>(forced);
	switch (category) {
	case CategoryApplication:
		return LogPriority::Info;
	case CategoryAssert:
		return LogPriority::Warn;
	case CategoryTest:
		return LogPriority::Verbose;
	default:
		return LogPriority::Error;
	}
}

void SetAllLogPriorities(LogPriority priority)
{
	g_forcedPriority.store(static_cast<uint8_t>(priority), std::memory_order_relaxed);
}

void ResetLogPriorities()
{
	g_forcedPriority.store(0, std::memory_order_relaxed);
}

void SetFatalErrorHandler(FatalErrorHandler handler)
{
	g_fatalErrorHandler.store(handler);
}

void ShowFatalError(const char *title, const char *text)
{
	LogMessage(CategoryApplication, LogPriority::Critical, std::string(title) + ": " + text);
	if (const FatalErrorHandler handler = g_fatalErrorHandler.load(); handler != nullptr)
		handler(title, text);
}

} // namespace devilution::host
