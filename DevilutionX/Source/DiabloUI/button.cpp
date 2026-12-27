#include "DiabloUI/button.h"

#include "DiabloUI/diabloui.h"
#include "engine/clx_sprite.hpp"
#include "engine/load_clx.hpp"
#include "engine/load_pcx.hpp"
#include "engine/render/clx_render.hpp"
#include "engine/render/text_render.hpp"
#include "host/events.hpp"
#include "utils/display.h"

namespace devilution {

namespace {

OptionalOwnedClxSpriteList ButtonSprites;

} // namespace

void LoadDialogButtonGraphics()
{
	ButtonSprites = LoadOptionalClx("ui_art\\dvl_but_sml.clx");
	if (!ButtonSprites) {
		ButtonSprites = LoadPcxSpriteList("ui_art\\but_sml", 15);
	}
}

void FreeDialogButtonGraphics()
{
	ButtonSprites = std::nullopt;
}

ClxSprite ButtonSprite(bool pressed)
{
	return (*ButtonSprites)[pressed ? 1 : 0];
}

void RenderButton(const UiButton &button)
{
	const Surface &out = Surface(DiabloUiSurface()).subregion(button.m_rect.x, button.m_rect.y, button.m_rect.w, button.m_rect.h);
	RenderClxSprite(out, ButtonSprite(button.IsPressed()), { 0, 0 });

	Rectangle textRect { { 0, 0 }, { button.m_rect.w, button.m_rect.h } };
	if (!button.IsPressed()) {
		--textRect.position.y;
	}

	DrawString(out, button.GetText(), textRect, { UiFlags::AlignCenter | UiFlags::FontSizeDialog | UiFlags::ColorDialogWhite });
}

bool HandleMouseEventButton(const host::Event &event, UiButton *button)
{
	if (event.button.button != host::MouseButton::Left)
		return false;
	switch (event.type) {
	case host::EventType::MouseButtonUp:
		if (button->IsPressed()) {
			button->Activate();
			return true;
		}
		return false;
	case host::EventType::MouseButtonDown:
		button->Press();
		return true;
	default:
		return false;
	}
}

void HandleGlobalMouseUpButton(UiButton *button)
{
	button->Release();
}

} // namespace devilution
