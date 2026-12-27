// host/frame_beat.hpp (plan item 88): the engine waits for the moment in which Godot's frame has read all it wants.
#include "host_test.hpp"

#include <chrono>
#include <thread>

#include "host/frame_beat.hpp"

using namespace devilution;
using namespace std::chrono_literals;
using Clock = std::chrono::steady_clock;

HOST_TEST(frame_beat_ends_the_wait)
{
	host::FrameBeat beat;
	std::thread godot([&] {
		std::this_thread::sleep_for(20ms);
		beat.Beat();
	});
	const auto from = Clock::now();
	CHECK(beat.WaitForNext(1000ms));
	const auto took = Clock::now() - from;
	CHECK(took >= 15ms && took < 500ms);
	godot.join();
}

HOST_TEST(frame_beat_before_the_wait_is_over)
{
	host::FrameBeat beat;
	beat.Beat();
	const auto from = Clock::now();
	CHECK(!beat.WaitForNext(30ms));
	CHECK(Clock::now() - from >= 30ms);
}

HOST_TEST(frame_beat_knows_whether_anyone_beats)
{
	host::FrameBeat beat;
	CHECK(!beat.Beats(200ms));
	beat.Beat();
	CHECK(beat.Beats(200ms));
	std::this_thread::sleep_for(30ms);
	CHECK(!beat.Beats(20ms));
}
