/**
 * @file host/pcm_ring.hpp
 *
 * The decoded sound of a cutscene on its way from the engine thread to Godot (plan item 87).
 *
 * A mutex guards it: both sides only copy a few hundred frames, neither is an audio thread (Godot's generator has its
 * own buffer), and Reset() may change the format and the size while the other side reads.
 */
#pragma once

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <mutex>
#include <vector>

namespace devilution::host {

class PcmRing {
public:
	/** Empties the ring and sets the format of what comes next. Until then, and after zeros, it takes nothing. */
	void Reset(int sampleRate, int channels, size_t capacityFrames)
	{
		const std::lock_guard<std::mutex> lock(mutex_);
		sampleRate_ = sampleRate;
		channels_ = channels;
		capacity_ = capacityFrames;
		samples_.assign(capacityFrames * static_cast<size_t>(channels), 0);
		first_ = 0;
		count_ = 0;
		dropped_ = 0;
	}

	/** Returns the frames taken; what does not fit is dropped and counted. */
	size_t Push(const int16_t *interleaved, size_t frames)
	{
		const std::lock_guard<std::mutex> lock(mutex_);
		const size_t taken = std::min(frames, capacity_ - count_);
		for (size_t i = 0; i < taken; ++i) {
			const size_t slot = (first_ + count_ + i) % capacity_;
			std::copy_n(interleaved + i * channels_, channels_, &samples_[slot * channels_]);
		}
		count_ += taken;
		dropped_ += frames - taken;
		return taken;
	}

	/** Returns the frames copied to `out`, interleaved as they were pushed. */
	size_t Pop(int16_t *out, size_t maxFrames)
	{
		return Take(maxFrames, [&](const int16_t *frame) {
			out = std::copy_n(frame, channels_, out);
		});
	}

	/** The same as left/right pairs in -1..1; mono goes to both sides. */
	size_t PopStereo(float *out, size_t maxFrames)
	{
		constexpr float Scale = std::numeric_limits<int16_t>::max() + 1.F;
		return Take(maxFrames, [&](const int16_t *frame) {
			*out++ = frame[0] / Scale;
			*out++ = frame[channels_ > 1 ? 1 : 0] / Scale;
		});
	}

	size_t Available() const
	{
		const std::lock_guard<std::mutex> lock(mutex_);
		return count_;
	}

	uint64_t DroppedFrames() const
	{
		const std::lock_guard<std::mutex> lock(mutex_);
		return dropped_;
	}

	int SampleRate() const
	{
		const std::lock_guard<std::mutex> lock(mutex_);
		return sampleRate_;
	}

	int Channels() const
	{
		const std::lock_guard<std::mutex> lock(mutex_);
		return channels_;
	}

private:
	template <typename Fn>
	size_t Take(size_t maxFrames, Fn &&onFrame)
	{
		const std::lock_guard<std::mutex> lock(mutex_);
		const size_t taken = std::min(maxFrames, count_);
		for (size_t i = 0; i < taken; ++i)
			onFrame(&samples_[(first_ + i) % capacity_ * channels_]);
		if (taken > 0)
			first_ = (first_ + taken) % capacity_;
		count_ -= taken;
		return taken;
	}

	mutable std::mutex mutex_;
	std::vector<int16_t> samples_;
	int sampleRate_ = 0;
	int channels_ = 0;
	size_t capacity_ = 0;
	size_t first_ = 0;
	size_t count_ = 0;
	uint64_t dropped_ = 0;
};

} // namespace devilution::host
