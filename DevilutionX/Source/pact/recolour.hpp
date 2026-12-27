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

/**
 * @brief The Sorcerer's sprite on a Warlock in Legacy: his own colours, all a little lighter.
 * @param spell The movement of a spell: the blue cloud round him is blood red then.
 */
std::array<uint8_t, 256> WarlockTable(bool spell);

} // namespace devilution
