#include "host/event_queue.hpp"

#include <algorithm>
#include <atomic>
#include <deque>
#include <mutex>

namespace devilution::host {

namespace {

std::mutex g_queueMutex;
std::deque<Event> g_queue;
std::atomic<uint32_t> g_nextCustomEvent { 0x8000 };
std::atomic<uint16_t> g_modState { 0 };

} // namespace

void PushEvent(const Event &event)
{
	const std::lock_guard<std::mutex> lock(g_queueMutex);
	g_queue.push_back(event);
}

bool PollEvent(Event *out)
{
	const std::lock_guard<std::mutex> lock(g_queueMutex);
	if (g_queue.empty())
		return false;
	*out = g_queue.front();
	g_queue.pop_front();
	return true;
}

uint32_t RegisterEvents(int count)
{
	return g_nextCustomEvent.fetch_add(static_cast<uint32_t>(count));
}

uint16_t GetModState()
{
	return g_modState.load(std::memory_order_relaxed);
}

void SetModState(uint16_t mods)
{
	g_modState.store(mods, std::memory_order_relaxed);
}

namespace {

uint16_t HeldMods(uint32_t modBits)
{
	uint16_t mods = KeyMod::None;
	if ((modBits & 1) != 0) mods |= KeyMod::Shift;
	if ((modBits & 2) != 0) mods |= KeyMod::Ctrl;
	if ((modBits & 4) != 0) mods |= KeyMod::Alt;
	return mods;
}

} // namespace

Event MakeKeyEvent(uint32_t code, uint32_t state, int32_t character, uint32_t modBits)
{
	const bool pressed = state != 0;
	Event event {};
	event.type = pressed ? EventType::KeyDown : EventType::KeyUp;
	event.key.keysym.mod = HeldMods(modBits);
	event.key.keysym.sym = static_cast<KeyCode>(pressed && character >= 32 ? static_cast<uint32_t>(character) : code);
	return event;
}

Event MakeMouseButtonEvent(uint32_t code, uint32_t state, int32_t x, int32_t y)
{
	Event event {};
	event.type = (state & 1) != 0 ? EventType::MouseButtonDown : EventType::MouseButtonUp;
	event.button.button = code == 1 ? MouseButton::Left : (code == 2 ? MouseButton::Middle : MouseButton::Right);
	event.button.mod = HeldMods(state >> 1);
	event.button.x = x;
	event.button.y = y;
	return event;
}

Event MakeControllerEvent(uint32_t msgType, uint32_t code, uint32_t state, int32_t device, int32_t value)
{
	Event event {};
	switch (msgType) {
	case 6:
		event.type = state != 0 ? EventType::ControllerButtonDown : EventType::ControllerButtonUp;
		event.cbutton.which = device;
		event.cbutton.button = static_cast<uint8_t>(code);
		break;
	case 7:
		event.type = EventType::ControllerAxisMotion;
		event.caxis.which = device;
		event.caxis.axis = static_cast<uint8_t>(code);
		event.caxis.value = static_cast<int16_t>(std::clamp<int32_t>(value, -32768, 32767));
		break;
	case 8:
		event.type = EventType::ControllerDeviceAdded;
		event.cdevice.which = device;
		event.cdevice.layout = static_cast<uint8_t>(code);
		break;
	case 9:
		event.type = EventType::ControllerDeviceRemoved;
		event.cdevice.which = device;
		break;
	}
	return event;
}

} // namespace devilution::host
