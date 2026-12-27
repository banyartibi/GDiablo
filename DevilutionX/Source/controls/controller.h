#pragma once


#include "controller_buttons.h"
#include "host/events.hpp"
#include "utils/static_vector.hpp"

namespace devilution {

struct ControllerButtonEvent {
	ControllerButtonEvent(ControllerButton button, bool up)
	    : button(button)
	    , up(up)
	{
	}

	ControllerButton button;
	bool up;
};

// Must be called exactly once at the start of each SDL input event.
void UnlockControllerState(const host::Event &event);

StaticVector<ControllerButtonEvent, 4> ToControllerButtonEvents(const host::Event &event);

bool IsControllerButtonPressed(ControllerButton button);
bool IsControllerButtonComboPressed(ControllerButtonCombo combo);

bool HandleControllerAddedOrRemovedEvent(const host::Event &event);

} // namespace devilution
