#pragma once

#include <bitset>
#include <cstdint>
#include <vector>

#include "controls/controller_buttons.h"
#include "controls/game_controls.h"
#include "host/events.hpp"

namespace devilution {

/** One gamepad, as Godot reports it through the bridge (host::MakeControllerEvent()). */
class GameController {
	static std::vector<GameController> controllers_;

public:
	static void Add(int deviceId, GamepadLayout layout);
	static void Remove(int32_t instanceId);
	static GameController *Get(int32_t instanceId);
	static GameController *Get(const host::Event &event);
	static const std::vector<GameController> &All();
	static bool IsPressedOnAnyController(ControllerButton button, int32_t *which = nullptr);

	// Must be called exactly once at the start of each input event.
	void UnlockTriggerState();

	// Records a button press or release for IsPressed().
	void UpdateButtonState(const host::Event &event);

	ControllerButton ToControllerButton(const host::Event &event);

	bool IsPressed(ControllerButton button) const;
	static bool ProcessAxisMotion(const host::Event &event);
	static int32_t ToPadButton(ControllerButton button);
	static GamepadLayout getLayout(const host::Event &event);
	static GamepadLayout LayoutFromCode(uint8_t code);

private:
	std::bitset<host::PadButton::Count> pressed_buttons_;
	GamepadLayout layout_ = GamepadLayout::Generic;
	int32_t instance_id_ = -1;

	ControllerButton trigger_left_state_ = ControllerButton_NONE;
	ControllerButton trigger_right_state_ = ControllerButton_NONE;
	bool trigger_left_is_down_ = false;
	bool trigger_right_is_down_ = false;
};

} // namespace devilution
