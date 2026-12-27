#include "controls/controller.h"

#include <cmath>

#include "controls/devices/game_controller.h"
#include "host/events.hpp"


namespace devilution {

void UnlockControllerState(const host::Event &event)
{
	GameController *const controller = GameController::Get(event);
	if (controller != nullptr) {
		controller->UnlockTriggerState();
		controller->UpdateButtonState(event);
	}
}

StaticVector<ControllerButtonEvent, 4> ToControllerButtonEvents(const host::Event &event)
{
	ControllerButtonEvent result { ControllerButton_NONE, false };
	switch (event.type) {
	case host::EventType::ControllerButtonUp:
	case host::EventType::KeyUp:
		result.up = true;
		break;
	default:
		break;
	}
	GameController *const controller = GameController::Get(event);
	if (controller != nullptr) {
		result.button = controller->ToControllerButton(event);
		if (result.button != ControllerButton_NONE) {
			if (result.button == ControllerButton_AXIS_TRIGGERLEFT || result.button == ControllerButton_AXIS_TRIGGERRIGHT) {
				result.up = !controller->IsPressed(result.button);
			}
			return { result };
		}
	}

	return { result };
}

bool IsControllerButtonPressed(ControllerButton button)
{
	if (GameController::IsPressedOnAnyController(button))
		return true;
	return false;
}

bool IsControllerButtonComboPressed(ControllerButtonCombo combo)
{
	return IsControllerButtonPressed(combo.button)
	    && (combo.modifier == ControllerButton_NONE || IsControllerButtonPressed(combo.modifier));
}

bool HandleControllerAddedOrRemovedEvent(const host::Event &event)
{
	switch (event.type) {
	case host::EventType::ControllerDeviceAdded:
		GameController::Add(event.cdevice.which, GameController::LayoutFromCode(event.cdevice.layout));
		break;
	case host::EventType::ControllerDeviceRemoved:
		GameController::Remove(event.cdevice.which);
		break;
	default:
		return false;
	}
	return true;
}

} // namespace devilution
