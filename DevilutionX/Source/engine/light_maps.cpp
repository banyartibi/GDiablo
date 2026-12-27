/**
 * @file light_maps.cpp
 *
 * Implementation of the light maps of a wall or floor piece.
 */
#include "engine/light_maps.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>

namespace devilution {

namespace {

constexpr uint8_t MaxHoleAlpha = 10;

uint8_t ToByte(float value)
{
	return static_cast<uint8_t>(std::clamp(value * 255.0F + 0.5F, 0.0F, 255.0F));
}

float Roughness(float red, float green, float light)
{
	const bool wet = red > 60 / 255.0F && red > green * 1.5F; // blood and other red spots
	return wet ? 0.25F : 0.95F - light * 0.40F;
}

} // namespace

LightMaps ComputeLightMaps(const uint8_t *rgba, int width, int height, float strength, float paletteGamma)
{
	LightMaps maps;
	if (rgba == nullptr || width <= 0 || height <= 0)
		return maps;

	std::array<float, 256> value;
	for (size_t i = 0; i < value.size(); i++) {
		value[i] = static_cast<float>(i) / 255.0F;
		if (paletteGamma > 0.0F && paletteGamma != 1.0F)
			value[i] = std::pow(value[i], 1.0F / paletteGamma);
	}

	const size_t w = static_cast<size_t>(width);
	const size_t h = static_cast<size_t>(height);
	maps.normal.resize(w * h * 4);
	maps.specular.resize(w * h * 4);

	// Brightness and solidity with a border of one pixel: the brightness of the nearest edge pixel, not solid.
	const size_t stride = w + 2;
	std::vector<float> light(stride * (h + 2));
	std::vector<uint8_t> solid(stride * (h + 2), 0);
	double sum = 0;
	size_t count = 0;
	for (size_t y = 0; y < h; y++) {
		for (size_t x = 0; x < w; x++) {
			const uint8_t *pixel = rgba + (y * w + x) * 4;
			const size_t at = (y + 1) * stride + x + 1;
			light[at] = 0.299F * value[pixel[0]] + 0.587F * value[pixel[1]] + 0.114F * value[pixel[2]];
			const bool hole = pixel[3] <= MaxHoleAlpha;
			// Holes get a roughness too: the filter mixes it into the pixels beside them.
			uint8_t *out = &maps.specular[(y * w + x) * 4];
			out[0] = 255; // no occlusion
			out[1] = ToByte(Roughness(value[pixel[0]], value[pixel[1]], light[at]));
			out[2] = 0; // no metal
			out[3] = hole ? 0 : 255;
			if (hole)
				continue;
			solid[at] = 1;
			sum += light[at];
			count++;
		}
	}
	if (count == 0)
		return maps;

	const float mean = static_cast<float>(sum / static_cast<double>(count));
	for (size_t y = 1; y <= h; y++) {
		for (size_t x = 1; x <= w; x++) {
			const size_t at = y * stride + x;
			if (solid[at] == 0)
				light[at] = mean;
		}
		light[y * stride] = light[y * stride + 1];
		light[y * stride + w + 1] = light[y * stride + w];
	}
	std::copy_n(&light[stride], stride, &light[0]);
	std::copy_n(&light[h * stride], stride, &light[(h + 1) * stride]);

	for (size_t y = 1; y <= h; y++) {
		const float *above = &light[(y - 1) * stride];
		const float *row = &light[y * stride];
		const float *below = &light[(y + 1) * stride];
		for (size_t x = 1; x <= w; x++) {
			const size_t at = y * stride + x;
			const bool edge = solid[at] != 0
			    && (solid[at - 1] == 0 || solid[at + 1] == 0 || solid[at - stride] == 0 || solid[at + stride] == 0);
			float nx = 0;
			float ny = 0;
			float nz = 1;
			if (!edge) {
				const float gx = (above[x + 1] + 2 * row[x + 1] + below[x + 1] - above[x - 1] - 2 * row[x - 1] - below[x - 1]) / 8;
				const float gy = (below[x - 1] + 2 * below[x] + below[x + 1] - above[x - 1] - 2 * above[x] - above[x + 1]) / 8;
				const float length = std::sqrt(gx * gx * strength * strength + gy * gy * strength * strength + 1);
				nx = -gx * strength / length;
				ny = -gy * strength / length;
				nz = 1 / length;
			}
			uint8_t *out = &maps.normal[((y - 1) * w + x - 1) * 4];
			out[0] = ToByte(nx * 0.5F + 0.5F);
			out[1] = ToByte(ny * 0.5F + 0.5F);
			out[2] = ToByte(nz * 0.5F + 0.5F);
			out[3] = solid[at] != 0 ? 255 : 0;
		}
	}
	return maps;
}

} // namespace devilution
