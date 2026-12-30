/**
 * @file engine/wav_length.hpp
 *
 * How long a WAV file plays, from its head alone: Godot plays the sounds, and the core has to know when a speech is over
 * (effect_is_playing(), plan item 154).
 */
#pragma once

#include <cstddef>
#include <cstdint>
#include <cstring>

namespace devilution {

/** In milliseconds; 0 when it is no WAV file, or its data does not begin within the given part. */
inline uint32_t WavLengthMs(const uint8_t *data, size_t size)
{
	const auto u32 = [data](size_t at) {
		return static_cast<uint32_t>(data[at]) | static_cast<uint32_t>(data[at + 1]) << 8 | static_cast<uint32_t>(data[at + 2]) << 16 | static_cast<uint32_t>(data[at + 3]) << 24;
	};
	if (data == nullptr || size < 12 || std::memcmp(data, "RIFF", 4) != 0 || std::memcmp(data + 8, "WAVE", 4) != 0)
		return 0;
	uint32_t bytesPerSecond = 0;
	for (uint64_t at = 12; at + 8 <= size;) {
		const uint32_t length = u32(static_cast<size_t>(at) + 4);
		if (std::memcmp(data + at, "fmt ", 4) == 0 && at + 20 <= size)
			bytesPerSecond = u32(static_cast<size_t>(at) + 16);
		else if (std::memcmp(data + at, "data", 4) == 0)
			return bytesPerSecond == 0 ? 0 : static_cast<uint32_t>(uint64_t { length } * 1000 / bytesPerSecond);
		at += uint64_t { 8 } + length + (length & 1); // a chunk begins at an even place
	}
	return 0;
}

} // namespace devilution
