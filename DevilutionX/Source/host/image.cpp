#include "host/image.hpp"

#include <algorithm>
#include <cassert>
#include <cstddef>
#include <cstring>
#include <utility>

namespace devilution::host {

namespace {

int BytesPerPixel(PixelFormat format)
{
	return format == PixelFormat::RGBA32 ? 4 : 1;
}

/** The common part of two rectangles; w or h is 0 when there is none. */
Rect Intersect(const Rect &a, const Rect &b)
{
	const int x0 = std::max(a.x, b.x);
	const int y0 = std::max(a.y, b.y);
	const int x1 = std::min(a.x + a.w, b.x + b.w);
	const int y1 = std::min(a.y + a.h, b.y + b.h);
	return { x0, y0, std::max(x1 - x0, 0), std::max(y1 - y0, 0) };
}

void WriteOpaque(uint8_t *out, const Color &color)
{
	out[0] = color.r;
	out[1] = color.g;
	out[2] = color.b;
	out[3] = 255;
}

} // namespace

PixelBufferPtr CreatePixelBuffer(int width, int height, PixelFormat format)
{
	const int pitch = (width * BytesPerPixel(format) + 3) & ~3;
	auto storage = std::make_unique<uint8_t[]>(static_cast<size_t>(pitch) * height);
	PixelBufferPtr buffer = CreatePixelBufferFrom(storage.get(), width, height, pitch, format);
	buffer->storage = std::move(storage);
	return buffer;
}

PixelBufferPtr CreatePixelBufferFrom(uint8_t *pixels, int width, int height, int pitch, PixelFormat format)
{
	assert(width >= 0 && height >= 0);
	auto buffer = std::make_unique<PixelBuffer>();
	buffer->w = width;
	buffer->h = height;
	buffer->pitch = pitch;
	buffer->format = format;
	buffer->pixels = pixels;
	buffer->clip = { 0, 0, width, height };
	return buffer;
}

void SetClip(PixelBuffer &buffer, const Rect *rect)
{
	const Rect whole { 0, 0, buffer.w, buffer.h };
	buffer.clip = rect != nullptr ? Intersect(*rect, whole) : whole;
}

void FillRect(PixelBuffer &dst, const Rect *rect, uint8_t index)
{
	assert(dst.format == PixelFormat::Indexed8);
	const Rect area = rect != nullptr ? Intersect(*rect, dst.clip) : dst.clip;
	if (area.w <= 0)
		return;
	for (int y = area.y; y < area.y + area.h; ++y)
		std::memset(dst.pixels + static_cast<ptrdiff_t>(y) * dst.pitch + area.x, index, area.w);
}

void ClearToBlack(PixelBuffer &buffer)
{
	for (int y = 0; y < buffer.h; ++y) {
		uint8_t *row = buffer.pixels + static_cast<ptrdiff_t>(y) * buffer.pitch;
		if (buffer.format == PixelFormat::Indexed8) {
			std::memset(row, 0, buffer.w);
			continue;
		}
		for (int x = 0; x < buffer.w; ++x)
			WriteOpaque(row + 4 * x, Color { 0, 0, 0, 255 });
	}
}

void BlitIndexed(const PixelBuffer &src, const Rect *srcRect, PixelBuffer &dst, const Rect *dstRect)
{
	assert(src.format == PixelFormat::Indexed8 && src.palette != nullptr && dst.format == PixelFormat::RGBA32);
	const Rect wanted = srcRect != nullptr ? *srcRect : Rect { 0, 0, src.w, src.h };
	const Rect from = Intersect(wanted, { 0, 0, src.w, src.h });
	// From source to destination coordinates; cutting the source on the left or top moves the target along.
	const int dx = (dstRect != nullptr ? dstRect->x : 0) - wanted.x;
	const int dy = (dstRect != nullptr ? dstRect->y : 0) - wanted.y;
	const Rect to = Intersect({ from.x + dx, from.y + dy, from.w, from.h }, dst.clip);

	for (int y = to.y; y < to.y + to.h; ++y) {
		const uint8_t *in = src.pixels + static_cast<ptrdiff_t>(y - dy) * src.pitch;
		uint8_t *out = dst.pixels + static_cast<ptrdiff_t>(y) * dst.pitch;
		for (int x = to.x; x < to.x + to.w; ++x)
			WriteOpaque(out + 4 * x, src.palette->colors[in[x - dx]]);
	}
}

void BlitIndexedScaled(const PixelBuffer &src, PixelBuffer &dst, const Rect &dstRect)
{
	assert(src.format == PixelFormat::Indexed8 && src.palette != nullptr && dst.format == PixelFormat::RGBA32);
	assert(dstRect.x >= 0 && dstRect.y >= 0 && dstRect.x + dstRect.w <= dst.w && dstRect.y + dstRect.h <= dst.h);
	if (dstRect.w <= 0 || dstRect.h <= 0 || src.w <= 0 || src.h <= 0)
		return;

	// 16.16 fixed point, starting half a step in: the source pixel SDL's scaling picks.
	const uint64_t stepX = (static_cast<uint64_t>(src.w) << 16) / dstRect.w;
	const uint64_t stepY = (static_cast<uint64_t>(src.h) << 16) / dstRect.h;
	uint64_t posY = stepY / 2;
	for (int y = 0; y < dstRect.h; ++y, posY += stepY) {
		const uint8_t *in = src.pixels + static_cast<ptrdiff_t>(posY >> 16) * src.pitch;
		uint8_t *out = dst.pixels + static_cast<ptrdiff_t>(dstRect.y + y) * dst.pitch + 4 * static_cast<ptrdiff_t>(dstRect.x);
		uint64_t posX = stepX / 2;
		for (int x = 0; x < dstRect.w; ++x, posX += stepX)
			WriteOpaque(out + 4 * x, src.palette->colors[in[posX >> 16]]);
	}
}

} // namespace devilution::host
