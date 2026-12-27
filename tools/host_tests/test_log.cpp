// host/log.hpp (plan item 87, Task 8).
#include "host_test.hpp"

#include <string>

#include <SDL.h>

#include "host/log.hpp"

using namespace devilution;

namespace {

int g_category;
host::LogPriority g_priority;
std::string g_message;
int g_calls;

void CaptureSink(int category, host::LogPriority priority, const char *message)
{
	g_category = category;
	g_priority = priority;
	g_message = message;
	++g_calls;
}

} // namespace

// Before any test changes the priorities: the same messages get through as with SDL.
HOST_TEST(log_a_default_priorities_match_sdl)
{
	for (int category = 0; category <= SDL_LOG_CATEGORY_CUSTOM; ++category)
		CHECK(static_cast<int>(host::GetLogPriority(category)) == static_cast<int>(SDL_LogGetPriority(category)));
}

HOST_TEST(log_sink_receives_category_priority_text)
{
	host::SetLogSink(CaptureSink);
	g_calls = 0;
	host::LogMessage(SDL_LOG_CATEGORY_AUDIO, host::LogPriority::Error, "50% of \"a\"\r\n");
	CHECK(g_calls == 1);
	CHECK(g_category == SDL_LOG_CATEGORY_AUDIO);
	CHECK(g_priority == host::LogPriority::Error);
	CHECK(g_message == "50% of \"a\""); // no format expansion; the final line end is dropped as SDL did
	host::SetLogSink(nullptr);
}

HOST_TEST(log_priority_filters)
{
	host::SetLogSink(CaptureSink);
	g_calls = 0;
	host::LogMessage(SDL_LOG_CATEGORY_APPLICATION, host::LogPriority::Verbose, "hidden");
	CHECK(g_calls == 0);
	host::SetAllLogPriorities(host::LogPriority::Verbose);
	CHECK(host::GetLogPriority(SDL_LOG_CATEGORY_AUDIO) == host::LogPriority::Verbose);
	host::LogMessage(SDL_LOG_CATEGORY_APPLICATION, host::LogPriority::Verbose, "shown");
	CHECK(g_calls == 1);
	host::ResetLogPriorities();
	CHECK(host::GetLogPriority(SDL_LOG_CATEGORY_APPLICATION) == host::LogPriority::Info);
	host::SetLogSink(nullptr);
}

HOST_TEST(log_fatal_error_reaches_handler_and_log)
{
	static std::string title;
	static std::string text;
	static int calls = 0;
	host::SetLogSink(CaptureSink);
	host::SetFatalErrorHandler([](const char *t, const char *m) { title = t; text = m; ++calls; });
	g_calls = 0;
	host::ShowFatalError("Data File Error", "Unable to open main data archive");
	CHECK(calls == 1);
	CHECK(title == "Data File Error");
	CHECK(text == "Unable to open main data archive");
	CHECK(g_calls == 1); // also logged, so a run without a window says why it stopped
	CHECK(g_message == "Data File Error: Unable to open main data archive");

	host::SetFatalErrorHandler(nullptr);
	host::ShowFatalError("Error", "no handler");
	CHECK(calls == 1);
	CHECK(g_calls == 2);
	host::SetLogSink(nullptr);
}
