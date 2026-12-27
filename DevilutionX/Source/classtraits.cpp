/**
 * @file classtraits.cpp
 *
 * The table of classtraits.hpp.
 */
#include "classtraits.hpp"

#include <cstddef>

#include "player.h"
#include "utils/enum_traits.h"

namespace devilution {

namespace {

const ClassTraits Traits[enum_size<HeroClass>::value] {
	// clang-format off
	// HeroClass               life potion, mana potion, healing, heal other, mana cost, in Hellfire, melee, ranged, magic, arrow speed, crit,  startWeapon,                      voice
	/* HeroClass::Warrior */   {       200,         100,     200,        200,       100,         100,    20,     10,     0,           8, true,  PlayerWeaponGraphic::SwordShield, HeroClass::Warrior },
	/* HeroClass::Rogue */     {       150,         150,     150,        150,        75,          75,     0,     20,     0,           4, false, PlayerWeaponGraphic::Bow,         HeroClass::Rogue },
	/* HeroClass::Sorcerer */  {       100,         200,     100,        100,       100,          50,     0,      0,    20,           0, false, PlayerWeaponGraphic::Staff,       HeroClass::Sorcerer },
	/* HeroClass::Monk */      {       150,         150,     200,        300,        75,          75,     0,      0,     0,           0, false, PlayerWeaponGraphic::Staff,       HeroClass::Monk },
	/* HeroClass::Bard */      {       150,         150,     150,        150,        75,          75,     0,     10,    10,           8, false, PlayerWeaponGraphic::SwordShield, HeroClass::Bard },
	/* HeroClass::Barbarian */ {       200,         100,     200,        200,       100,         100,     0,      0,     0,           0, true,  PlayerWeaponGraphic::SwordShield, HeroClass::Barbarian },
	/* HeroClass::Warlock */   {       200,         100,     100,        100,       100,         100,    10,      0,     0,           0, false, PlayerWeaponGraphic::Staff,       HeroClass::Sorcerer },
	// clang-format on
};

} // namespace

const ClassTraits &TraitsOf(HeroClass heroClass)
{
	return Traits[static_cast<size_t>(heroClass)];
}

} // namespace devilution
