/**
 * @file minitext.h
 *
 * Interface of scrolling dialog text.
 */
#pragma once

#include "engine.h"
#include "textdat.h"

#include <string>
#include <vector>

namespace devilution {

/** Specify if the quest dialog window is being shown */
extern bool qtextflag;
extern int16_t g_ActiveSpeechId;

/**
 * @brief Start the given naration
 * @param m Index of narration from the Texts table
 */
void InitQTextMsg(_speech_id m);

/**
 * @brief Get formatted speech text lines for the Godot native dialogue overlay.
 */
std::vector<std::string> GetRawQTextLines();

/**
 * @brief Dismiss active quest speech narration.
 */
void DismissRawQText();

} // namespace devilution
