#include "controls/menu_controls.h"

#include "DiabloUI/diabloui.h"
#include "controls/axis_direction.h"
#include "controls/controller.h"
#include "controls/controller_motion.h"
#include "controls/plrctrls.h"
#include "host/event_queue.hpp"
#include "host/events.hpp"

namespace devilution {

MenuAction GetMenuHeldUpDownAction()
{
	static AxisDirectionRepeater repeater;
	const AxisDirection dir = repeater.Get(GetLeftStickOrDpadDirection(false));
	switch (dir.y) {
	case AxisDirectionY_UP:
		return MenuAction_UP;
	case AxisDirectionY_DOWN:
		return MenuAction_DOWN;
	default:
		return MenuAction_NONE;
	}
}

std::vector<MenuAction> GetMenuActions(const host::Event &event)
{
	std::vector<MenuAction> menuActions;
	for (const ControllerButtonEvent ctrlEvent : ToControllerButtonEvents(event)) {
		if (ctrlEvent.button == ControllerButton_IGNORE) {
			continue;
		}

		bool isGamepadMotion = IsControllerMotion(event);
		DetectInputMethod(event, ctrlEvent);
		if (isGamepadMotion) {
			menuActions.push_back(GetMenuHeldUpDownAction());
			continue;
		}

		if (!ctrlEvent.up) {
			switch (TranslateTo(GamepadType, ctrlEvent.button)) {
			case ControllerButton_BUTTON_A:
			case ControllerButton_BUTTON_START:
				menuActions.push_back(MenuAction_SELECT);
				break;
			case ControllerButton_BUTTON_BACK:
			case ControllerButton_BUTTON_B:
				menuActions.push_back(MenuAction_BACK);
				break;
			case ControllerButton_BUTTON_X:
				menuActions.push_back(MenuAction_DELETE);
				break;
			case ControllerButton_BUTTON_DPAD_UP:
			case ControllerButton_BUTTON_DPAD_DOWN:
				menuActions.push_back(GetMenuHeldUpDownAction());
				break;
			case ControllerButton_BUTTON_DPAD_LEFT:
				menuActions.push_back(MenuAction_LEFT);
				break;
			case ControllerButton_BUTTON_DPAD_RIGHT:
				menuActions.push_back(MenuAction_RIGHT);
				break;
			case ControllerButton_BUTTON_LEFTSHOULDER:
				menuActions.push_back(MenuAction_PAGE_UP);
				break;
			case ControllerButton_BUTTON_RIGHTSHOULDER:
				menuActions.push_back(MenuAction_PAGE_DOWN);
				break;
			default:
				break;
			}
		}
	}
	if (!menuActions.empty()) {
		return menuActions;
	}

	if (event.type == host::EventType::MouseButtonDown) {
		switch (event.button.button) {
		case host::MouseButton::X1:
			return { MenuAction_BACK };
		}
	}

	if (event.type == host::EventType::KeyDown) {
		host::KeyCode sym = event.key.keysym.sym;
		switch (sym) {
		case host::Key::Up:
			return { MenuAction_UP };
		case host::Key::Down:
			return { MenuAction_DOWN };
		case host::Key::Tab:
			if ((host::GetModState() & host::KeyMod::Shift) != 0)
				return { MenuAction_UP };
			else
				return { MenuAction_DOWN };
		case host::Key::PageUp:
			return { MenuAction_PAGE_UP };
		case host::Key::PageDown:
			return { MenuAction_PAGE_DOWN };
		case host::Key::Return:
			if ((host::GetModState() & host::KeyMod::Alt) == 0) {
				return { MenuAction_SELECT };
			}
			break;
		case host::Key::KpEnter:
			return { MenuAction_SELECT };
		case host::Key::Space:
			if (!IsTextInputActive()) {
				return { MenuAction_SELECT };
			}
			break;
		case host::Key::Delete:
			if (!IsTextInputActive()) {
				return { MenuAction_DELETE };
			}
			break;
		case host::Key::Left:
			if (!IsTextInputActive()) {
				return { MenuAction_LEFT };
			}
			break;
		case host::Key::Right:
			if (!IsTextInputActive()) {
				return { MenuAction_RIGHT };
			}
			break;
		case host::Key::Escape:
			return { MenuAction_BACK };
		default:
			break;
		}
	}

	return {};
} // namespace devilution

} // namespace devilution
