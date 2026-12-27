/**
 * @file host_geometry.hpp
 * Conversions between the engine's rectangles and those of the picture code (host/image.hpp).
 */
#pragma once

#include "engine/rectangle.hpp"
#include "host/image.hpp"

namespace devilution {

constexpr host::Rect MakeRect(int x, int y, int w, int h)
{
	return { x, y, w, h };
}

constexpr Rectangle MakeRectangle(host::Rect rect)
{
	return { Point { rect.x, rect.y }, Size { rect.w, rect.h } };
}

} // namespace devilution
