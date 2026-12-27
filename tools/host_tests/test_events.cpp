// host/event_queue.hpp (plan item 87, Task 9).
#include "host_test.hpp"

#include <cstdint>
#include <thread>

#include <SDL.h>

#include "host/event_queue.hpp"

using namespace devilution;

namespace {

void DrainEvents()
{
	host::Event event;
	while (host::PollEvent(&event)) { }
}

} // namespace

HOST_TEST(events_custom_ids_and_fifo_order)
{
	DrainEvents();
	const uint32_t first = host::RegisterEvents(5);
	CHECK(first == 0x8000);
	CHECK(host::RegisterEvents(3) == first + 5);

	constexpr int Count = 10000;
	std::thread pusher([first] {
		for (int i = 0; i < Count; ++i) {
			host::Event event;
			event.type = host::EventType::MouseMotion;
			event.motion.x = i;
			host::PushEvent(event);
		}
		host::Event custom;
		custom.type = first + 2;
		host::PushEvent(custom);
	});

	// Polled while the other thread still pushes, as the engine does.
	int motions = 0;
	bool inOrder = true;
	bool sawCustom = false;
	host::Event event;
	while (!sawCustom) {
		if (!host::PollEvent(&event)) {
			std::this_thread::yield();
			continue;
		}
		if (event.type == first + 2) {
			sawCustom = true;
		} else {
			inOrder = inOrder && event.type == host::EventType::MouseMotion && event.motion.x == motions;
			++motions;
		}
	}
	pusher.join();
	CHECK(inOrder);
	CHECK(motions == Count);
	CHECK(!host::PollEvent(&event));
}

HOST_TEST(events_key_message_keeps_character_and_mods)
{
	const host::Event typed = host::MakeKeyEvent(0x4000003B, 1, 'a', 1 | 2);
	CHECK(typed.type == host::EventType::KeyDown);
	CHECK(typed.key.keysym.sym == 'a');
	CHECK(typed.key.keysym.mod == (host::KeyMod::Shift | host::KeyMod::Ctrl));

	const host::Event plain = host::MakeKeyEvent(0x4000003B, 1, 0, 4);
	CHECK(plain.key.keysym.sym == 0x4000003B);
	CHECK(plain.key.keysym.mod == host::KeyMod::Alt);

	// A key release never carries the character.
	const host::Event released = host::MakeKeyEvent(0x4000003B, 0, 'a', 0);
	CHECK(released.type == host::EventType::KeyUp);
	CHECK(released.key.keysym.sym == 0x4000003B);
	CHECK(released.key.keysym.mod == host::KeyMod::None);
}

// Shift with a click means "strike from where you stand". On X11 the press of Shift itself comes without Shift, so the
// click has to bring what is held.
HOST_TEST(events_mouse_button_message_keeps_mods)
{
	const host::Event press = host::MakeMouseButtonEvent(1, 1 | (1 << 1), 320, 176);
	CHECK(press.type == host::EventType::MouseButtonDown);
	CHECK(press.button.button == host::MouseButton::Left);
	CHECK(press.button.mod == host::KeyMod::Shift);
	CHECK(press.button.x == 320);
	CHECK(press.button.y == 176);
	const host::Event cast = host::MakeMouseButtonEvent(3, 1 | ((2 | 4) << 1), 0, 0);
	CHECK(cast.button.button == host::MouseButton::Right);
	CHECK(cast.button.mod == (host::KeyMod::Ctrl | host::KeyMod::Alt));
	const host::Event plain = host::MakeMouseButtonEvent(2, 1, 0, 0);
	CHECK(plain.button.button == host::MouseButton::Middle);
	CHECK(plain.button.mod == host::KeyMod::None);
	const host::Event release = host::MakeMouseButtonEvent(1, 1 << 1, 0, 0);
	CHECK(release.type == host::EventType::MouseButtonUp);
	CHECK(release.button.mod == host::KeyMod::Shift);
}

HOST_TEST(events_controller_messages)
{
	const host::Event press = host::MakeControllerEvent(6, host::PadButton::DpadRight, 1, 3, 0);
	CHECK(press.type == host::EventType::ControllerButtonDown);
	CHECK(press.cbutton.which == 3);
	CHECK(press.cbutton.button == host::PadButton::DpadRight);
	const host::Event release = host::MakeControllerEvent(6, host::PadButton::A, 0, 0, 0);
	CHECK(release.type == host::EventType::ControllerButtonUp);
	CHECK(release.cbutton.button == host::PadButton::A);

	const host::Event axis = host::MakeControllerEvent(7, host::PadAxis::RightY, 0, 1, -32768);
	CHECK(axis.type == host::EventType::ControllerAxisMotion);
	CHECK(axis.caxis.which == 1);
	CHECK(axis.caxis.axis == host::PadAxis::RightY);
	CHECK(axis.caxis.value == -32768);
	CHECK(host::MakeControllerEvent(7, host::PadAxis::TriggerLeft, 0, 0, 40000).caxis.value == 32767);

	const host::Event added = host::MakeControllerEvent(8, 2, 0, 5, 0);
	CHECK(added.type == host::EventType::ControllerDeviceAdded);
	CHECK(added.cdevice.which == 5);
	CHECK(added.cdevice.layout == 2);
	const host::Event removed = host::MakeControllerEvent(9, 0, 0, 5, 0);
	CHECK(removed.type == host::EventType::ControllerDeviceRemoved);
	CHECK(removed.cdevice.which == 5);
}

