// controls/devices/game_controller.cpp fed by bridge events (plan item 87, Task 14).
#include "host_test.hpp"

#include <cstdlib>

#include "controls/controller_motion.h"
#include "controls/devices/game_controller.h"
#include "host/event_queue.hpp"
#include "utils/log.hpp"

// controller_motion.cpp and appfat.cpp need the whole game; only the raw stick values are used here.
namespace devilution {
void app_fatal(string_view)
{
	std::abort();
}
float leftStickXUnscaled, leftStickYUnscaled, rightStickXUnscaled, rightStickYUnscaled;
bool leftStickNeedsScaling, rightStickNeedsScaling;
} // namespace devilution

using namespace devilution;

namespace {

constexpr uint32_t Button = 6;
constexpr uint32_t Axis = 7;

void Feed(const host::Event &event)
{
	GameController *controller = GameController::Get(event);
	if (controller != nullptr)
		controller->UpdateButtonState(event);
}

} // namespace

HOST_TEST(game_controller_buttons_follow_events)
{
	GameController::Add(4, GamepadLayout::PlayStation);
	CHECK(!GameController::IsPressedOnAnyController(ControllerButton_BUTTON_START));

	Feed(host::MakeControllerEvent(Button, host::PadButton::Start, 1, 4, 0));
	int32_t which = -1;
	CHECK(GameController::IsPressedOnAnyController(ControllerButton_BUTTON_START, &which));
	CHECK(which == 4);
	CHECK(!GameController::IsPressedOnAnyController(ControllerButton_BUTTON_A));

	// Another pad, and a button the engine does not know.
	Feed(host::MakeControllerEvent(Button, host::PadButton::Start, 0, 7, 0));
	Feed(host::MakeControllerEvent(Button, 200, 1, 4, 0));
	CHECK(GameController::IsPressedOnAnyController(ControllerButton_BUTTON_START));

	Feed(host::MakeControllerEvent(Button, host::PadButton::Start, 0, 4, 0));
	CHECK(!GameController::IsPressedOnAnyController(ControllerButton_BUTTON_START));
	GameController::Remove(4);
	CHECK(GameController::All().empty());
}

HOST_TEST(game_controller_trigger_hysteresis)
{
	GameController::Add(0, GamepadLayout::Generic);
	const auto trigger = [](int value) {
		const host::Event event = host::MakeControllerEvent(Axis, host::PadAxis::TriggerLeft, 0, 0, value);
		GameController *controller = GameController::Get(event);
		controller->UnlockTriggerState();
		return controller->ToControllerButton(event);
	};
	CHECK(trigger(12000) == ControllerButton_NONE);
	CHECK(trigger(20000) == ControllerButton_AXIS_TRIGGERLEFT);
	CHECK(GameController::IsPressedOnAnyController(ControllerButton_AXIS_TRIGGERLEFT));
	CHECK(trigger(12000) == ControllerButton_NONE);
	CHECK(GameController::IsPressedOnAnyController(ControllerButton_AXIS_TRIGGERLEFT));
	CHECK(trigger(100) == ControllerButton_AXIS_TRIGGERLEFT);
	CHECK(!GameController::IsPressedOnAnyController(ControllerButton_AXIS_TRIGGERLEFT));
	GameController::Remove(0);
}

HOST_TEST(game_controller_sticks_and_layout)
{
	GameController::Add(0, GamepadLayout::Xbox);
	GameController::Add(1, GamepadLayout::Nintendo);
	const host::Event stick = host::MakeControllerEvent(Axis, host::PadAxis::LeftY, 0, 1, 1000);
	leftStickNeedsScaling = false;
	CHECK(GameController::ProcessAxisMotion(stick));
	CHECK(leftStickYUnscaled == -1000.F);
	CHECK(leftStickNeedsScaling);

	CHECK(GameController::getLayout(stick) == GamepadLayout::Nintendo);
	CHECK(GameController::getLayout(host::MakeControllerEvent(Button, 0, 1, 0, 0)) == GamepadLayout::Xbox);
	CHECK(GameController::getLayout(host::MakeControllerEvent(Button, 0, 1, 9, 0)) == GamepadLayout::Generic);

	// The same pad announced twice stays one pad, with the newer layout.
	GameController::Add(1, GamepadLayout::PlayStation);
	CHECK(GameController::All().size() == 2);
	CHECK(GameController::getLayout(stick) == GamepadLayout::PlayStation);
	GameController::Remove(0);
	GameController::Remove(1);
	GameController::Remove(1);
	CHECK(GameController::All().empty());
}

HOST_TEST(game_controller_layout_codes)
{
	CHECK(GameController::LayoutFromCode(0) == GamepadLayout::Generic);
	CHECK(GameController::LayoutFromCode(1) == GamepadLayout::Xbox);
	CHECK(GameController::LayoutFromCode(2) == GamepadLayout::PlayStation);
	CHECK(GameController::LayoutFromCode(3) == GamepadLayout::Nintendo);
	CHECK(GameController::LayoutFromCode(99) == GamepadLayout::Generic);
}
