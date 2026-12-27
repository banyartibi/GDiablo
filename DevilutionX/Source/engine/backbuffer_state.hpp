#pragma once

#include <cstdint>

namespace devilution {

enum class PanelDrawComponent {
	Health,
	Mana,
	ControlButtons,
	Belt,

	FIRST = Health,
	LAST = Belt
};

void InitBackbufferState();

void RedrawEverything();
bool IsRedrawEverything();
void RedrawViewport();
void RedrawComplete();

void RedrawComponent(PanelDrawComponent component);
bool IsRedrawComponent(PanelDrawComponent component);
void RedrawComponentComplete(PanelDrawComponent component);

} // namespace devilution