HOST_TEST(events_modstate_round_trip)
{
	host::SetModState(host::KeyMod::Shift | host::KeyMod::Alt);
	CHECK(host::GetModState() == (host::KeyMod::Shift | host::KeyMod::Alt));
	host::SetModState(host::KeyMod::None);
	CHECK(host::GetModState() == host::KeyMod::None);
}

// The numbers of host/events.hpp are SDL's; Godot's JOY_BUTTON_ and JOY_AXIS_ codes have the same order.
HOST_TEST(events_names_equal_sdl)
{
	CHECK(host::EventType::Quit == SDL_QUIT);
	CHECK(host::EventType::Window == SDL_WINDOWEVENT);
	CHECK(host::EventType::KeyDown == SDL_KEYDOWN);
	CHECK(host::EventType::KeyUp == SDL_KEYUP);
	CHECK(host::EventType::TextInput == SDL_TEXTINPUT);
	CHECK(host::EventType::MouseMotion == SDL_MOUSEMOTION);
	CHECK(host::EventType::MouseButtonDown == SDL_MOUSEBUTTONDOWN);
	CHECK(host::EventType::MouseButtonUp == SDL_MOUSEBUTTONUP);
	CHECK(host::EventType::MouseWheel == SDL_MOUSEWHEEL);
	CHECK(host::EventType::ControllerAxisMotion == SDL_CONTROLLERAXISMOTION);
	CHECK(host::EventType::ControllerButtonDown == SDL_CONTROLLERBUTTONDOWN);
	CHECK(host::EventType::ControllerButtonUp == SDL_CONTROLLERBUTTONUP);
	CHECK(host::EventType::ControllerDeviceAdded == SDL_CONTROLLERDEVICEADDED);
	CHECK(host::EventType::ControllerDeviceRemoved == SDL_CONTROLLERDEVICEREMOVED);
	CHECK(host::EventType::User == SDL_USEREVENT);

	CHECK(host::WindowEvent::Shown == SDL_WINDOWEVENT_SHOWN);
	CHECK(host::WindowEvent::Hidden == SDL_WINDOWEVENT_HIDDEN);
	CHECK(host::WindowEvent::Exposed == SDL_WINDOWEVENT_EXPOSED);
	CHECK(host::WindowEvent::SizeChanged == SDL_WINDOWEVENT_SIZE_CHANGED);
	CHECK(host::WindowEvent::Minimized == SDL_WINDOWEVENT_MINIMIZED);
	CHECK(host::WindowEvent::Restored == SDL_WINDOWEVENT_RESTORED);
	CHECK(host::WindowEvent::Leave == SDL_WINDOWEVENT_LEAVE);
	CHECK(host::WindowEvent::FocusGained == SDL_WINDOWEVENT_FOCUS_GAINED);
	CHECK(host::WindowEvent::FocusLost == SDL_WINDOWEVENT_FOCUS_LOST);
	CHECK(host::WindowEvent::Close == SDL_WINDOWEVENT_CLOSE);

	CHECK(host::PadButton::Invalid == SDL_CONTROLLER_BUTTON_INVALID);
	CHECK(host::PadButton::A == SDL_CONTROLLER_BUTTON_A);
	CHECK(host::PadButton::B == SDL_CONTROLLER_BUTTON_B);
	CHECK(host::PadButton::X == SDL_CONTROLLER_BUTTON_X);
	CHECK(host::PadButton::Y == SDL_CONTROLLER_BUTTON_Y);
	CHECK(host::PadButton::Back == SDL_CONTROLLER_BUTTON_BACK);
	CHECK(host::PadButton::Guide == SDL_CONTROLLER_BUTTON_GUIDE);
	CHECK(host::PadButton::Start == SDL_CONTROLLER_BUTTON_START);
	CHECK(host::PadButton::LeftStick == SDL_CONTROLLER_BUTTON_LEFTSTICK);
	CHECK(host::PadButton::RightStick == SDL_CONTROLLER_BUTTON_RIGHTSTICK);
	CHECK(host::PadButton::LeftShoulder == SDL_CONTROLLER_BUTTON_LEFTSHOULDER);
	CHECK(host::PadButton::RightShoulder == SDL_CONTROLLER_BUTTON_RIGHTSHOULDER);
	CHECK(host::PadButton::DpadUp == SDL_CONTROLLER_BUTTON_DPAD_UP);
	CHECK(host::PadButton::DpadDown == SDL_CONTROLLER_BUTTON_DPAD_DOWN);
	CHECK(host::PadButton::DpadLeft == SDL_CONTROLLER_BUTTON_DPAD_LEFT);
	CHECK(host::PadButton::DpadRight == SDL_CONTROLLER_BUTTON_DPAD_RIGHT);
	CHECK(host::PadButton::Count == SDL_CONTROLLER_BUTTON_MAX);

	CHECK(host::PadAxis::LeftX == SDL_CONTROLLER_AXIS_LEFTX);
	CHECK(host::PadAxis::LeftY == SDL_CONTROLLER_AXIS_LEFTY);
	CHECK(host::PadAxis::RightX == SDL_CONTROLLER_AXIS_RIGHTX);
	CHECK(host::PadAxis::RightY == SDL_CONTROLLER_AXIS_RIGHTY);
	CHECK(host::PadAxis::TriggerLeft == SDL_CONTROLLER_AXIS_TRIGGERLEFT);
	CHECK(host::PadAxis::TriggerRight == SDL_CONTROLLER_AXIS_TRIGGERRIGHT);
}
