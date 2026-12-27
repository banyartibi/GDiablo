#pragma once

#include <cstdint>


#include "engine/point.hpp"
#include "host/events.hpp"


namespace devilution {

using EventHandler = void (*)(const host::Event &event, uint16_t modState);

/** @brief The current input handler function */
extern EventHandler CurrentEventHandler;

EventHandler SetEventHandler(EventHandler NewProc);

bool FetchMessage(host::Event *event, uint16_t *modState);

void HandleMessage(const host::Event &event, uint16_t modState);

} // namespace devilution
