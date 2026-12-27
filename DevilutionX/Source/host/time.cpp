#include "host/time.hpp"

#include <algorithm>
#include <chrono>
#include <thread>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace devilution::host {

uint32_t GetTicks()
{
	using Clock = std::chrono::steady_clock;
	static const Clock::time_point start = Clock::now();
	return static_cast<uint32_t>(std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - start).count());
}

void Delay(uint32_t ms)
{
	DelayUntil(std::chrono::steady_clock::now() + std::chrono::milliseconds(ms));
}

void DelayUntil(std::chrono::steady_clock::time_point when)
{
#ifdef _WIN32
	// MinGW's sleep_until() waits in steps of 16 ms (measured 2026-12-27: 1 ms takes 16). Windows' own Sleep() is as fine as
	// the timer the program has asked for, and Godot asks for 1 ms.
	using Milliseconds = std::chrono::milliseconds;
	for (auto left = when - std::chrono::steady_clock::now(); left.count() > 0; left = when - std::chrono::steady_clock::now())
		::Sleep(static_cast<DWORD>(std::max<Milliseconds::rep>(1, std::chrono::duration_cast<Milliseconds>(left).count())));
#else
	std::this_thread::sleep_until(when);
#endif
}

} // namespace devilution::host
