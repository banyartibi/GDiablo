// host/pcm_ring.hpp (plan item 87, Task 13).
#include "host_test.hpp"

#include <algorithm>
#include <cstdint>
#include <thread>
#include <vector>

#include "host/pcm_ring.hpp"

using namespace devilution;

HOST_TEST(ring_push_pop_wraps)
{
	host::PcmRing ring;
	ring.Reset(22050, 2, 8);
	CHECK(ring.SampleRate() == 22050 && ring.Channels() == 2);
	int16_t next = 0;
	int16_t expected = 0;
	for (int round = 0; round < 20; ++round) { // 5 frames at a time through 8: the ends wrap at every offset
		int16_t in[10];
		for (int16_t &sample : in)
			sample = next++;
		CHECK(ring.Push(in, 5) == 5);
		CHECK(ring.Available() == 5);
		int16_t out[16] = {};
		CHECK(ring.Pop(out, 8) == 5);
		for (int i = 0; i < 10; ++i)
			CHECK(out[i] == expected++);
	}
	CHECK(ring.Available() == 0);
	CHECK(ring.DroppedFrames() == 0);
}

HOST_TEST(ring_full_drops_and_counts)
{
	host::PcmRing ring;
	ring.Reset(22050, 1, 4);
	const int16_t in[6] = { 1, 2, 3, 4, 5, 6 };
	CHECK(ring.Push(in, 6) == 4);
	CHECK(ring.Push(in, 1) == 0);
	CHECK(ring.DroppedFrames() == 3);
	int16_t out[6] = {};
	CHECK(ring.Pop(out, 2) == 2);
	CHECK(out[0] == 1 && out[1] == 2);
	CHECK(ring.Push(in, 1) == 1);
	CHECK(ring.Pop(out, 6) == 3);
	CHECK(out[0] == 3 && out[1] == 4 && out[2] == 1);
}

HOST_TEST(ring_reset_drops_stale_frames)
{
	host::PcmRing ring;
	const int16_t in[4] = { 9, 9, 9, 9 };
	CHECK(ring.Push(in, 2) == 0); // no format yet
	ring.Reset(22050, 1, 3);
	CHECK(ring.Push(in, 4) == 3);
	ring.Reset(11025, 2, 4);
	CHECK(ring.Available() == 0 && ring.DroppedFrames() == 0);
	CHECK(ring.SampleRate() == 11025 && ring.Channels() == 2);
	const int16_t stereo[2] = { 5, -5 };
	int16_t out[8] = {};
	CHECK(ring.Push(stereo, 1) == 1);
	CHECK(ring.Pop(out, 4) == 1);
	CHECK(out[0] == 5 && out[1] == -5);
}

HOST_TEST(ring_pop_stereo_converts_and_duplicates_mono)
{
	host::PcmRing ring;
	float out[8] = {};
	ring.Reset(22050, 1, 4);
	const int16_t mono[2] = { 16384, -32768 };
	ring.Push(mono, 2);
	CHECK(ring.PopStereo(out, 4) == 2);
	CHECK(out[0] == 0.5F && out[1] == 0.5F && out[2] == -1.F && out[3] == -1.F);
	ring.Reset(22050, 2, 4);
	const int16_t stereo[4] = { 8192, 0, 0, -8192 };
	ring.Push(stereo, 2);
	CHECK(ring.PopStereo(out, 1) == 1);
	CHECK(out[0] == 0.25F && out[1] == 0.F);
	CHECK(ring.PopStereo(out, 4) == 1);
	CHECK(out[0] == 0.F && out[1] == -0.25F);
}

HOST_TEST(ring_two_threads_no_loss)
{
	host::PcmRing ring;
	ring.Reset(22050, 2, 1000);
	constexpr uint32_t Frames = 1000000;
	std::thread producer([&ring] {
		std::vector<int16_t> chunk;
		for (uint32_t sent = 0; sent < Frames;) {
			const uint32_t count = std::min<uint32_t>(1 + sent % 337, Frames - sent);
			chunk.clear();
			for (uint32_t i = sent; i < sent + count; ++i) {
				chunk.push_back(static_cast<int16_t>(i & 0xFFFF));
				chunk.push_back(static_cast<int16_t>(i >> 16));
			}
			while (ring.Available() + count > 1000)
				std::this_thread::yield();
			ring.Push(chunk.data(), count);
			sent += count;
		}
	});
	std::vector<int16_t> out(2 * 512);
	uint32_t received = 0;
	uint32_t wrong = 0;
	while (received < Frames) {
		const size_t count = ring.Pop(out.data(), 512);
		for (size_t i = 0; i < count; ++i, ++received) {
			const uint32_t value = static_cast<uint16_t>(out[2 * i]) | (static_cast<uint32_t>(static_cast<uint16_t>(out[2 * i + 1])) << 16);
			wrong += value != received ? 1 : 0;
		}
		if (count == 0)
			std::this_thread::yield();
	}
	producer.join();
	CHECK(wrong == 0);
	CHECK(ring.DroppedFrames() == 0);
}
