/**
 * @file host/event_queue.hpp
 *
 * The core's event queue without SDL (plan item 87). Godot's input reaches it through the bridge
 * (PollGodotBridgeInput() in engine/render_bridge.cpp); nothing else feeds it but the core itself.
 */
#pragma once

#include <cstdint>

#include "host/events.hpp"

namespace devilution::host {

/** Appends a copy of the event. May be called from any thread. */
void PushEvent(const Event &event);

/** Takes the oldest event; false when the queue is empty. Engine thread only. */
bool PollEvent(Event *out);

/** Reserves `count` ids for the core's own events and returns the first one; the first call returns 0x8000. */
uint32_t RegisterEvents(int count);

/** The held modifier keys (KeyMod::), as the bridge last reported them. */
uint16_t GetModState();
void SetModState(uint16_t mods);

/**
 * The bridge's key message as an event. `character` is the typed character (0 = none): a key press carries it instead
 * of `code`, so text input keeps case and symbols. `modBits`: 1 = Shift, 2 = Ctrl, 4 = Alt.
 */
Event MakeKeyEvent(uint32_t code, uint32_t state, int32_t character, uint32_t modBits);

/**
 * The bridge's mouse button message as an event: `code` 1 = left, 2 = middle, 3 = right; `state` bit 0 = pressed, above it
 * the modBits of MakeKeyEvent(). A click brings its own: the last key message may not know of a held Shift (on X11 the
 * press of Shift itself comes without it), and one frame may bring the click and the release of Shift.
 */
Event MakeMouseButtonEvent(uint32_t code, uint32_t state, int32_t x, int32_t y);

/**
 * The bridge's gamepad messages as events, `device` being Godot's number of the pad:
 * 6 = button (`code` = PadButton::, `state` 1/0), 7 = axis (`code` = PadAxis::, `value` -32768..32767),
 * 8 = pad added (`code` = its layout, see Event::cdevice), 9 = pad removed.
 */
Event MakeControllerEvent(uint32_t msgType, uint32_t code, uint32_t state, int32_t device, int32_t value);

} // namespace devilution::host
