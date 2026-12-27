/**
 * @file gmenu.cpp
 *
 * Implementation of the in-game navigation and interaction.
 */
#include "gmenu.h"

#include <cstdint>

#include "DiabloUI/ui_flags.hpp"
#include "control.h"
#include "controls/axis_direction.h"
#include "controls/controller_motion.h"
#include "diablo.h"
#include "engine.h"
#include "engine/clx_sprite.hpp"
#include "engine/render_bridge.hpp"
#include "engine/render/text_render.hpp"
#include "host/image.hpp"
#include "host/keys.hpp"
#include "options.h"
#include "stores.h"
#include "utils/language.h"
#include "utils/stdcompat/algorithm.hpp"
#include "utils/ui_fwd.h"

namespace devilution {

namespace {

TMenuItem *sgpCurrItem;
void (*gmenu_current_option)();
int sgCurrentMenuIdx;

void GmenuUpDown(bool isDown)
{
	if (sgpCurrItem == nullptr) {
		return;
	}
	int i = sgCurrentMenuIdx;
	if (sgCurrentMenuIdx != 0) {
		while (i != 0) {
			i--;
			if (isDown) {
				sgpCurrItem++;
				if (sgpCurrItem->fnMenu == nullptr)
					sgpCurrItem = &sgpCurrentMenu[0];
			} else {
				if (sgpCurrItem == sgpCurrentMenu)
					sgpCurrItem = &sgpCurrentMenu[sgCurrentMenuIdx];
				sgpCurrItem--;
			}
			if (sgpCurrItem->enabled()) {
				if (i != 0)
					PlaySFX(IS_TITLEMOV);
				return;
			}
		}
	}
}

void GmenuLeftRight(bool isRight)
{
	if (!sgpCurrItem->isSlider())
		return;

	uint16_t step = sgpCurrItem->sliderStep();
	if (isRight) {
		if (step == sgpCurrItem->sliderSteps())
			return;
		step++;
	} else {
		if (step == 0)
			return;
		step--;
	}
	sgpCurrItem->setSliderStep(step);
	sgpCurrItem->fnMenu(false);
}

void GameMenuMove()
{
	static AxisDirectionRepeater repeater;
	const AxisDirection moveDir = repeater.Get(GetLeftStickOrDpadDirection(false));
	if (moveDir.x != AxisDirectionX_NONE)
		GmenuLeftRight(moveDir.x == AxisDirectionX_RIGHT);
	if (moveDir.y != AxisDirectionY_NONE)
		GmenuUpDown(moveDir.y == AxisDirectionY_DOWN);
}

} // namespace

TMenuItem *sgpCurrentMenu;

// Godot bridge export: snapshot the active gamemenu (pause / death-restart)
// as a list of visible labeled items plus current selection. Rows with an
// empty label (e.g. slider entries) are skipped so the overlay renders one
// row per visible item; the selection index matches that filtered list.
std::vector<D1GamemenuItem> GetCurrentGamemenuItems()
{
	auto out = std::vector<D1GamemenuItem>();
	if (sgpCurrentMenu == nullptr)
		return out;
	for (int i = 0; ; ++i) {
		const TMenuItem &m = sgpCurrentMenu[i];
		if (m.pszStr == nullptr && m.fnMenu == nullptr)
			break; // sentinel
		std::string text(m.pszStr ? m.pszStr : "");
		if (!text.empty())
			out.push_back(D1GamemenuItem{ text, m.enabled() });
	}
	return out;
}

int GetCurrentGamemenuSelection()
{
	if (sgpCurrentMenu == nullptr)
		return -1;
	int visible = 0;
	for (int i = 0; ; ++i) {
		const TMenuItem &m = sgpCurrentMenu[i];
		if (m.pszStr == nullptr && m.fnMenu == nullptr)
			break;
		std::string text(m.pszStr ? m.pszStr : "");
		bool empty = text.empty();
		if (i == sgCurrentMenuIdx) {
			return empty ? -1 : visible;
		}
		if (!empty)
			++visible;
	}
	return -1;
}

void ActivateGamemenuItem(int index)
{
	if (sgpCurrentMenu == nullptr)
		return;
	int visible = 0;
	for (int i = 0; ; ++i) {
		TMenuItem &m = sgpCurrentMenu[i];
		if (m.pszStr == nullptr && m.fnMenu == nullptr)
			break;
		std::string text(m.pszStr ? m.pszStr : "");
		if (!text.empty()) {
			if (visible == index) {
				if (m.enabled()) {
					sgpCurrItem = &m;
					sgCurrentMenuIdx = i;
					PlaySFX(IS_TITLEMOV);
					if (m.fnMenu != nullptr) {
						m.fnMenu(true);
					}
				}
				return;
			}
			++visible;
		}
	}
}

void SelectGamemenuItem(int index)
{
	if (sgpCurrentMenu == nullptr)
		return;
	int visible = 0;
	for (int i = 0; ; ++i) {
		TMenuItem &m = sgpCurrentMenu[i];
		if (m.pszStr == nullptr && m.fnMenu == nullptr)
			break;
		std::string text(m.pszStr ? m.pszStr : "");
		if (!text.empty()) {
			if (visible == index) {
				if (m.enabled()) {
					if (sgCurrentMenuIdx != i) {
						sgCurrentMenuIdx = i;
						sgpCurrItem = &m;
						PlaySFX(IS_TITLEMOV);
					}
				}
				return;
			}
			++visible;
		}
	}
}

void gmenu_init_menu()
{
	sgpCurrentMenu = nullptr;
	sgpCurrItem = nullptr;
	gmenu_current_option = nullptr;
	sgCurrentMenuIdx = 0;
}

bool gmenu_is_active()
{
	return sgpCurrentMenu != nullptr;
}

void gmenu_set_items(TMenuItem *pItem, void (*gmFunc)())
{
	PauseMode = 0;
	sgpCurrentMenu = pItem;
	gmenu_current_option = gmFunc;
	if (gmenu_current_option != nullptr) {
		gmenu_current_option();
	}
	sgCurrentMenuIdx = 0;
	if (sgpCurrentMenu != nullptr) {
		for (int i = 0; sgpCurrentMenu[i].fnMenu != nullptr; i++) {
			sgCurrentMenuIdx++;
		}
	}
	// BUGFIX: OOB access when sgCurrentMenuIdx is 0; should be set to NULL instead. (fixed)
	sgpCurrItem = sgCurrentMenuIdx > 0 ? &sgpCurrentMenu[sgCurrentMenuIdx - 1] : nullptr;
	GmenuUpDown(true);
	if (sgpCurrentMenu == nullptr)
		SaveOptions();
}

void gmenu_update()
{
	if (sgpCurrentMenu == nullptr)
		return;
	GameMenuMove();
	if (gmenu_current_option != nullptr)
		gmenu_current_option();
}

bool gmenu_presskeys(host::KeyCode vkey)
{
	if (sgpCurrentMenu == nullptr)
		return false;
	switch (vkey) {
	case host::Key::KpEnter:
	case host::Key::Return:
		if (sgpCurrItem->enabled()) {
			PlaySFX(IS_TITLEMOV);
			sgpCurrItem->fnMenu(true);
		}
		break;
	case host::Key::Escape:
		PlaySFX(IS_TITLEMOV);
		gmenu_set_items(nullptr, nullptr);
		break;
	case host::Key::Space:
		return false;
	case host::Key::Left:
		GmenuLeftRight(false);
		break;
	case host::Key::Right:
		GmenuLeftRight(true);
		break;
	case host::Key::Up:
		GmenuUpDown(false);
		break;
	case host::Key::Down:
		GmenuUpDown(true);
		break;
	default:
		break;
	}
	return true;
}

void gmenu_slider_set(TMenuItem *pItem, int min, int max, int value)
{
	assert(pItem);
	uint16_t nSteps = std::max<uint16_t>(pItem->sliderSteps(), 2);
	pItem->setSliderStep(((max - min - 1) / 2 + (value - min) * nSteps) / (max - min));
}

int gmenu_slider_get(TMenuItem *pItem, int min, int max)
{
	uint16_t step = pItem->sliderStep();
	uint16_t steps = std::max<uint16_t>(pItem->sliderSteps(), 2);
	return min + (step * (max - min) + (steps - 1) / 2) / steps;
}

void gmenu_slider_steps(TMenuItem *pItem, int steps)
{
	pItem->dwFlags &= 0xFF000FFF;
	pItem->setSliderSteps(steps);
}

} // namespace devilution
