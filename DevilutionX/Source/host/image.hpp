/**
 * @file host/image.hpp
 *
 * The core's pictures without SDL (plan item 87): palette pictures the engine draws into, and the 32-bit picture it
 * hands to Godot. Clipping, rounding and row padding are SDL's, so nothing on the screen moves by a pixel
 * (tools/host_tests/test_image_diff.cpp compares them).
 */
#pragma once

#include <array>
#include <cstdint>
#include <memory>

namespace devilution::host {

struct Color {
	uint8_t r, g, b, a;
};
static_assert(sizeof(Color) == 4);

struct Palette {
	std::array<Color, 256> colors {};
};

struct Rect {
	int x, y, w, h;
};

/** True when the point lies inside; the right and bottom edges do not count. */
constexpr bool PointInRect(int x, int y, const Rect &rect)
{
	return x >= rect.x && x < rect.x + rect.w && y >= rect.y && y < rect.y + rect.h;
}

enum class PixelFormat : uint8_t {
	Indexed8, /**< one palette index per pixel */
	RGBA32,   /**< the bytes R, G, B, A in memory: Godot's Image.FORMAT_RGBA8 */
};

struct PixelBuffer {
	int w = 0;
	int h = 0;
	int pitch = 0; /**< bytes from one row to the next */
	PixelFormat format = PixelFormat::Indexed8;
	uint8_t *pixels = nullptr;
	Palette *palette = nullptr; /**< Indexed8 only; not owned */
	Rect clip {};               /**< drawing stays inside; see SetClip() */

	std::unique_ptr<uint8_t[]> storage; /**< the pixels, when the buffer owns them */
};

using PixelBufferPtr = std::unique_ptr<PixelBuffer>;

/** A picture of zeros with its own pixels; rows are padded to a multiple of 4 bytes. */
PixelBufferPtr CreatePixelBuffer(int width, int height, PixelFormat format);

/** A picture over the caller's pixels, which must outlive it. */
PixelBufferPtr CreatePixelBufferFrom(uint8_t *pixels, int width, int height, int pitch, PixelFormat format);

/** Limits drawing to the part of `rect` inside the picture; nullptr = the whole picture. */
void SetClip(PixelBuffer &buffer, const Rect *rect);

/** Fills `rect` (nullptr = everything), within the clip, with a palette index. Indexed8 only. */
void FillRect(PixelBuffer &dst, const Rect *rect, uint8_t index);

/** Makes the whole picture black: index 0, or opaque black. Ignores the clip. */
void ClearToBlack(PixelBuffer &buffer);

/**
 * Draws a palette picture into an RGBA32 one with its colours, opaque. `srcRect` nullptr = all of it; only the position
 * of `dstRect` counts, nullptr = the top left corner.
 */
void BlitIndexed(const PixelBuffer &src, const Rect *srcRect, PixelBuffer &dst, const Rect *dstRect);

/** Draws all of a palette picture into `dstRect` of an RGBA32 one, nearest pixel. `dstRect` lies inside `dst`. */
void BlitIndexedScaled(const PixelBuffer &src, PixelBuffer &dst, const Rect &dstRect);

} // namespace devilution::host
