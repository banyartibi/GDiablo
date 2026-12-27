/**
 * @file host/png.hpp
 *
 * PNG files through libpng, without SDL_image (plan item 87).
 */
#pragma once

#include <cstdint>
#include <vector>

#include "host/stream.hpp"

namespace devilution::host {

/** Decodes any PNG to 8-bit RGBA, rows without padding. */
bool LoadPngRGBA(Stream &in, std::vector<uint8_t> &rgba, int &w, int &h);

/** Writes 8-bit RGBA with the settings of SDL_image's IMG_SavePNG(), so the files are the same byte for byte. */
bool SavePngRGBA(const char *path, const uint8_t *rgba, int w, int h, int pitch);

} // namespace devilution::host
