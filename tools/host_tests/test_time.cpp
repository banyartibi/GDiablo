// host/time.hpp (plan item 87, Task 8).
#include "host_test.hpp"

#include <chrono>
#include <cstdint>

#include "host/time.hpp"

using namespace devilution;

HOST_TEST(time_ticks_monotonic_and_delay)
{
	const uint32_t first = host::GetTicks();
	const uint32_t second = host::GetTicks();
	CHECK(second >= first);
	host::Delay(20);
	const uint32_t elapsed = host::GetTicks() - second;
	CHECK(elapsed >= 20);
	CHECK(elapsed <= 60);
}

// The frames of the engine wait a few milliseconds at a time. The waiting of MinGW's own library goes in steps of 16 ms.
HOST_TEST(time_short_delays_are_short)
{
	const uint32_t start = host::GetTicks();
	for (int i = 0; i < 20; i++)
		host::Delay(1);
	CHECK(host::GetTicks() - start >= 20);
	CHECK(host::GetTicks() - start <= 100);
}

HOST_TEST(time_delay_until)
{
	using Clock = std::chrono::steady_clock;
	const Clock::time_point start = Clock::now();
	for (int i = 1; i <= 20; i++) {
		host::DelayUntil(start + i * std::chrono::microseconds(2500));
		CHECK(Clock::now() >= start + i * std::chrono::microseconds(2500));
	}
	CHECK(Clock::now() - start <= std::chrono::milliseconds(100));
	const Clock::time_point past = Clock::now();
	host::DelayUntil({});
	CHECK(Clock::now() - past <= std::chrono::milliseconds(5));
}
