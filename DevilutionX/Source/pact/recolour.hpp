/**
 * @file pact/recolour.hpp
 *
 * Palette tables that recolour a sprite of the player's own game files in memory: no picture is stored (Rule #12).
 */
#pragma once

#include <array>
#include <cstdint>

#include "host/image.hpp"

namespace devilution {

/**
 * @brief For every palette entry the one to draw instead. Only 128 to 254 change, and only among themselves: the lower half
 * belongs to the level, 255 is white in every palette.
 */
std::array<uint8_t, 256> DarkRedTable(const std::array<host::Color, 256> &palette);

/** @brief The Warrior's sprite on a Warlock in Legacy: blood red steel and leather, black cloth, his own skin (item 149). */
std::array<uint8_t, 256> WarlockTable();

/**
 * @brief Which of the Warrior's pictures shows a frame of the Warlock, whose movements have other lengths.
 * @param action The frame in which the blow or the spell comes, 0 for a movement without one; pictureAction: the same in the pictures.
 */
int WarriorPicture(int frame, int frames, int action, int pictures, int pictureAction);

} // namespace devilution
