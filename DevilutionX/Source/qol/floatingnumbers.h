/**
 * @file floatingnumbers.h
 *
 * Adds floating numbers QoL feature
 */
#pragma once

#include "engine/point.hpp"
#include "misdat.h"
#include "monster.h"
#include "player.h"

namespace devilution {

void AddFloatingNumber(DamageType damageType, const Monster &monster, int damage);
void AddFloatingNumber(DamageType damageType, const Player &player, int damage);
void UpdateFloatingNumbers();
void ClearFloatingNumbers();

} // namespace devilution
