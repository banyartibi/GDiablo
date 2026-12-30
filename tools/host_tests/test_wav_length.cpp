// engine/wav_length.hpp (plan item 154): Gharbad attacked before he had said his say, because nobody knew how long it takes.
#include "host_test.hpp"

#include <string>
#include <vector>

#include "engine/wav_length.hpp"

using namespace devilution;

namespace {

std::string Number(uint32_t v)
{
	return { static_cast<char>(v), static_cast<char>(v >> 8), static_cast<char>(v >> 16), static_cast<char>(v >> 24) };
}

std::string Format(uint32_t bytesPerSecond)
{
	return "fmt " + Number(16) + std::string("\1\0\1\0", 4) + Number(22050) + Number(bytesPerSecond) + std::string("\1\0\10\0", 4);
}

uint32_t Length(const std::string &file)
{
	return WavLengthMs(reinterpret_cast<const uint8_t *>(file.data()), file.size());
}

const std::string Head = "RIFF" + Number(0) + "WAVE";

} // namespace

HOST_TEST(wav_length_from_the_head_alone)
{
	CHECK(Length(Head + Format(22050) + "data" + Number(22050 * 9 + 11025)) == 9500);
	CHECK(Length(Head + Format(88200) + "data" + Number(88200 * 60)) == 60000);
}

HOST_TEST(wav_length_passes_over_other_chunks)
{
	CHECK(Length(Head + "LIST" + Number(3) + "abc" + std::string(1, '\0') + Format(22050) + "fact" + Number(4) + Number(7) + "data" + Number(22050)) == 1000);
}

HOST_TEST(wav_length_of_what_is_none_is_zero)
{
	CHECK(WavLengthMs(nullptr, 0) == 0);
	CHECK(Length("") == 0);
	CHECK(Length("ID3 an MP3 file, or whatever it may be") == 0);
	CHECK(Length(Head) == 0);
	CHECK(Length(Head + "data" + Number(1000)) == 0);              // no format before it
	CHECK(Length(Head + Format(0) + "data" + Number(1000)) == 0);
	CHECK(Length(Head + Format(22050) + "junk" + Number(0xFFFFFFFF) + "data" + Number(1)) == 0);
	CHECK(Length(Head + Format(22050).substr(0, 14)) == 0);
}
