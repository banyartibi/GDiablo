#include "pact/pact_weapons.hpp"

#include "items.h"
#include "pact/pact_rules.hpp"
#include "player.h"

namespace devilution {

bool MayHold(const Player &player, const Item &item)
{
	if (player._pClass != HeroClass::Warlock)
		return true;
	if (item._itype == ItemType::Shield)
		return false;
	if (item._iClass != ICLASS_WEAPON || item._itype == ItemType::Staff)
		return true;
	return item._iMagical == ITEM_QUALITY_UNIQUE && item._iLoc == ILOC_TWOHAND && item._itype != ItemType::Bow;
}

bool NeedsVitality(const Player &player, const Item &item)
{
	return player._pClass == HeroClass::Warlock && item._iMiscId == IMISC_BOOK && item._iSpell == SpellID::BloodStar;
}

bool MeetsNeeds(const Player &player, const Item &item, int strength, int magic, int dexterity, int vitality)
{
	const int help = player._pClass == HeroClass::Warlock && item._iClass == ICLASS_WEAPON ? WeaponNeedBonus(vitality) : 0;
	return strength + help >= item._iMinStr
	    && (NeedsVitality(player, item) ? vitality : magic + help) >= item._iMinMag
	    && dexterity + help >= item._iMinDex;
}

} // namespace devilution
