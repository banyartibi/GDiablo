/**
 * @file dx.h
 *
 * Interface of functions setting up the graphics pipeline.
 */
#pragma once

#include "engine.h"
#include "host/image.hpp"

namespace devilution {


extern host::PixelBuffer *PalSurface;

Surface GlobalBackBuffer();

void dx_init();
void dx_cleanup();
void CreateBackBuffer();
void InitPalette();
/** Draws the back buffer, or a part of it, into the picture that goes to Godot. */
void BltFast(const host::Rect *srcRect, const host::Rect *dstRect);
void RenderPresent();
/** The same for a frame of the running game; it then waits until Godot's frame has read all it wants. */
void PresentGameFrame();

} // namespace devilution
