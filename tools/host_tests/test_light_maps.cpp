// engine/light_maps.cpp: the slope and gloss of a wall or floor piece, worked out from its own pixels
// (plan item 90, stage 3).
#include "host_test.hpp"

#include <array>
#include <cmath>
#include <cstdlib>
#include <vector>

#include "engine/light_maps.hpp"

using namespace devilution;

namespace {

struct Picture {
	int width;
	int height;
	std::vector<uint8_t> rgba;

	Picture(int w, int h, uint8_t grey, uint8_t alpha = 255)
	    : width(w)
	    , height(h)
	    , rgba(static_cast<size_t>(w) * h * 4)
	{
		for (int y = 0; y < h; y++) {
			for (int x = 0; x < w; x++)
				Set(x, y, grey, alpha);
		}
	}

	void Set(int x, int y, uint8_t grey, uint8_t alpha = 255)
	{
		uint8_t *p = &rgba[(static_cast<size_t>(y) * width + x) * 4];
		p[0] = p[1] = p[2] = grey;
		p[3] = alpha;
	}

	LightMaps Maps(float strength = LightMapStrength) const
	{
		return ComputeLightMaps(rgba.data(), width, height, strength);
	}
};

using Pixel = std::array<int, 4>;

Pixel At(const std::vector<uint8_t> &map, const Picture &picture, int x, int y)
{
	const uint8_t *p = &map[(static_cast<size_t>(y) * picture.width + x) * 4];
	return { p[0], p[1], p[2], p[3] };
}

constexpr Pixel Flat { 128, 128, 255, 255 };

} // namespace

HOST_TEST(light_maps_flat_picture)
{
	const Picture picture(8, 8, 90);
	const LightMaps maps = picture.Maps();
	bool flat = true;
	for (int y = 0; y < 8; y++) {
		for (int x = 0; x < 8; x++)
			flat = flat && At(maps.normal, picture, x, y) == Flat;
	}
	CHECK(flat);
}

HOST_TEST(light_maps_single_step)
{
	Picture picture(8, 8, 0);
	for (int y = 0; y < 8; y++) {
		for (int x = 4; x < 8; x++)
			picture.Set(x, y, 255);
	}
	const LightMaps maps = picture.Maps(1.0F);
	const Pixel slope { 70, 128, 242, 255 };
	CHECK(At(maps.normal, picture, 3, 4) == slope); // brighter to the right: it leans left
	CHECK(At(maps.normal, picture, 4, 4) == slope);
	CHECK(At(maps.normal, picture, 2, 4) == Flat);
	CHECK(At(maps.normal, picture, 5, 4) == Flat);
	CHECK(At(maps.normal, picture, 3, 0) == Flat); // the picture's edge

	Picture turned(8, 8, 0);
	for (int y = 4; y < 8; y++) {
		for (int x = 0; x < 8; x++)
			turned.Set(x, y, 255);
	}
	CHECK((At(turned.Maps(1.0F).normal, turned, 4, 3) == Pixel { 128, 70, 242, 255 }));
	CHECK(At(picture.Maps().normal, picture, 3, 4)[0] > 70); // the game's own strength is weaker
	CHECK(At(picture.Maps().normal, picture, 3, 4)[0] < 128);
}

HOST_TEST(light_maps_flat_at_transparent_edge)
{
	Picture picture(12, 12, 200);
	for (int y = 0; y < 12; y++) {
		for (int x = 0; x < 5; x++)
			picture.Set(x, y, 0, 0);
	}
	const LightMaps maps = picture.Maps(1.0F);
	CHECK(At(maps.normal, picture, 5, 6) == Flat); // beside the hole
	CHECK(At(maps.normal, picture, 6, 6) == Flat); // the hole counts as the mean brightness: no slope towards it
	CHECK(At(maps.normal, picture, 2, 6)[3] == 0);
	CHECK(At(maps.specular, picture, 2, 6)[3] == 0);
	CHECK(At(maps.specular, picture, 2, 6)[1] > 200); // dry, so that no bright line runs along the edge

	Picture faint(5, 5, 100);
	faint.Set(2, 2, 100, 10); // alpha 10 is still a hole, 11 is not
	CHECK(At(faint.Maps().normal, faint, 2, 2)[3] == 0);
	faint.Set(2, 2, 100, 11);
	CHECK(At(faint.Maps().normal, faint, 2, 2)[3] == 255);
}

