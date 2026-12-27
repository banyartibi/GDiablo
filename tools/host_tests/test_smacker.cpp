// The vendored libsmackerdec (plan item 87, Task 13).
#include "host_test.hpp"

#include <SmackerDecoder.h>

#include <cstring>
#include <new>

// gendata\loopdend.smk, the loop after the Diablo ending, has no sound. Its track fields were never set, so the
// engine read a sample rate and a channel count from whatever the memory held.
HOST_TEST(smacker_without_audio_reports_no_track)
{
	alignas(SmackerDecoder) static unsigned char memory[sizeof(SmackerDecoder)];
	std::memset(memory, 0xAB, sizeof(memory));
	asm volatile("" : : "r"(memory) : "memory"); // or GCC drops the memset: the constructor starts a new lifetime
	auto *decoder = new (memory) SmackerDecoder();
	const SmackerAudioInfo info = decoder->GetAudioTrackDetails(0);
	CHECK(info.bitsPerSample == 0);
	CHECK(info.nChannels == 0);
	CHECK(info.sampleRate == 0);
	CHECK(info.idealBufferSize == 0);
	int16_t sample = 0;
	CHECK(decoder->GetAudioData(0, &sample) == 0);
	decoder->~SmackerDecoder();
}
