#include "pact/recolour.hpp"

#include <algorithm>
#include <cstdlib>
#include <numeric>
#include <vector>

#include "engine/palette.h"

namespace devilution {

namespace {

constexpr int First = 128;
constexpr int Last = 254;

int Luminance(host::Color c)
{
	return 299 * c.r + 587 * c.g + 114 * c.b;
}

/** Blood, not skin, rust or fire; the darkest shades of the game's reds are paler than the rest. */
bool IsRed(host::Color c)
{
	return c.r > (c.r < 24 ? 2 : 3) * std::max(c.g, c.b) && c.g <= c.b + c.r / 8;
}

} // namespace

std::array<uint8_t, 256> DarkRedTable(const std::array<host::Color, 256> &palette)
{
	std::array<uint8_t, 256> table;
	std::iota(table.begin(), table.end(), static_cast<uint8_t>(0));

	std::vector<int> reds;
	int brightest = 0;
	for (int i = First; i <= Last; i++) {
		brightest = std::max(brightest, Luminance(palette[i]));
		if (IsRed(palette[i]))
			reds.push_back(i);
	}
	if (reds.empty())
		return table;
	std::stable_sort(reds.begin(), reds.end(), [&](int a, int b) { return Luminance(palette[a]) < Luminance(palette[b]); });
	const int64_t brightestRed = Luminance(palette[reds.back()]);

	// The whole range of light is laid over the range the reds have, so that light and dark stay apart.
	for (int i = First; i <= Last; i++) {
		const auto wanted = static_cast<int>(Luminance(palette[i]) * brightestRed / brightest);
		table[i] = static_cast<uint8_t>(*std::min_element(reds.begin(), reds.end(), [&](int a, int b) {
			return std::abs(Luminance(palette[a]) - wanted) < std::abs(Luminance(palette[b]) - wanted);
		}));
	}
	return table;
}

std::array<uint8_t, 256> WarlockTable(bool spell)
{
	std::array<uint8_t, 256> table;
	std::iota(table.begin(), table.end(), static_cast<uint8_t>(0));

	const auto lay = [&table](int from, int shades, int to, int darker) {
		for (int i = 0; i < shades; i++)
			table[from + i] = static_cast<uint8_t>(to + std::clamp(i + darker, 0, shades - 1));
	};
	for (int ramp : { PAL8_BLUE, PAL8_RED, PAL8_YELLOW, PAL8_ORANGE })
		lay(ramp, 8, ramp, -1);
	for (int ramp : { PAL16_BEIGE, PAL16_BLUE, PAL16_YELLOW, PAL16_ORANGE, PAL16_RED })
		lay(ramp, 16, ramp, -2);
	lay(PAL16_GRAY, 15, PAL16_GRAY, -2); // 255 is no grey of his
	if (spell) {
		lay(PAL8_BLUE, 8, PAL8_RED, 1);
		lay(PAL16_BLUE, 16, PAL16_RED, 3); // the lightest reds are pink
	}
	return table;
}

} // namespace devilution
