#pragma once

#include <cstddef>
#include <cstdint>
#include <utility>

#include "engine/point.hpp"
#include "engine/size.hpp"
#include "host/image.hpp"
#include "utils/host_geometry.hpp"

namespace devilution {

/**
 * @brief 8-bit surface.
 */
struct Surface {
	host::PixelBuffer *surface;
	host::Rect region;

	Surface()
	    : surface(nullptr)
	    , region { 0, 0, 0, 0 }
	{
	}

	explicit Surface(host::PixelBuffer *surface)
	    : surface(surface)
	    , region(MakeRect(0, 0, surface->w, surface->h))
	{
	}

	Surface(host::PixelBuffer *surface, host::Rect region)
	    : surface(surface)
	    , region(region)
	{
	}

	Surface(const Surface &other) = default;
	Surface &operator=(const Surface &other) = default;

	int w() const
	{
		return region.w;
	}
	int h() const
	{
		return region.h;
	}

	std::uint8_t &operator[](Point p) const
	{
		return *at(p.x, p.y);
	}

	std::uint8_t *at(int x, int y) const
	{
		return surface->pixels + region.x + x + surface->pitch * (region.y + y);
	}

	std::uint8_t *begin() const
	{
		return at(0, 0);
	}
	std::uint8_t *end() const
	{
		return at(0, region.h);
	}

	/**
	 * @brief Set the value of a single pixel if it is in bounds.
	 * @param position Target buffer coordinate
	 * @param col Color index from current palette
	 */
	void SetPixel(Point position, std::uint8_t col) const
	{
		if (InBounds(position))
			(*this)[position] = col;
	}

	/**
	 * @brief Line width of the raw underlying byte buffer.
	 * May be wider than its logical width (for power-of-2 alignment).
	 */
	[[nodiscard]] uint16_t pitch() const
	{
		return surface->pitch;
	}

	bool InBounds(Point position) const
	{
		return position.x >= 0 && position.y >= 0 && position.x < region.w && position.y < region.h;
	}

	/**
	 * @brief Returns a subregion of the given buffer.
	 */
	Surface subregion(int x, int y, int w, int h) const
	{
		return Surface(surface, MakeRect(region.x + x, region.y + y, w, h));
	}

	/**
	 * @brief Returns a buffer that starts at `y` of height `h`.
	 */
	Surface subregionY(int y, int h) const
	{
		host::Rect subregion = region;
		subregion.y += y;
		subregion.h = h;
		return Surface(surface, subregion);
	}

	/**
	 * @brief Clips srcRect and targetPosition to this output buffer.
	 */
	void Clip(host::Rect *srcRect, Point *targetPosition) const
	{
		if (targetPosition->x < 0) {
			srcRect->x -= targetPosition->x;
			srcRect->w += targetPosition->x;
			targetPosition->x = 0;
		}
		if (targetPosition->y < 0) {
			srcRect->y -= targetPosition->y;
			srcRect->h += targetPosition->y;
			targetPosition->y = 0;
		}
		if (targetPosition->x + srcRect->w > region.w) {
			srcRect->w = region.w - targetPosition->x;
		}
		if (targetPosition->y + srcRect->h > region.h) {
			srcRect->h = region.h - targetPosition->y;
		}
	}

	/**
	 * @brief Copies the `srcRect` portion of the given buffer to this buffer at `targetPosition`.
	 */
	void BlitFrom(const Surface &src, host::Rect srcRect, Point targetPosition) const;

	/**
	 * @brief Copies the `srcRect` portion of the given buffer to this buffer at `targetPosition`.
	 * Source pixels with index 0 are not copied.
	 */
	void BlitFromSkipColorIndexZero(const Surface &src, host::Rect srcRect, Point targetPosition) const;
};

class OwnedSurface : public Surface {
	host::PixelBufferPtr pinnedSurface;

public:
	explicit OwnedSurface(host::PixelBufferPtr surface)
	    : Surface(surface.get())
	    , pinnedSurface(std::move(surface))
	{
	}

	OwnedSurface(int width, int height)
	    : OwnedSurface(host::CreatePixelBuffer(width, height, host::PixelFormat::Indexed8))
	{
	}

	explicit OwnedSurface(Size size)
	    : OwnedSurface(size.width, size.height)
	{
	}
};

} // namespace devilution
