#include "pact/pact_weapons.hpp"

#include "items.h"
#include "pact/pact_demons.hpp"
#include "pact/pact_rules.hpp"
#include "player.h"
#include "playerdat.hpp"

namespace devilution {

bool IsFlail(const Item &item)
{
	return item._itype == ItemType::Mace && item.IDidx >= 0 && AllItemsList[item.IDidx].iItemId == UITYPE_FLAIL;
}

bool HoldsFlail(const Player &player)
{
	if (player._pClass != HeroClass::Warlock)
		return false;
	for (const inv_body_loc hand : { INVLOC_HAND_LEFT, INVLOC_HAND_RIGHT }) {
		const Item &item = player.InvBody[hand];
		if (!item.isEmpty() && item._iStatFlag && IsFlail(item))
			return true;
	}
	return false;
}

bool FuryOnHim(const Player &player)
{
	return FuryActive(player) && HoldsFlail(player);
}

int SkippedBySwing(const Player &player, int skippedByItems)
{
	if (player._pClass != HeroClass::Warlock)
		return skippedByItems;
	// He strikes with a staff as fast as the Monk (plan item 116). The swing is the Sorcerer's, longer up to the hit: he skips
	// what it has more, as with a faster weapon, and the hit stays in its picture.
	if (static_cast<PlayerWeaponGraphic>(player._pgfxnum & 0xF) == PlayerWeaponGraphic::Staff)
		return skippedByItems + player._pAFNum - PlayersAnimData[static_cast<size_t>(HeroClass::Monk)].staffActionFrame;
	if (FuryOnHim(player))
		return skippedByItems + (player._pAFNum - skippedByItems) / 3;
	return skippedByItems;
}

bool MayHold(const Player &player, const Item &item)
{
	if (player._pClass != HeroClass::Warlock)
		return true;
	if (item._itype == ItemType::Shield)
		return false;
	if (item._iClass != ICLASS_WEAPON || item._itype == ItemType::Staff || IsFlail(item))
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
