// pact/recolour.hpp (plan item 105): the table that turns a sprite dark red.
#include "host_test.hpp"

#include <algorithm>

#include "pact/recolour.hpp"

using namespace devilution;

namespace {

int Luminance(host::Color c)
{
	return 299 * c.r + 587 * c.g + 114 * c.b;
}

/** Like the game's: the level's own colours below 128, above them ramps of blue, red, yellow, brown and grey. */
std::array<host::Color, 256> MadeUpPalette()
{
	std::array<host::Color, 256> palette {};
	for (int i = 1; i < 128; i++)
		palette[i] = { static_cast<uint8_t>(255 - i), 0, 0, 255 }; // reds he must not borrow: every level has others here
	for (int i = 0; i < 127; i++) {
		const auto v = static_cast<uint8_t>(255 - 15 * (i % 16));
		const auto half = static_cast<uint8_t>(v / 2);
		const auto dark = static_cast<uint8_t>(v / 8);
		constexpr int Ramps = 5;
		const std::array<host::Color, Ramps> ramps { { { dark, dark, v, 255 }, { v, dark, dark, 255 }, { v, v, dark, 255 }, { v, half, dark, 255 }, { v, v, v, 255 } } };
		palette[128 + i] = ramps[(i / 16) % Ramps];
	}
	palette[255] = { 255, 255, 255, 255 };
	return palette;
}

} // namespace

HOST_TEST(recolour_leaves_the_levels_colours_and_both_ends)
{
	const std::array<uint8_t, 256> table = DarkRedTable(MadeUpPalette());
	for (int i = 0; i < 128; i++)
		CHECK(static_cast<int>(table[i]) == i);
	CHECK(static_cast<int>(table[255]) == 255);
}

HOST_TEST(recolour_turns_the_rest_red_from_the_shared_half)
{
	const std::array<host::Color, 256> palette = MadeUpPalette();
	const std::array<uint8_t, 256> table = DarkRedTable(palette);
	for (int i = 128; i < 255; i++) {
		CHECK(table[i] >= 128 && table[i] < 255);
		const host::Color c = palette[table[i]];
		CHECK(c.r > c.g && c.r > c.b);
	}
}

HOST_TEST(recolour_keeps_light_and_dark_apart)
{
	const std::array<host::Color, 256> palette = MadeUpPalette();
	const std::array<uint8_t, 256> table = DarkRedTable(palette);
	int shades = 0;
	for (int i = 128; i < 255; i++) {
		for (int j = 128; j < 255; j++) {
			if (Luminance(palette[i]) > Luminance(palette[j]))
				CHECK(Luminance(palette[table[i]]) >= Luminance(palette[table[j]]));
		}
		shades += std::count(table.begin() + 128, table.begin() + 255, static_cast<uint8_t>(i)) > 0 ? 1 : 0;
	}
	CHECK(shades >= 12); // of the 16 reds: a face stays a face
}

HOST_TEST(recolour_without_any_red_changes_nothing)
{
	const std::array<uint8_t, 256> table = DarkRedTable({});
	for (int i = 0; i < 256; i++)
		CHECK(static_cast<int>(table[i]) == i);
}

namespace {

// The game's ramps from 128 on (engine/palette.h): four of 8 shades, then beige, blue, yellow, orange, red of 16 and 15 greys; the lightest first.
constexpr std::array<int, 11> RampStarts { 128, 136, 144, 152, 160, 176, 192, 208, 224, 240, 255 };

int RampOf(int i)
{
	return static_cast<int>(std::upper_bound(RampStarts.begin(), RampStarts.end(), i) - RampStarts.begin()) - 1;
}

} // namespace

HOST_TEST(recolour_dresses_the_warrior_as_the_warlock)
{
	const std::array<uint8_t, 256> table = WarlockTable();
	const auto to = [&table](int from) { return RampOf(table[from]); };
	for (int i = 0; i < 128; i++)
		CHECK(table[i] == i);
	CHECK(table[255] == 255);
	for (int i = 240; i < 255; i++)
		CHECK(to(i) == RampOf(224)); // steel is red
	for (int i = 208; i < 224; i++)
		CHECK(to(i) == RampOf(224)); // and so is leather
	for (int i = 176; i < 192; i++)
		CHECK(to(i) == RampOf(240)); // blue cloth is black
	for (int i = 160; i < 176; i++)
		CHECK(to(i) == RampOf(160)); // skin stays skin
	for (int ramp : { 160, 176, 192, 208, 224 }) {
		for (int i = ramp + 1; i < ramp + 16; i++)
			CHECK(table[i] >= table[i - 1]); // light stays light
	}
}

HOST_TEST(the_warriors_pictures_keep_the_warlocks_time)
{
	// the Warlock's frames, their action, the Warrior's pictures, their action
	for (const std::array<int, 4> &m : { std::array<int, 4> { 12, 8, 20, 14 }, { 16, 12, 16, 11 }, { 20, 12, 16, 9 }, { 24, 16, 20, 10 }, { 8, 0, 6, 0 }, { 6, 0, 2, 0 }, { 8, 0, 10, 0 }, { 8, 0, 8, 0 }, { 20, 0, 15, 0 } }) {
		int last = 0;
		for (int frame = 0; frame < m[0]; frame++) {
			const int picture = WarriorPicture(frame, m[0], m[1], m[2], m[3]);
			CHECK(picture >= last && picture < m[2]);
			last = picture;
		}
		CHECK(WarriorPicture(0, m[0], m[1], m[2], m[3]) == 0);
		CHECK(WarriorPicture(m[1], m[0], m[1], m[2], m[3]) == m[3]); // the blow is seen when it comes
		CHECK(WarriorPicture(m[0], m[0], m[1], m[2], m[3]) == m[2] - 1); // never past the end
	}
	for (int frame = 0; frame < 8; frame++)
		CHECK(WarriorPicture(frame, 8, 0, 8, 0) == frame);
}
