#pragma once

#include <atomic>
#include <cstddef>
#include <functional>

#include <pthread.h>

namespace devilution::host {

/**
 * A thread with a stack of a chosen size. std::thread takes the system's default: 8 MB on Linux, but only about 1 MB on
 * Android, and the whole engine runs on one thread (plan item 88). Otherwise it is used like std::thread; one that is
 * still joinable at the end is left alone instead of ending the program.
 */
class Thread {
public:
	Thread() = default;
	Thread(const Thread &) = delete;
	Thread &operator=(const Thread &) = delete;

	/** @return false if the system gave no thread; the function is not called then. */
	bool Start(std::function<void()> function, size_t stackBytes);
	[[nodiscard]] bool Joinable() const;
	/** @return whether the caller runs on this thread. */
	[[nodiscard]] bool IsCurrent() const;
	void Join();
	void Detach();

private:
	pthread_t handle_ {};
	std::atomic<bool> joinable_ { false };
};

/** Ends the thread that calls it, from wherever it is; the program and its other threads go on. */
[[noreturn]] void ExitThread();

} // namespace devilution::host
