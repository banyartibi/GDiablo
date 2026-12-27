/**
 * @file light_maps.hpp
 *
 * How a wall or floor piece takes the light: its slope (normal map) and gloss (specular map), worked out from its own
 * pixels. Pure and without engine state, so it needs no lock and may run on any thread.
 */
#pragma once

#include <cstdint>
#include <vector>

namespace devilution {

/** @brief How steep a step in brightness counts as; the slopes match the files the game read before (within 15%). */
constexpr float LightMapStrength = 0.7F;

struct LightMaps {
	std::vector<uint8_t> normal;   // RGBA8, width * height * 4
	std::vector<uint8_t> specular; // RGBA8: occlusion, roughness and metal in r, g and b, as the tile shader reads them
};

/**
 * @brief Works out both maps of an RGBA8 picture.
 *
 * Bright is high and smooth, dark is low and rough, red spots are wet. Pixels with alpha 10 or less are holes: the
 * slope is flat beside them and at the picture's edge, so that neighbouring pieces meet without a seam. Empty maps for
 * an empty picture.
 *
 * @param paletteGamma The exponent of the Gamma option that is already in the picture's colours (1 = none). It is
 * undone first, so that the option changes how bright a wall is and not how rough.
 */
LightMaps ComputeLightMaps(const uint8_t *rgba, int width, int height, float strength = LightMapStrength, float paletteGamma = 1.0F);

} // namespace devilution
