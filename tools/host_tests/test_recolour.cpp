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

HOST_TEST(recolour_makes_the_warlock_a_little_lighter_in_his_own_colours)
{
	const std::array<uint8_t, 256> table = WarlockTable(false);
	for (int i = 0; i < 256; i++) {
		const int to = table[i];
		if (i < 128 || i == 255) {
			CHECK(to == i);
			continue;
		}
		CHECK(RampOf(to) == RampOf(i));
		CHECK(to == RampStarts[RampOf(i)] || (to < i && i - to <= 2));
	}
}

HOST_TEST(recolour_makes_only_the_cloud_of_his_spells_red)
{
	const std::array<uint8_t, 256> calm = WarlockTable(false);
	const std::array<uint8_t, 256> spell = WarlockTable(true);
	for (int i = 0; i < 256; i++) {
		if (RampOf(i) == RampOf(128) && i >= 128)
			CHECK(RampOf(spell[i]) == RampOf(136));
		else if (RampOf(i) == RampOf(176))
			CHECK(RampOf(spell[i]) == RampOf(224));
		else
			CHECK(spell[i] == calm[i]);
	}
	for (int i = 177; i < 192; i++)
		CHECK(spell[i] >= spell[i - 1]); // light stays light
}
