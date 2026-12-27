#pragma once

#include <cstdint>

#include "DiabloUI/ui_item.h"
#include "engine/clx_sprite.hpp"
#include "host/events.hpp"

namespace devilution {

const uint16_t DialogButtonWidth = 110;
const uint16_t DialogButtonHeight = 28;

void LoadDialogButtonGraphics();
void FreeDialogButtonGraphics();
ClxSprite ButtonSprite(bool pressed);
void RenderButton(const UiButton &button);
bool HandleMouseEventButton(const host::Event &event, UiButton *button);
void HandleGlobalMouseUpButton(UiButton *button);

} // namespace devilution
