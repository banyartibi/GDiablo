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

std::array<uint8_t, 256> WarlockTable()
{
	std::array<uint8_t, 256> table;
	std::iota(table.begin(), table.end(), static_cast<uint8_t>(0));

	// Every ramp goes from light to dark; `darker` moves it on by so many shades, and none gets lighter than `lightest`.
	const auto lay = [&table](int from, int shades, int to, int toShades, int darker, int lightest = 0) {
		for (int i = 0; i < shades; i++) {
			const int shade = (2 * i * (toShades - 1) + shades - 1) / (2 * (shades - 1));
			table[from + i] = static_cast<uint8_t>(to + std::clamp(shade + darker, lightest, toShades - 1));
		}
	};
	lay(PAL16_GRAY, 15, PAL16_RED, 16, 3, 8); // steel without a glare (owner), and the dust of his spells; 255 is no grey of his
	lay(PAL16_ORANGE, 16, PAL16_RED, 16, 2, 7); // leather
	lay(PAL8_ORANGE, 8, PAL16_RED, 16, 2, 7);
	lay(PAL16_BLUE, 16, PAL16_GRAY, 15, 4); // cloth
	lay(PAL8_BLUE, 8, PAL16_GRAY, 15, 4);
	lay(PAL16_BEIGE, 16, PAL16_BEIGE, 16, -1); // skin
	lay(PAL16_YELLOW, 16, PAL16_YELLOW, 16, -1);
	return table;
}

int WarriorPicture(int frame, int frames, int action, int pictures, int pictureAction)
{
	const int picture = frame < action
	    ? frame * pictureAction / action
	    : pictureAction + (frame - action) * (pictures - pictureAction) / std::max(frames - action, 1);
	return std::clamp(picture, 0, pictures - 1);
}

} // namespace devilution
