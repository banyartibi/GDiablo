/**
 * @file host/events.hpp
 *
 * The core's input events without SDL (plan item 87). Names and numbers follow SDL's events, whose handlers the engine
 * was written for; the bridge builds them from Godot's input (host/event_queue.hpp).
 */
#pragma once

#include <cstdint>

#include "host/keys.hpp"

namespace devilution::host {

/** Values of Event::type. */
namespace EventType {
enum : uint32_t {
	Quit = 0x100,
	Window = 0x200, /**< Event::window */
	KeyDown = 0x300,
	KeyUp,
	TextInput = 0x303,
	MouseMotion = 0x400,
	MouseButtonDown,
	MouseButtonUp,
	MouseWheel,
	ControllerAxisMotion = 0x650,
	ControllerButtonDown,
	ControllerButtonUp,
	ControllerDeviceAdded,
	ControllerDeviceRemoved,
	User = 0x8000, /**< the core's own events start here, see RegisterEvents() */
};
}

/** Values of Event::window.event. */
namespace WindowEvent {
enum : uint8_t {
	Shown = 1,
	Hidden = 2,
	Exposed = 3,
	SizeChanged = 6,
	Minimized = 7,
	Restored = 9,
	Leave = 11,
	FocusGained = 12,
	FocusLost = 13,
	Close = 14,
};
}

/** Gamepad buttons, in the order Godot's JOY_BUTTON_ codes have too. */
namespace PadButton {
enum : int32_t {
	Invalid = -1,
	A,
	B,
	X,
	Y,
	Back,
	Guide,
	Start,
	LeftStick,
	RightStick,
	LeftShoulder,
	RightShoulder,
	DpadUp,
	DpadDown,
	DpadLeft,
	DpadRight,
	Count = 21,
};
}

/** Gamepad axes, in the order Godot's JOY_AXIS_ codes have too. */
namespace PadAxis {
enum : uint8_t {
	LeftX,
	LeftY,
	RightX,
	RightY,
	TriggerLeft,
	TriggerRight,
};
}

/** One event; only the part that belongs to `type` is filled in. */
struct Event {
	uint32_t type = 0;

	struct {
		struct {
			KeyCode sym = 0;  /**< Key:: */
			uint16_t mod = 0; /**< KeyMod:: */
		} keysym;
	} key;
	struct {
		char text[32] = {};
	} text;
	struct {
		int32_t x = 0;
		int32_t y = 0;
	} motion;
	struct {
		uint8_t button = 0; /**< MouseButton:: */
		uint8_t clicks = 0;
		uint16_t mod = 0; /**< KeyMod::, what was held at the click */
		int32_t x = 0;
		int32_t y = 0;
	} button;
	struct {
		int32_t x = 0;
		int32_t y = 0;
	} wheel;
	struct {
		uint8_t event = 0; /**< WindowEvent:: */
	} window;
	struct {
		int32_t which = 0;  /**< the pad */
		uint8_t button = 0; /**< PadButton:: */
	} cbutton;
	struct {
		int32_t which = 0;
		uint8_t axis = 0; /**< PadAxis:: */
		int16_t value = 0;
	} caxis;
	struct {
		int32_t which = 0;
		uint8_t layout = 0; /**< 0 = generic, 1 = Xbox, 2 = PlayStation, 3 = Nintendo; only when a pad is added */
	} cdevice;
};

} // namespace devilution::host
