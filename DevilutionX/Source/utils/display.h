#pragma once

#include <cstdint>
#include <memory>

#include "host/image.hpp"
#include "utils/ui_fwd.h"

namespace devilution {

/** How long one frame may take at the display's refresh rate, in microseconds. */
extern int refreshDelay;

extern std::unique_ptr<host::Palette> Palette;
extern host::PixelBuffer *PalSurface;

/** The finished picture (RGBA32) that goes to Godot; null before InitDisplay(). */
host::PixelBuffer *GetOutputSurface();

} // namespace devilution
