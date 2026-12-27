// host/thread.hpp (plan item 88, stage 1, task 3).
#include "host_test.hpp"

#include <atomic>
#include <cstddef>
#include <string>

#include <pthread.h>
#include <unistd.h>
#ifdef _WIN32
#include "host/windows_text.hpp"
#endif

#include "host/thread.hpp"

using namespace devilution;

namespace {

size_t OwnStackSize()
{
#ifdef _WIN32
	ULONG_PTR low = 0;
	ULONG_PTR high = 0;
	::GetCurrentThreadStackLimits(&low, &high);
	return high - low;
#else
	pthread_attr_t attr;
	size_t size = 0;
	if (pthread_getattr_np(pthread_self(), &attr) == 0) {
		pthread_attr_getstacksize(&attr, &size);
		pthread_attr_destroy(&attr);
	}
	return size;
#endif
}

} // namespace

HOST_TEST(thread_has_the_stack_it_was_asked_for)
{
	constexpr size_t Asked = 24 * 1024 * 1024;
	std::atomic<size_t> got { 0 };
	host::Thread thread;
	CHECK(thread.Start([&got] { got = OwnStackSize(); }, Asked));
	thread.Join();
	CHECK(got.load() >= Asked);
}

HOST_TEST(thread_knows_itself_and_joins_once)
{
	host::Thread thread;
	CHECK(!thread.Joinable());
	CHECK(!thread.IsCurrent());
	std::atomic<bool> inside { false };
	CHECK(thread.Start([&] { while (!thread.Joinable()) usleep(100); inside = thread.IsCurrent(); }, 1024 * 1024));
	CHECK(thread.Joinable());
	CHECK(!thread.IsCurrent());
	thread.Join();
	CHECK(inside.load());
	CHECK(!thread.Joinable());
	CHECK(thread.Start([&] { inside = false; }, 1024 * 1024));
	thread.Join();
	CHECK(!inside.load());
}

HOST_TEST(thread_goes_on_after_detach)
{
	static std::atomic<bool> done { false };
	host::Thread thread;
	CHECK(thread.Start([] { usleep(20000); done = true; }, 1024 * 1024));
	thread.Detach();
	CHECK(!thread.Joinable());
	for (int i = 0; i < 200 && !done; i++)
		usleep(5000);
	CHECK(done.load());
}

// The game's end comes on the engine's thread, deep inside of it, while Godot goes on.
HOST_TEST(thread_leaves_from_deep_inside)
{
	static std::atomic<int> step { 0 };
	host::Thread thread;
	CHECK(thread.Start([] {
		const std::string text(100, 'x');
		step = 1;
		if (text.size() == 100)
			host::ExitThread();
		step = 2;
	}, 1024 * 1024));
	thread.Join();
	CHECK(step.load() == 1);
	CHECK(thread.Start([] { step = 3; }, 1024 * 1024));
	thread.Join();
	CHECK(step.load() == 3);
}
