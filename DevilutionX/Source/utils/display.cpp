#include "utils/display.h"

#include <algorithm>
#include <cstdint>

#include "control.h"
#include "interfac.h"

namespace devilution {

uint16_t gnScreenWidth;
uint16_t gnScreenHeight;
uint16_t gnViewportHeight;

uint16_t GetScreenWidth()
{
	return gnScreenWidth;
}

uint16_t GetScreenHeight()
{
	return gnScreenHeight;
}

uint16_t GetViewportHeight()
{
	return gnViewportHeight;
}

Rectangle UIRectangle;
const Rectangle &GetUIRectangle()
{
	return UIRectangle;
}

namespace {

/** The player's desktop, as Godot reported it; 0x0 when there is none (headless). */
Size DesktopSize {};

/** The finished picture, which RenderPresent() hands to Godot. */
host::PixelBufferPtr OutputSurface;

/**
 * The size of the engine's own picture: 480 lines, as wide as the player's desktop is. Only the big map and the
 * videos are drawn in it (Godot draws the game), and with more lines the map would only get smaller.
 */
Size PictureSize()
{
	const int longSide = std::max(DesktopSize.width, DesktopSize.height);
	const int shortSide = std::min(DesktopSize.width, DesktopSize.height);
	if (shortSide <= 0)
		return { 640, 480 };
	if (longSide * 480 < 640 * shortSide)
		return { 640, 640 * shortSide / longSide };
	return { 480 * longSide / shortSide, 480 };
}

void CalculateUIRectangle()
{
	constexpr Size UISize { 640, 480 };
	UIRectangle = {
		{ (gnScreenWidth - UISize.width) / 2, (gnScreenHeight - UISize.height) / 2 },
		UISize
	};
}

void CreateOutputSurface()
{
	AdjustToScreenGeometry(PictureSize());
	OutputSurface = host::CreatePixelBuffer(gnScreenWidth, gnScreenHeight, host::PixelFormat::RGBA32);
	host::ClearToBlack(*OutputSurface);
}

} // namespace

void SetDesktopMode(Size size, int refreshRate)
{
	DesktopSize = size;
	refreshDelay = 1000000 / (refreshRate > 0 ? refreshRate : 60);
}

void AdjustToScreenGeometry(Size windowSize)
{
	gnScreenWidth = windowSize.width;
	gnScreenHeight = windowSize.height;
	CalculateUIRectangle();
	CalculatePanelAreas();
}

void InitDisplay()
{
	RegisterCustomEvents();
	CreateOutputSurface();
}

host::PixelBuffer *GetOutputSurface()
{
	return OutputSurface.get();
}

} // namespace devilution
