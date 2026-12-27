#pragma once


#include "controls/controller.h"
#include "controls/controller_motion.h"
#include "engine/render_bridge.hpp"
#include "host/event_queue.hpp"
#include "host/events.hpp"

namespace devilution {

/** Takes the next event off the queue and lets the pads follow it. */
inline bool PollInputEvent(host::Event *event)
{
	PollGodotBridgeInput();
	if (!host::PollEvent(event))
		return false;
	UnlockControllerState(*event);
	ProcessControllerMotion(*event);

	return true;
}

} // namespace devilution
