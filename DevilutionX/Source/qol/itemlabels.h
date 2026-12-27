/**
 * @file itemlabels.h
 *
 * Adds item labels QoL feature
 */
#pragma once

#include "engine.h"

namespace devilution {

void ToggleItemLabelHighlight();
void HighlightKeyPressed(bool pressed);
bool IsItemLabelHighlighted();
void ResetItemlabelHighlighted();
bool IsHighlightingLabelsEnabled();
/** The item whose name the mouse is on, -1 for none. Godot draws the names, so only it knows (plan item 116). */
void SetItemLabelUnderMouse(int itemId);
/** Makes that item the thing under the mouse, whatever else is there. Every frame, before anything asks. */
void TakeItemOfLabel();

} // namespace devilution