// The tile shader reads occlusion, roughness and metal from r, g and b. Dark is rough, bright and red (wet) is smooth.
HOST_TEST(light_maps_specular_values)
{
	const Picture black(5, 5, 0);
	const Picture white(5, 5, 255);
	CHECK((At(black.Maps().specular, black, 2, 2) == Pixel { 255, 242, 0, 255 }));
	CHECK((At(white.Maps().specular, white, 2, 2) == Pixel { 255, 140, 0, 255 }));
	CHECK((At(white.Maps().specular, white, 0, 2) == Pixel { 255, 140, 0, 255 }));

	Picture blood(5, 5, 0);
	const auto paint = [&](int r, int g, int b) {
		for (size_t i = 0; i < blood.rgba.size(); i += 4) {
			blood.rgba[i] = static_cast<uint8_t>(r);
			blood.rgba[i + 1] = static_cast<uint8_t>(g);
			blood.rgba[i + 2] = static_cast<uint8_t>(b);
		}
		return At(blood.Maps().specular, blood, 2, 2)[1];
	};
	CHECK(paint(120, 20, 20) == 64);
	CHECK(paint(61, 40, 0) == 64);
	CHECK(paint(60, 0, 0) > 200);   // too dark
	CHECK(paint(120, 80, 80) > 200); // too pale
}

// The Gamma option is in the engine's colours already; it must not change the relief.
HOST_TEST(light_maps_undo_the_palette_gamma)
{
	Picture plain(8, 8, 60);
	Picture brighter(8, 8, 0);
	for (int y = 0; y < 8; y++) {
		for (int x = 4; x < 8; x++)
			plain.Set(x, y, 160);
	}
	constexpr float Gamma = 0.5F;
	for (size_t i = 0; i < plain.rgba.size(); i++)
		brighter.rgba[i] = i % 4 == 3 ? 255 : static_cast<uint8_t>(std::pow(plain.rgba[i] / 255.0F, Gamma) * 255.0F + 0.5F);
	const LightMaps want = plain.Maps(1.0F);
	const LightMaps undone = ComputeLightMaps(brighter.rgba.data(), 8, 8, 1.0F, Gamma);
	const LightMaps ignored = brighter.Maps(1.0F);
	const auto apart = [&](const std::vector<uint8_t> &map, const std::vector<uint8_t> &other) {
		int most = 0;
		for (size_t i = 0; i < map.size(); i++)
			most = std::max(most, std::abs(map[i] - other[i]));
		return most;
	};
	CHECK(apart(want.normal, undone.normal) <= 1);
	CHECK(apart(want.specular, undone.specular) <= 1);
	CHECK(apart(want.specular, ignored.specular) > 5);

	Picture dark(3, 3, 0); // red 50 is too dark for a wet spot, also when the option shows it as 113
	for (size_t i = 0; i < dark.rgba.size(); i += 4)
		dark.rgba[i] = 113;
	CHECK(At(ComputeLightMaps(dark.rgba.data(), 3, 3, 1.0F, Gamma).specular, dark, 1, 1)[1] > 200);
	CHECK(At(dark.Maps().specular, dark, 1, 1)[1] == 64);
}

HOST_TEST(light_maps_empty_and_odd_sizes)
{
	CHECK(ComputeLightMaps(nullptr, 8, 8).normal.empty());
	const std::array<uint8_t, 4> pixel { 10, 20, 30, 255 };
	CHECK(ComputeLightMaps(pixel.data(), 0, 0).normal.empty());
	CHECK(ComputeLightMaps(pixel.data(), -1, 4).specular.empty());
	const LightMaps one = ComputeLightMaps(pixel.data(), 1, 1);
	CHECK((one.normal == std::vector<uint8_t> { 128, 128, 255, 255 }));
	CHECK(one.specular.size() == 4);
	const Picture tall(3, 160, 50);
	CHECK(tall.Maps().normal.size() == 3 * 160 * 4 && tall.Maps().specular.size() == 3 * 160 * 4);
	CHECK(At(tall.Maps().normal, tall, 1, 80) == Flat);
	const Picture gone(16, 16, 77, 0);
	CHECK(gone.Maps().normal.size() == 16 * 16 * 4);
	CHECK(At(gone.Maps().normal, gone, 8, 8)[3] == 0);
}
