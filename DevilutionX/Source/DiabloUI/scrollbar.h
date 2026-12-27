#pragma once

#include <cstddef>
#include <cstdint>

#include "DiabloUI/ui_item.h"
#include "engine/clx_sprite.hpp"
#include "host/image.hpp"
#include "utils/host_geometry.hpp"

namespace devilution {

extern OptionalOwnedClxSpriteList ArtScrollBarBackground;
extern OptionalOwnedClxSpriteList ArtScrollBarThumb;
extern OptionalOwnedClxSpriteList ArtScrollBarArrow;
constexpr uint16_t ScrollBarBgWidth = 25;

enum ScrollBarArrowFrame : uint8_t {
	ScrollBarArrowFrame_UP_ACTIVE,
	ScrollBarArrowFrame_UP,
	ScrollBarArrowFrame_DOWN_ACTIVE,
	ScrollBarArrowFrame_DOWN,
};

constexpr uint16_t ScrollBarArrowWidth = 25;

inline host::Rect UpArrowRect(const UiScrollbar &bar)
{
	return MakeRect(
	    bar.m_rect.x,
	    bar.m_rect.y,
	    ScrollBarArrowWidth,
	    bar.m_arrow[0].height());
}

inline host::Rect DownArrowRect(const UiScrollbar &bar)
{
	return MakeRect(
	    bar.m_rect.x,
	    bar.m_rect.y + bar.m_rect.h - bar.m_arrow[0].height(),
	    ScrollBarArrowWidth,
	    bar.m_arrow[0].height());
}

inline uint16_t BarHeight(const UiScrollbar &bar)
{
	return bar.m_rect.h - 2 * bar.m_arrow[0].height();
}

inline host::Rect BarRect(const UiScrollbar &bar)
{
	return MakeRect(
	    bar.m_rect.x,
	    bar.m_rect.y + bar.m_arrow[0].height(),
	    ScrollBarArrowWidth,
	    BarHeight(bar));
}

inline host::Rect ThumbRect(const UiScrollbar &bar, size_t selectedIndex, size_t numItems)
{
	constexpr int ThumbOffsetX = 3;
	const int thumbMaxY = BarHeight(bar) - bar.m_thumb.height();
	const int thumbY = static_cast<int>(selectedIndex * thumbMaxY / (numItems - 1));

	return MakeRect(
	    bar.m_rect.x + ThumbOffsetX,
	    bar.m_rect.y + bar.m_arrow[0].height() + thumbY,
	    bar.m_rect.w - ThumbOffsetX,
	    bar.m_thumb.height());
}

void LoadScrollBar();
void UnloadScrollBar();

} // namespace devilution
