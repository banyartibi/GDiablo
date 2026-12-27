/**
 * @file appfat.cpp
 *
 * Implementation of error dialogs.
 */

#include <config.h>

#include <thread>

#include <fmt/format.h>

#if defined(__linux__) && defined(__GLIBC__)
#include <cstdio>
#include <execinfo.h>
#include <pthread.h>
#endif

#include "diablo.h"
#include "host/log.hpp"
#include "host/time.hpp"
#include "multi.h"
#include "storm/storm_net.hpp"
#include "utils/language.h"
#include "utils/str_cat.hpp"

namespace devilution {

namespace {

/** Set to true when a fatal error is encountered and the application should shut down. */
bool Terminating = false;
/** Thread id of the last callee to FreeDlg(). */
std::thread::id CleanupThreadId;

/**
 * @brief Cleans up after a fatal application error.
 */
void FreeDlg()
{
	if (Terminating && CleanupThreadId != std::this_thread::get_id())
		host::Delay(20000);

	Terminating = true;
	CleanupThreadId = std::this_thread::get_id();

	if (gbIsMultiplayer) {
		if (SNetLeaveGame(3))
			host::Delay(2000);
	}

	SNetDestroy();
}

} // namespace

void app_fatal(string_view str)
{
	FreeDlg();
	host::ShowFatalError(_("Error").data(), std::string(str).c_str());
	diablo_quit(1);
}

#ifdef _DEBUG
void assert_fail(int nLineNo, const char *pszFile, const char *pszFail)
{
#if defined(__linux__) && defined(__GLIBC__)
	// D1DE plan item 57: the GDExtension runs the core on its own thread; print which thread failed and where,
	// before the error dialog (which can block that thread for good under the bridge).
	{
		char threadName[32] = "?";
		pthread_getname_np(pthread_self(), threadName, sizeof(threadName));
		std::fprintf(stderr, "[D1DE assert] %s:%d (%s) on thread '%s'\n", pszFile, nLineNo, pszFail, threadName);
		void *frames[48];
		const int n = backtrace(frames, 48);
		backtrace_symbols_fd(frames, n, 2);
		std::fflush(stderr);
	}
#endif
	app_fatal(StrCat("assertion failed (", pszFile, ":", nLineNo, ")\n", pszFail));
}
#endif

void ErrDlg(const char *title, string_view error, string_view logFilePath, int logLineNr)
{
	FreeDlg();

	std::string text = fmt::format(fmt::runtime(_(/* TRANSLATORS: Error message that displays relevant information for bug report */ "{:s}\n\nThe error occurred at: {:s} line {:d}")), error, logFilePath, logLineNr);

	host::ShowFatalError(title, text.c_str());
	diablo_quit(1);
}

void InsertCDDlg(string_view archiveName)
{
	std::string text = fmt::format(
	    fmt::runtime(_("Unable to open main data archive ({:s}).\n"
	                   "\n"
	                   "Make sure that it is in the game folder.")),
	    archiveName);

	host::ShowFatalError(_("Data File Error").data(), text.c_str());
	diablo_quit(1);
}

void DirErrorDlg(string_view error)
{
	std::string text = fmt::format(fmt::runtime(_(/* TRANSLATORS: Error when Program is not allowed to write data */ "Unable to write to location:\n{:s}")), error);

	host::ShowFatalError(_("Read-Only Directory Error").data(), text.c_str());
	diablo_quit(1);
}

} // namespace devilution
