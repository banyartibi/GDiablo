#include "panels/spell_book.hpp"

#include <cstdint>

#include <fmt/format.h>

#include "control.h"
#include "engine/backbuffer_state.hpp"
#include "engine/clx_sprite.hpp"
#include "engine/load_clx.hpp"
#include "engine/rectangle.hpp"
#include "engine/render/text_render.hpp"
#include "init.h"
#include "missiles.h"
#include "panels/ui_panels.hpp"
#include "player.h"
#include "playerdat.hpp"
#include "spelldat.h"

namespace devilution {

namespace {

const size_t SpellBookPages = 6;
const size_t SpellBookPageEntries = 7;

/** Maps from spellbook page number and position to SpellID. */
const SpellID SpellPages[SpellBookPages][SpellBookPageEntries] = {
	{ SpellID::Null, SpellID::Firebolt, SpellID::ChargedBolt, SpellID::HolyBolt, SpellID::Healing, SpellID::HealOther, SpellID::Inferno },
	{ SpellID::Resurrect, SpellID::FireWall, SpellID::Telekinesis, SpellID::Lightning, SpellID::TownPortal, SpellID::Flash, SpellID::StoneCurse },
	{ SpellID::Phasing, SpellID::ManaShield, SpellID::Elemental, SpellID::Fireball, SpellID::FlameWave, SpellID::ChainLightning, SpellID::Guardian },
	{ SpellID::Nova, SpellID::Golem, SpellID::Teleport, SpellID::Apocalypse, SpellID::BoneSpirit, SpellID::BloodStar, SpellID::Etherealize },
	{ SpellID::LightningWall, SpellID::Immolation, SpellID::Warp, SpellID::Reflect, SpellID::Berserk, SpellID::RingOfFire, SpellID::Search },
	{ SpellID::Invalid, SpellID::Invalid, SpellID::Invalid, SpellID::Invalid, SpellID::Invalid, SpellID::Invalid, SpellID::Invalid }
};

/** The Warlock's own page, the first one; those of the others follow. */
const SpellID PactPage[SpellBookPageEntries] = { SpellID::Bind, SpellID::BloodArrow, SpellID::DrainLife, SpellID::DemonicFury, SpellID::TradePlaces, SpellID::BloodRitual, SpellID::DoomSerpents };

} // namespace

size_t SpellBookPageCount()
{
	return (gbIsHellfire ? 5 : 4) + (InspectPlayer->_pClass == HeroClass::Warlock ? 1 : 0);
}

SpellID GetSpellFromSpellPage(size_t page, size_t entry)
{
	assert(page <= SpellBookPages && entry <= SpellBookPageEntries);
	if (InspectPlayer->_pClass == HeroClass::Warlock) {
		if (page == 0)
			return PactPage[entry];
		page--;
		if (page == 0 && entry == 0)
			return SpellID::Invalid; // the place of the skill, which stands on his own page
	}
	if (page == 0 && entry == 0) {
		return PlayersData[static_cast<size_t>(InspectPlayer->_pClass)].skill;
	}
	return SpellPages[page][entry];
}

SpellType GetSBookTrans(SpellID ii, bool townok)
{
	Player &player = *InspectPlayer;
	if ((player._pClass == HeroClass::Monk) && (ii == SpellID::Search))
		return SpellType::Skill;
	SpellType st = SpellType::Spell;
	if ((player._pISpells & GetSpellBitmask(ii)) != 0) {
		st = SpellType::Charges;
	}
	if ((player._pAblSpells & GetSpellBitmask(ii)) != 0) {
		st = SpellType::Skill;
	}
	if (st == SpellType::Spell) {
		if (CheckSpell(*InspectPlayer, ii, st, true) != SpellCheckResult::Success) {
			st = SpellType::Invalid;
		}
		if (player.GetSpellLevel(ii) == 0) {
			st = SpellType::Invalid;
		}
	}
	if (townok && leveltype == DTYPE_TOWN && st != SpellType::Invalid && !GetSpellData(ii).isAllowedInTown()) {
		st = SpellType::Invalid;
	}

	return st;
}

} // namespace devilution
