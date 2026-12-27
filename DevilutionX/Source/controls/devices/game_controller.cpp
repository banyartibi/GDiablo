#include "controls/devices/game_controller.h"

#include <cstddef>

#include "controls/controller_motion.h"
#include "utils/log.hpp"
#include "utils/stubs.h"

namespace devilution {

std::vector<GameController> GameController::controllers_;

void GameController::UnlockTriggerState()
{
	trigger_left_state_ = ControllerButton_NONE;
	trigger_right_state_ = ControllerButton_NONE;
}

void GameController::UpdateButtonState(const host::Event &event)
{
	if (event.type != host::EventType::ControllerButtonDown && event.type != host::EventType::ControllerButtonUp)
		return;
	if (event.cbutton.button < pressed_buttons_.size())
		pressed_buttons_.set(event.cbutton.button, event.type == host::EventType::ControllerButtonDown);
}

ControllerButton GameController::ToControllerButton(const host::Event &event)
{
	switch (event.type) {
	case host::EventType::ControllerAxisMotion:
		switch (event.caxis.axis) {
		case host::PadAxis::TriggerLeft:
			if (event.caxis.value < 8192 && trigger_left_is_down_) { // 25% pressed
				trigger_left_is_down_ = false;
				trigger_left_state_ = ControllerButton_AXIS_TRIGGERLEFT;
			}
			if (event.caxis.value > 16384 && !trigger_left_is_down_) { // 50% pressed
				trigger_left_is_down_ = true;
				trigger_left_state_ = ControllerButton_AXIS_TRIGGERLEFT;
			}
			return trigger_left_state_;
		case host::PadAxis::TriggerRight:
			if (event.caxis.value < 8192 && trigger_right_is_down_) { // 25% pressed
				trigger_right_is_down_ = false;
				trigger_right_state_ = ControllerButton_AXIS_TRIGGERRIGHT;
			}
			if (event.caxis.value > 16384 && !trigger_right_is_down_) { // 50% pressed
				trigger_right_is_down_ = true;
				trigger_right_state_ = ControllerButton_AXIS_TRIGGERRIGHT;
			}
			return trigger_right_state_;
		}
		break;
	case host::EventType::ControllerButtonDown:
	case host::EventType::ControllerButtonUp:
		switch (event.cbutton.button) {
		case host::PadButton::A:
			return ControllerButton_BUTTON_A;
		case host::PadButton::B:
			return ControllerButton_BUTTON_B;
		case host::PadButton::X:
			return ControllerButton_BUTTON_X;
		case host::PadButton::Y:
			return ControllerButton_BUTTON_Y;
		case host::PadButton::LeftStick:
			return ControllerButton_BUTTON_LEFTSTICK;
		case host::PadButton::RightStick:
			return ControllerButton_BUTTON_RIGHTSTICK;
		case host::PadButton::LeftShoulder:
			return ControllerButton_BUTTON_LEFTSHOULDER;
		case host::PadButton::RightShoulder:
			return ControllerButton_BUTTON_RIGHTSHOULDER;
		case host::PadButton::Start:
			return ControllerButton_BUTTON_START;
		case host::PadButton::Back:
			return ControllerButton_BUTTON_BACK;
		case host::PadButton::DpadUp:
			return ControllerButton_BUTTON_DPAD_UP;
		case host::PadButton::DpadDown:
			return ControllerButton_BUTTON_DPAD_DOWN;
		case host::PadButton::DpadLeft:
			return ControllerButton_BUTTON_DPAD_LEFT;
		case host::PadButton::DpadRight:
			return ControllerButton_BUTTON_DPAD_RIGHT;
		default:
			break;
		}
	default:
		break;
	}
	return ControllerButton_NONE;
}

int32_t GameController::ToPadButton(ControllerButton button)
{
	if (button == ControllerButton_AXIS_TRIGGERLEFT || button == ControllerButton_AXIS_TRIGGERRIGHT)
		UNIMPLEMENTED();
	switch (button) {
	case ControllerButton_BUTTON_A:
		return host::PadButton::A;
	case ControllerButton_BUTTON_B:
		return host::PadButton::B;
	case ControllerButton_BUTTON_X:
		return host::PadButton::X;
	case ControllerButton_BUTTON_Y:
		return host::PadButton::Y;
	case ControllerButton_BUTTON_BACK:
		return host::PadButton::Back;
	case ControllerButton_BUTTON_START:
		return host::PadButton::Start;
	case ControllerButton_BUTTON_LEFTSTICK:
		return host::PadButton::LeftStick;
	case ControllerButton_BUTTON_RIGHTSTICK:
		return host::PadButton::RightStick;
	case ControllerButton_BUTTON_LEFTSHOULDER:
		return host::PadButton::LeftShoulder;
	case ControllerButton_BUTTON_RIGHTSHOULDER:
		return host::PadButton::RightShoulder;
	case ControllerButton_BUTTON_DPAD_UP:
		return host::PadButton::DpadUp;
	case ControllerButton_BUTTON_DPAD_DOWN:
		return host::PadButton::DpadDown;
	case ControllerButton_BUTTON_DPAD_LEFT:
		return host::PadButton::DpadLeft;
	case ControllerButton_BUTTON_DPAD_RIGHT:
		return host::PadButton::DpadRight;
	default:
		return host::PadButton::Invalid;
	}
}

bool GameController::IsPressed(ControllerButton button) const
{
	if (button == ControllerButton_AXIS_TRIGGERLEFT)
		return trigger_left_is_down_;
	if (button == ControllerButton_AXIS_TRIGGERRIGHT)
		return trigger_right_is_down_;
	const int32_t gcButton = ToPadButton(button);
	return gcButton != host::PadButton::Invalid && pressed_buttons_.test(gcButton);
}

bool GameController::ProcessAxisMotion(const host::Event &event)
{
	if (event.type != host::EventType::ControllerAxisMotion)
		return false;
	switch (event.caxis.axis) {
	case host::PadAxis::LeftX:
		leftStickXUnscaled = static_cast<float>(event.caxis.value);
		leftStickNeedsScaling = true;
		break;
	case host::PadAxis::LeftY:
		leftStickYUnscaled = static_cast<float>(-event.caxis.value);
		leftStickNeedsScaling = true;
		break;
	case host::PadAxis::RightX:
		rightStickXUnscaled = static_cast<float>(event.caxis.value);
		rightStickNeedsScaling = true;
		break;
	case host::PadAxis::RightY:
		rightStickYUnscaled = static_cast<float>(-event.caxis.value);
		rightStickNeedsScaling = true;
		break;
	default:
		return false;
	}
	return true;
}

void GameController::Add(int deviceId, GamepadLayout layout)
{
	Log("Adding game controller {}", deviceId);
	GameController *const known = Get(deviceId);
	if (known != nullptr) {
		known->layout_ = layout;
		return;
	}
	GameController result;
	result.instance_id_ = deviceId;
	result.layout_ = layout;
	controllers_.push_back(result);
}

void GameController::Remove(int32_t instanceId)
{
	Log("Removing game controller with instance id {}", instanceId);
	for (std::size_t i = 0; i < controllers_.size(); ++i) {
		const GameController &controller = controllers_[i];
		if (controller.instance_id_ != instanceId)
			continue;
		controllers_.erase(controllers_.begin() + i);
		return;
	}
	Log("Game controller not found with instance id: {}", instanceId);
}

GameController *GameController::Get(int32_t instanceId)
{
	for (auto &controller : controllers_) {
		if (controller.instance_id_ == instanceId)
			return &controller;
	}
	return nullptr;
}

GameController *GameController::Get(const host::Event &event)
{
	switch (event.type) {
	case host::EventType::ControllerAxisMotion:
		return Get(event.caxis.which);
	case host::EventType::ControllerButtonDown:
	case host::EventType::ControllerButtonUp:
		return Get(event.cbutton.which);
	default:
		return nullptr;
	}
}

const std::vector<GameController> &GameController::All()
{
	return controllers_;
}

bool GameController::IsPressedOnAnyController(ControllerButton button, int32_t *which)
{
	for (auto &controller : controllers_)
		if (controller.IsPressed(button)) {
			if (which != nullptr)
				*which = controller.instance_id_;

			return true;
		}
	return false;
}

GamepadLayout GameController::getLayout(const host::Event &event)
{
	const GameController *const controller = Get(event);
	return controller != nullptr ? controller->layout_ : GamepadLayout::Generic;
}

GamepadLayout GameController::LayoutFromCode(uint8_t code)
{
	switch (code) {
	case 1:
		return GamepadLayout::Xbox;
	case 2:
		return GamepadLayout::PlayStation;
	case 3:
		return GamepadLayout::Nintendo;
	default:
		return GamepadLayout::Generic;
	}
}

} // namespace devilution
