/**
 * @file classtraits.hpp
 *
 * What sets the hero classes apart as plain numbers, one row a class, and whose voice a class has.
 * Attributes, life and mana are in PlayersData (playerdat.hpp). What only one class can do (the Monk's staff, the
 * Bard's two swords, the Barbarian's grip) stays where it is used.
 */
#pragma once

#include <cstdint>

namespace devilution {

enum class HeroClass : uint8_t;
enum class PlayerWeaponGraphic : uint8_t;

struct ClassTraits {
	/** What potions and healing spells give, in percent. */
	int lifePotionPct;
	int manaPotionPct;
	int healSpellPct;
	int healOtherPct;
	/** What spells cost, in percent. */
	int manaCostPct;
	int manaCostHellfirePct;
	/** Added to the chance to hit. */
	int meleeToHit;
	int rangedToHit;
	int magicToHit;
	/** Arrows fly faster by the hero's level divided by this; 0: they do not. */
	int arrowSpeedDivisor;
	/** A blow does double damage as often in a hundred as the hero's level says. */
	bool critByLevel;
	/** What a new hero holds in the picture. */
	PlayerWeaponGraphic startWeapon;
	/** The class whose lines, books, films and ear this one has. */
	HeroClass voice;
};

const ClassTraits &TraitsOf(HeroClass heroClass);

inline HeroClass VoiceOf(HeroClass heroClass)
{
	return TraitsOf(heroClass).voice;
}

} // namespace devilution
