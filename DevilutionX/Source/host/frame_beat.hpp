/**
 * @file host/frame_beat.hpp
 *
 * The moment in each of Godot's frames after which it reads nothing more of the game (plan item 88). The engine's thread
 * waits for it, so that a game step, which locks all that a frame reads, falls into the rest of the frame.
 */
#pragma once

#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <mutex>

namespace devilution::host {

class FrameBeat {
	using Clock = std::chrono::steady_clock;

public:
	void Beat()
	{
		{
			const std::lock_guard<std::mutex> lock(mutex_);
			++beats_;
			last_ = Clock::now();
		}
		next_.notify_all();
	}

	/** @brief Until the next beat from now on, `longest` at most: then false. */
	bool WaitForNext(std::chrono::milliseconds longest)
	{
		std::unique_lock<std::mutex> lock(mutex_);
		const uint64_t before = beats_;
		return next_.wait_for(lock, longest, [&] { return beats_ != before; });
	}

	/** @brief Whether the last one is no older than this. */
	bool Beats(std::chrono::milliseconds within) const
	{
		const std::lock_guard<std::mutex> lock(mutex_);
		return beats_ != 0 && Clock::now() - last_ <= within;
	}

private:
	mutable std::mutex mutex_;
	std::condition_variable next_;
	uint64_t beats_ = 0;
	Clock::time_point last_;
};

} // namespace devilution::host
