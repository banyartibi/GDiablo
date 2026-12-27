/**
 * @file trn.hpp
 *
 * Contains most of trn logic
 */
#pragma once

#include <cstdint>

#include "player.h"
#include "utils/stdcompat/optional.hpp"

namespace devilution {

std::optional<std::array<uint8_t, 256>> GetClassTRN(Player &player);

} // namespace devilution
