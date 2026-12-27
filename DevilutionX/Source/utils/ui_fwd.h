#pragma once

#include <cstdint>

#include "engine/rectangle.hpp"
#include "utils/attributes.h"

namespace devilution {

extern DVL_API_FOR_TEST uint16_t gnScreenWidth;
extern DVL_API_FOR_TEST uint16_t gnScreenHeight;
extern DVL_API_FOR_TEST uint16_t gnViewportHeight;

uint16_t GetScreenWidth();
uint16_t GetScreenHeight();
uint16_t GetViewportHeight();

/** @brief Returns the UI (Menus, Messages, Help) can use. Currently this is 640x480 like vanilla. */
const Rectangle &GetUIRectangle();

void AdjustToScreenGeometry(Size windowSize);

/** Godot reports the player's desktop here before the engine thread starts (0x0 = no display). */
void SetDesktopMode(Size size, int refreshRate);

/** Works out the engine's screen size from the desktop, and creates the output surface. */
void InitDisplay();
void UiErrorOkDialog(string_view caption, string_view text, bool error = true);

} // namespace devilution
