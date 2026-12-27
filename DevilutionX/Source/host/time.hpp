/**
 * @file host/time.hpp
 *
 * Time for the core without SDL (plan item 87).
 */
#pragma once

#include <chrono>
#include <cstdint>

namespace devilution::host {

/** Milliseconds since the first call, on a clock that never jumps. */
uint32_t GetTicks();
void Delay(uint32_t ms);
/** Not at all when the moment is over. */
void DelayUntil(std::chrono::steady_clock::time_point when);

} // namespace devilution::host
