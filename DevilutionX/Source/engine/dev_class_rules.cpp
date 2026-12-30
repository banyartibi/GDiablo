/**
 * @file dev_class_rules.cpp
 *
 * See dev_class_rules.hpp.
 */
#include "engine/dev_class_rules.hpp"

#ifdef _DEBUG
#include <algorithm>
#include <array>
#include <cstdint>
#include <cstring>
#include <initializer_list>
#include <optional>
#include <tuple>
#include <utility>
#include <vector>

#include <function_ref.hpp>

#include "classtraits.hpp"
#include "cursor.h"
#include "diablo.h"
#include "diablo_end.hpp"
#include "engine/random.hpp"
#include "engine/render_bridge.hpp"
#include "inv.h"
#include "itemdat.h"
#include "items.h"
#include "levels/gendung.h"
#include "lighting.h"
#include "menu.h"
#include "missiles.h"
#include "monster.h"
#include "multi.h"
#include "pack.h"
#include "pact/pact_books.hpp"
#include "pact/pact_demons.hpp"
#include "pact/pact_life.hpp"
#include "pact/pact_rules.hpp"
#include "pact/pact_spells.hpp"
#include "pact/pact_weapons.hpp"
#include "panels/spell_book.hpp"
#include "pfile.h"
#include "player.h"
#include "quests.h"
#include "spells.h"
#include "stores.h"
#include "utils/str_cat.hpp"
#endif

namespace devilution {

#ifdef _DEBUG
// Places that nothing outside their files reaches (monster.cpp, player.cpp, missiles.cpp).
int DevSwapMonsterBudget(int value);
bool DevHitMonster(Player &player, Monster &monster);
void DevStrike(Player &player, Direction direction);
void DevMonsterStrikes(Monster &monster, Player &player, int hit, int damage);
void DevMissileHits(Missile &missile, int damage, Point cell);

namespace {

using Numbers = std::vector<int64_t>;

constexpr int OldClasses = 6;
constexpr std::array<int, 3> HeroLevels { 1, 25, 50 };
constexpr size_t MonsterSlot = 1; // the second player's Golem: nobody uses it in a single player game

class Json {
public:
	void put(const std::string &key, const Numbers &numbers)
	{
		StrAppend(text_, text_.empty() ? "{" : ",\n", "\"", key, "\":[");
		for (size_t i = 0; i < numbers.size(); i++)
			StrAppend(text_, i == 0 ? "" : ",", std::to_string(numbers[i]));
		StrAppend(text_, "]");
	}

	std::string finish()
	{
		StrAppend(text_, "}\n");
		return std::move(text_);
	}

private:
	std::string text_;
};

/** Everything the measuring touches: taken away at the start, given back at the end. */
class Borrowed {
public:
	Borrowed()
	    : player_(std::move(*MyPlayer))
	    , inspected_(InspectPlayer)
	    , monster_(std::move(Monsters[MonsterSlot]))
	    , typeCount_(LevelMonsterTypeCount)
	    , budget_(DevSwapMonsterBudget(0))
	    , boy_(boyitem)
	    , boyLevel_(boylevel)
	    , seed_(GetLCGEngineState())
	    , hellfire_(gbIsHellfire)
	    , headless_(HeadlessMode)
	    , sound_(gbSndInited)
	    , level_(currlevel)
	    , setLevel_(setlevel)
	    , difficulty_(sgGameInitInfo.nDifficulty)
	    , demon_(GetDemonState())
	{
		for (size_t i = 0; i < types_.size(); i++)
			types_[i] = std::move(LevelMonsterTypes[i]);
		std::copy(std::begin(witchitem), std::end(witchitem), witch_.begin());
		std::copy(std::begin(Quests), std::end(Quests), quests_.begin());
		std::copy(std::begin(UniqueItemFlags), std::end(UniqueItemFlags), uniques_.begin());
		std::copy(&dMonster[0][0], &dMonster[0][0] + MAXDUNX * MAXDUNY, monsterMap_.begin());

		InspectPlayer = MyPlayer;
		HeadlessMode = true; // no pictures
		gbSndInited = false; // no sounds
		setlevel = false;
		sgGameInitInfo.nDifficulty = DIFF_NORMAL;
		for (Quest &quest : Quests)
			quest._qactive = QUEST_NOTAVAIL;
	}

	~Borrowed()
	{
		*MyPlayer = std::move(player_);
		InspectPlayer = inspected_;
		Monsters[MonsterSlot] = std::move(monster_);
		for (size_t i = 0; i < types_.size(); i++)
			LevelMonsterTypes[i] = std::move(types_[i]);
		LevelMonsterTypeCount = typeCount_;
		DevSwapMonsterBudget(budget_);
		std::copy(witch_.begin(), witch_.end(), std::begin(witchitem));
		std::copy(quests_.begin(), quests_.end(), std::begin(Quests));
		std::copy(uniques_.begin(), uniques_.end(), std::begin(UniqueItemFlags));
		std::copy(monsterMap_.begin(), monsterMap_.end(), &dMonster[0][0]);
		boyitem = boy_;
		boylevel = boyLevel_;
		gbIsHellfire = hellfire_;
		HeadlessMode = headless_;
		gbSndInited = sound_;
		currlevel = level_;
		setlevel = setLevel_;
		sgGameInitInfo.nDifficulty = difficulty_;
		SetDemonState(demon_);
		CalcPlrInv(*MyPlayer, false); // counts the life his demon holds again
		SetRndSeed(seed_);
	}

	Borrowed(const Borrowed &) = delete;
	Borrowed &operator=(const Borrowed &) = delete;

private:
	Player player_;
	Player *inspected_;
	Monster monster_;
	std::array<CMonster, MaxLvlMTypes + 1> types_;
	size_t typeCount_;
	int budget_;
	std::array<Item, WITCH_ITEMS> witch_;
	Item boy_;
	int boyLevel_;
	std::array<Quest, MAXQUESTS> quests_;
	std::array<bool, 128> uniques_;
	std::array<int16_t, MAXDUNX * MAXDUNY> monsterMap_;
	uint32_t seed_;
	bool hellfire_;
	bool headless_;
	bool sound_;
	uint8_t level_;
	bool setLevel_;
	_difficulty difficulty_;
	DemonState demon_;
};

int64_t ItemNumber(const Item &item)
{
	return item.isEmpty() ? -1 : static_cast<int64_t>(item.IDidx) * 100 + static_cast<int64_t>(item._iSpell);
}

/** One number for all that a rolled item is, and for how often the dice fell. */
class Fingerprint {
public:
	void add(int64_t value)
	{
		for (int shift = 0; shift < 64; shift += 8)
			hash_ = (hash_ ^ (static_cast<uint64_t>(value) >> shift & 0xFF)) * 1099511628211ULL;
	}

	void add(const Item &item)
	{
		for (int64_t value : std::initializer_list<int64_t> { ItemNumber(item), item._iSeed, item._iCreateInfo, item._iMagical, item._ivalue, item._iIvalue,
		         item._iCharges, item._iMinDam, item._iMaxDam, item._iAC, item._iMaxDur, item._iPrePower, item._iSufPower, item._iUid })
			add(value);
	}

	/** 32 bits: a JSON number holds them exactly. */
	[[nodiscard]] int64_t value() const
	{
		return static_cast<int64_t>((hash_ ^ hash_ >> 32) & 0xFFFFFFFF);
	}

private:
	uint64_t hash_ = 14695981039346656037ULL;
};

void MakeHero(int heroClass, int level)
{
	CreatePlayer(*MyPlayer, static_cast<HeroClass>(heroClass));
	while (MyPlayer->_pLevel < level)
		NextPlrLevel(*MyPlayer);
}

void Hold(inv_body_loc place, ItemType type, item_equip_type hands)
{
	Item &item = MyPlayer->InvBody[place];
	for (int i = IDI_GOLD; i <= IDI_ARENAPOT; i++) {
		if (AllItemsList[i].itype != type || AllItemsList[i].iLoc != hands || AllItemsList[i].iRnd == IDROP_NEVER)
			continue;
		InitializeItem(item, static_cast<_item_indexes>(i));
		item._iStatFlag = true;
		return;
	}
}

void Start(Json &json, const std::string &key)
{
	const Player &hero = *MyPlayer;
	Numbers numbers { hero._pBaseStr, hero._pBaseMag, hero._pBaseDex, hero._pBaseVit };
	for (CharacterAttribute attribute : { CharacterAttribute::Strength, CharacterAttribute::Magic, CharacterAttribute::Dexterity, CharacterAttribute::Vitality })
		numbers.push_back(hero.GetMaximumAttributeValue(attribute));
	for (int64_t value : std::initializer_list<int64_t> { hero._pMaxHP, hero._pMaxHPBase, hero._pMaxMana, hero._pMaxManaBase, hero._pBaseToBlk, hero._pStatPts,
	         hero._pgfxnum, static_cast<int64_t>(hero._pRSpell), static_cast<int64_t>(hero._pRSplType), static_cast<int64_t>(GetSpellFromSpellPage(0, 0)),
	         static_cast<int64_t>(hero._pAblSpells), static_cast<int64_t>(hero._pMemSpells), hero._pSplLvl[static_cast<int8_t>(SpellID::Firebolt)] })
		numbers.push_back(value);
	json.put(key + "start", numbers);

	Numbers items;
	for (const Item &item : hero.InvBody)
		items.push_back(ItemNumber(item));
	for (int i = 0; i < hero._pNumInv; i++)
		items.push_back(ItemNumber(hero.InvList[i]));
	for (const Item &item : hero.SpdList)
		items.push_back(ItemNumber(item));
	json.put(key + "items", items);
}

void Chances(Json &json, const std::string &key)
{
	const Player &hero = *MyPlayer;
	json.put(key + "chances", { hero.GetMeleeToHit(), hero.GetRangedToHit(), hero.GetMagicToHit(), hero.GetArmor(), hero.GetBlockChance(),
	                              hero._pMagResist, hero._pFireResist, hero._pLghtResist });
}

void Weapons(Json &json, const std::string &key)
{
	struct Set {
		const char *name;
		ItemType type;
		item_equip_type hands;
		bool shield;
	};
	const Set sets[] {
		{ "none", ItemType::None, ILOC_NONE, false },
		{ "shield", ItemType::None, ILOC_NONE, true },
		{ "sword", ItemType::Sword, ILOC_ONEHAND, false },
		{ "sword_shield", ItemType::Sword, ILOC_ONEHAND, true },
		{ "sword2", ItemType::Sword, ILOC_TWOHAND, false },
		{ "mace", ItemType::Mace, ILOC_ONEHAND, false },
		{ "mace2", ItemType::Mace, ILOC_TWOHAND, false },
		{ "axe", ItemType::Axe, ILOC_TWOHAND, false },
		{ "bow", ItemType::Bow, ILOC_TWOHAND, false },
		{ "staff", ItemType::Staff, ILOC_TWOHAND, false },
	};
	Player &hero = *MyPlayer;
	for (const Set &set : sets) {
		for (ItemType armour : { ItemType::LightArmor, ItemType::MediumArmor, ItemType::HeavyArmor }) {
			for (Item &item : hero.InvBody)
				item = {};
			if (set.type != ItemType::None)
				Hold(INVLOC_HAND_LEFT, set.type, set.hands);
			if (set.shield)
				Hold(INVLOC_HAND_RIGHT, ItemType::Shield, ILOC_ONEHAND);
			Hold(INVLOC_CHEST, armour, ILOC_ARMOR);
			CalcPlrItemVals(hero, false);
			json.put(StrCat(key, "weapon/", set.name, "/", static_cast<int>(armour)),
			    { hero._pDamageMod, hero._pIAC, hero._pIMinDam, hero._pIMaxDam, hero._pBlockFlag ? 1 : 0, hero._pgfxnum,
			        static_cast<int64_t>(hero._pIFlags), hero.GetItemLocation(hero.InvBody[INVLOC_HAND_LEFT]) });
		}
	}
}

void ManaCosts(Json &json, const std::string &key)
{
	Player &hero = *MyPlayer;
	for (int spellLevel : { 1, 15 }) {
		Numbers costs;
		for (int8_t id = static_cast<int8_t>(SpellID::FIRST); id <= static_cast<int8_t>(SpellID::RuneOfStone); id++) {
			hero._pSplLvl[id] = spellLevel;
			if (IsValidSpell(static_cast<SpellID>(id)))
				costs.push_back(GetManaAmount(hero, static_cast<SpellID>(id)));
		}
		json.put(StrCat(key, "mana_cost/", spellLevel), costs);
	}
}

template <typename Heal>
Numbers Healed(int &life, int &lifeBase, int maxLife, int maxLifeBase, Heal &&heal)
{
	Numbers gained;
	for (uint32_t seed = 1; seed <= 20; seed++) {
		life = 64;
		lifeBase = 64 + maxLifeBase - maxLife;
		SetRndSeed(seed);
		heal();
		gained.push_back(life - 64);
	}
	return gained;
}

void Healing(Json &json, const std::string &key)
{
	Player &hero = *MyPlayer;
	json.put(key + "life_potion", Healed(hero._pHitPoints, hero._pHPBase, hero._pMaxHP, hero._pMaxHPBase, [&] { hero.RestorePartialLife(); }));
	json.put(key + "mana_potion", Healed(hero._pMana, hero._pManaBase, hero._pMaxMana, hero._pMaxManaBase, [&] { hero.RestorePartialMana(); }));

	// So that no spell is cut off at the hero's own maximum.
	const int maxLife = std::exchange(hero._pMaxHP, 4000 << 6);
	const int maxLifeBase = std::exchange(hero._pMaxHPBase, 4000 << 6);
	hero._pSplLvl[static_cast<int8_t>(SpellID::HealOther)] = 3;
	json.put(key + "healing", Healed(hero._pHitPoints, hero._pHPBase, hero._pMaxHP, hero._pMaxHPBase, [&] {
		Missile missile {};
		missile._misource = hero.getId();
		missile._mispllvl = 3;
		AddMissileParameter parameter { hero.position.tile, Direction::South, nullptr, false };
		AddHealing(missile, parameter);
	}));
	json.put(key + "heal_other", Healed(hero._pHitPoints, hero._pHPBase, hero._pMaxHP, hero._pMaxHPBase, [&] { DoHealOther(hero, hero); }));
	Numbers effect;
	for (SpellID spell : { SpellID::Healing, SpellID::HealOther }) {
		int least = 0;
		int most = 0;
		GetDamageAmt(spell, &least, &most);
		effect.push_back(least);
		effect.push_back(most);
	}
	json.put(key + "healing_text", effect);
	hero._pMaxHP = maxLife;
	hero._pMaxHPBase = maxLifeBase;
	hero._pHitPoints = maxLife;
	hero._pHPBase = maxLifeBase;
}

void Arrows(Json &json, const std::string &key)
{
	Numbers speeds;
	for (auto *add : { &AddArrow, &AddElementalArrow, &AddSpectralArrow }) {
		Missile missile {};
		missile._misource = MyPlayer->getId();
		missile._micaster = TARGET_MONSTERS;
		missile.position.start = { 40, 40 };
		missile.position.tile = missile.position.start;
		missile._mlid = NO_LIGHT;
		AddMissileParameter parameter { { 60, 40 }, Direction::South, nullptr, false };
		add(missile, parameter);
		AddUnLight(missile._mlid);
		speeds.push_back(missile.position.velocity.deltaX);
		speeds.push_back(missile.position.velocity.deltaY);
		speeds.push_back(missile.var3);
	}
	json.put(key + "arrow_speed", speeds);
}

void UseMonsterType(_monster_id type)
{
	CMonster &monsterType = LevelMonsterTypes[0];
	monsterType = {};
	monsterType.type = type;
	InitMonsterGFX(monsterType);
	LevelMonsterTypeCount = 1;
	Monster &monster = Monsters[MonsterSlot];
	monster = {};
	monster.levelType = 0;
	monster.uniqueType = UniqueMonsterType::None;
	monster.talkMsg = TEXT_NONE; // one that talks cannot be hit
	monster.mode = MonsterMode::Stand;
	monster.position.tile = { 5, 5 };
	monster.position.old = { 5, 5 };
	monster.position.future = { 5, 5 };
	monster.maxHitPoints = 1 << 28;
	monster.hitPoints = 1 << 28;
}

/** The hero's blows, with the ones that hit twice as hard. */
void Blows(Json &json, const std::string &key)
{
	UseMonsterType(MT_GOLEM);
	Monster &monster = Monsters[MonsterSlot];
	Numbers damage;
	for (uint32_t seed = 1; seed <= 60; seed++) {
		monster.hitPoints = monster.maxHitPoints;
		SetRndSeed(seed * 7919);
		DevHitMonster(*MyPlayer, monster);
		damage.push_back(monster.maxHitPoints - monster.hitPoints);
	}
	json.put(key + "blows", damage);
}

/** Lets something fall on the floor, writes it down and takes it away again. */
template <typename Drop>
void Drops(Json &json, const std::string &key, uint32_t rolls, Drop &&drop)
{
	Numbers items;
	Fingerprint all;
	for (uint32_t seed = 1; seed <= rolls; seed++) {
		std::fill(std::begin(UniqueItemFlags), std::end(UniqueItemFlags), false);
		const uint8_t before = ActiveItemCount;
		SetRndSeed(seed);
		drop();
		all.add(GetLCGEngineState());
		if (ActiveItemCount == before)
			continue;
		const Item &item = Items[ActiveItems[ActiveItemCount - 1]];
		all.add(item);
		items.push_back(ItemNumber(item));
		dItem[item.position.x][item.position.y] = 0;
		DeleteItem(ActiveItemCount - 1);
	}
	json.put(key, items);
	json.put(key + "/all", { all.value() });
}

void Treasure(Json &json, const std::string &key)
{
	const Point floor = Point { 50, 50 };
	const std::pair<int, _monster_id> foes[] { { 5, MT_BFALLSP }, { 15, MT_NMAGMA }, { 30, MT_BALROG } };
	for (const auto &[level, type] : foes) {
		UseMonsterType(type);
		currlevel = std::max(level / 2, 1);
		Drops(json, StrCat(key, "drops/", level), 1000, [&] { SpawnItem(Monsters[MonsterSlot], floor, false); });
	}
	for (uint8_t level : { 4, 8, 15 }) {
		currlevel = level;
		Drops(json, StrCat(key, "books/", static_cast<int>(level)), 300, [&] { CreateTypeItem(floor, false, ItemType::Misc, IMISC_BOOK, false, false); });
	}
	for (int level : { 4, 12, 24 }) {
		Fingerprint stock;
		Numbers first;
		for (uint32_t seed = 1; seed <= 30; seed++) {
			SetRndSeed(seed);
			SpawnWitch(level);
			stock.add(GetLCGEngineState());
			for (const Item &item : witchitem) {
				if (seed == 1)
					first.push_back(ItemNumber(item));
				stock.add(item);
			}
		}
		json.put(StrCat(key, "witch/", level), first);
		json.put(StrCat(key, "witch/", level, "/all"), { stock.value() });
	}
}

void Boy(Json &json, const std::string &key)
{
	Numbers offers;
	for (uint32_t seed = 1; seed <= 30; seed++) {
		boyitem.clear();
		boylevel = 0;
		SetRndSeed(seed);
		SpawnBoy(MyPlayer->_pLevel);
		offers.push_back(ItemNumber(boyitem));
	}
	json.put(key + "boy", offers);
}

void LevelTypes(Json &json, const std::string &key, int deepest)
{
	for (int level = 1; level <= deepest; level++) {
		currlevel = level;
		Numbers types;
		for (uint32_t seed = 1; seed <= 20; seed++) {
			for (CMonster &type : LevelMonsterTypes)
				type = {};
			LevelMonsterTypeCount = 0;
			DevSwapMonsterBudget(0);
			SetRndSeed(seed);
			GetLevelMTypes();
			for (size_t i = 0; i < LevelMonsterTypeCount; i++)
				types.push_back(LevelMonsterTypes[i].type);
			types.push_back(GetLCGEngineState());
		}
		json.put(StrCat(key, "level_types/", level), types);
	}
}

/** What a hero of this class may hold of all items and uniques, and which weapons he can use through his Vitality. */
void WarlockRules(Json &json)
{
	Player &player = *MyPlayer;
	MakeHero(static_cast<int>(HeroClass::Warlock), 1);
	Numbers held;
	Numbers staves;
	Numbers othersHoldAll(OldClasses, 1);
	for (int i = IDI_GOLD; i <= IDI_LAST; i++) {
		if (AllItemsList[i].iClass != ICLASS_WEAPON && AllItemsList[i].itype != ItemType::Shield)
			continue;
		if (AllItemsList[i].itype == ItemType::Staff)
			staves.push_back(i);
		Item item;
		InitializeItem(item, static_cast<_item_indexes>(i));
		const bool plain = MayHold(player, item);
		item._iMagical = ITEM_QUALITY_MAGIC;
		if (plain || MayHold(player, item))
			held.push_back(i);
	}
	json.put("warlock/holds/common", held);
	json.put("warlock/common_staves", staves);
	Item flail;
	for (int i = IDI_GOLD; i <= IDI_LAST; i++) {
		if (AllItemsList[i].iItemId == UITYPE_FLAIL)
			InitializeItem(flail, static_cast<_item_indexes>(i));
	}
	Numbers hands;
	for (int c = 0; c <= static_cast<int>(HeroClass::Warlock); c++) {
		player._pClass = static_cast<HeroClass>(c);
		hands.push_back(player.GetItemLocation(flail) == ILOC_TWOHAND ? 2 : 1);
	}
	player._pClass = HeroClass::Warlock;
	json.put("warlock/flail_hands", hands);

	held.clear();
	staves.clear();
	for (int unique = 0; UniqueItems[unique].UIName != nullptr && UniqueItems[unique].UIItemId != UITYPE_INVALID; unique++) {
		for (int i = IDI_GOLD; i <= IDI_LAST; i++) {
			const ItemData &base = AllItemsList[i];
			if (base.iItemId != UniqueItems[unique].UIItemId) // the Butcher's Cleaver has a base that never drops
				continue;
			if (base.iClass != ICLASS_WEAPON && base.itype != ItemType::Shield)
				break;
			if (base.itype == ItemType::Staff)
				staves.push_back(unique);
			Item item;
			InitializeItem(item, static_cast<_item_indexes>(i));
			item._iMagical = ITEM_QUALITY_UNIQUE;
			item._iUid = unique;
			if (MayHold(player, item))
				held.push_back(unique);
			for (int other = 0; other < OldClasses; other++) {
				player._pClass = static_cast<HeroClass>(other);
				if (!MayHold(player, item))
					othersHoldAll[other] = 0;
			}
			player._pClass = HeroClass::Warlock;
			break;
		}
	}
	json.put("warlock/holds/uniques", held);
	json.put("warlock/unique_staves", staves);
	json.put("warlock/others", othersHoldAll);

	Item staff;
	InitializeItem(staff, IDI_SHORTSTAFF);
	const auto uses = [&](Item &item, int magic) {
		item._iMinMag = static_cast<uint8_t>(magic);
		return static_cast<int64_t>(player.CanUseItem(item));
	};
	json.put("warlock/needs/start", { uses(staff, 27), uses(staff, 28) });
	json.put("warlock/spell_hit/start", { SpellToHit(player, MissileID::BloodArrow), SpellToHit(player, MissileID::DoomSerpents), SpellToHit(player, MissileID::Firebolt) });

	Item cap;
	InitializeItem(cap, IDI_GOLD);
	cap._iClass = ICLASS_ARMOR;
	cap._itype = ItemType::Helm;
	json.put("warlock/needs/armour", { uses(cap, 11) });

	Numbers worn;
	staff._iMinMag = 30;
	player.InvBody[INVLOC_HAND_LEFT] = staff;
	Item ring;
	InitializeItem(ring, IDI_INFRARING);
	ring._iMagical = ITEM_QUALITY_MAGIC;
	ring._iIdentified = true;
	ring._iPLVit = 6;
	for (const bool on : { true, false, true }) {
		if (on)
			player.InvBody[INVLOC_RING_LEFT] = ring;
		else
			player.InvBody[INVLOC_RING_LEFT].clear();
		CalcPlrInv(player, false);
		worn.push_back(player.InvBody[INVLOC_HAND_LEFT]._iStatFlag ? 1 : 0);
	}
	json.put("warlock/needs/ring", worn);

	player.InvBody[INVLOC_RING_LEFT].clear();
	player._pBaseMag = player._pMagic = 50;
	player._pBaseVit = player._pVitality = 200;
	json.put("warlock/needs/end", { uses(staff, GetSpellData(SpellID::Apocalypse).minInt) });
	json.put("warlock/spell_hit/end", { SpellToHit(player, MissileID::BloodArrow), SpellToHit(player, MissileID::DoomSerpents), SpellToHit(player, MissileID::Firebolt) });
	Item star;
	InitializeItem(star, IDI_GOLD);
	star._itype = ItemType::Misc;
	star._iMiscId = IMISC_BOOK;
	star._iSpell = SpellID::BloodStar;
	const auto reads = [&](int magic, int vitality, uint8_t known = 0) {
		player._pMagic = magic;
		player._pVitality = vitality;
		player._pSplLvl[static_cast<int8_t>(SpellID::BloodStar)] = known;
		star.updateRequiredStatsCacheForPlayer(player);
		return static_cast<int64_t>(star._iStatFlag);
	};
	json.put("warlock/needs/star", { reads(10, 69), reads(10, 70), reads(255, 10), reads(10, 83, 1), reads(10, 84, 1) });
	player._pClass = HeroClass::Sorcerer;
	json.put("sorcerer/needs/star", { reads(69, 10), reads(70, 10), reads(10, 255) });
	json.put("sorcerer/spell_hit", { SpellToHit(player, MissileID::BloodArrow) - player.GetMagicToHit(), SpellToHit(player, MissileID::DoomSerpents) - player.GetMagicToHit() });
	player._pClass = HeroClass::Warlock;
}

/** Life that his demons lock, that he pays and that he steals. Whole points, but for what a blow gives. */
void WarlockLife(Json &json)
{
	Player &player = *MyPlayer;
	const int before = DevPretendBound(0);
	Numbers seen;
	const auto bind = [&](int demons) {
		DevPretendBound(demons);
		UpdateHeldLife(player);
	};
	const auto see = [&] {
		seen.push_back(player._pHitPoints >> 6);
		seen.push_back(player._pMaxHP >> 6);
	};
	const auto put = [&](const char *key) {
		json.put(StrCat("warlock/life/", key), seen);
		seen.clear();
	};
	const auto fresh = [&](HeroClass heroClass) {
		DevPretendBound(0);
		MakeHero(static_cast<int>(heroClass), 1);
		SetDemonState({ false, 0 });
		CalcPlrInv(player, false);
	};

	fresh(HeroClass::Warlock);
	see();
	bind(1);
	see();
	bind(0);
	see();
	put("full");

	fresh(HeroClass::Warlock);
	SetPlayerHitPoints(player, 50 << 6);
	bind(1);
	see();
	bind(0);
	see();
	put("half");

	Item ring;
	InitializeItem(ring, IDI_INFRARING);
	ring._iMagical = ITEM_QUALITY_MAGIC;
	ring._iIdentified = true;
	ring._iPLHP = 20 << 6;
	const auto wear = [&](bool on) {
		if (on)
			player.InvBody[INVLOC_RING_LEFT] = ring;
		else
			player.InvBody[INVLOC_RING_LEFT].clear();
		CalcPlrInv(player, false);
	};
	const std::pair<const char *, std::pair<int, int>> cases[] { { "ring", { 1, 50 } }, { "ring_at_the_end", { 3, 3 } } };
	for (const auto &[key, demonsAndLife] : cases) {
		fresh(HeroClass::Warlock);
		wear(true);
		bind(demonsAndLife.first);
		SetPlayerHitPoints(player, demonsAndLife.second << 6);
		seen.push_back(player._pHitPoints >> 6);
		for (const bool on : { false, true }) {
			wear(on);
			seen.push_back(player._pHitPoints >> 6);
		}
		put(key);
	}

	fresh(HeroClass::Warlock);
	bind(1);
	SetPlayerHitPoints(player, 10 << 6);
	const int full = FullMaxLife(player);
	NextPlrLevel(player);
	seen.push_back(player._pHitPoints == player._pMaxHP ? 1 : 0);
	seen.push_back(FullMaxLife(player) == full + (2 << 6) && player._pMaxHP == FullMaxLife(player) - HeldLife(FullMaxLife(player), false, 1) ? 1 : 0);
	put("level");

	fresh(HeroClass::Warlock);
	SetPlayerHitPoints(player, 50 << 6);
	for (int cost : { 10, 40, 39 }) {
		seen.push_back(PayLife(player, cost << 6) ? 1 : 0);
		seen.push_back(player._pHitPoints >> 6);
	}
	put("pay");

	UseMonsterType(MT_GOLEM);
	Monster &monster = Monsters[MonsterSlot];
	const auto blow = [&] {
		do { // until one hits
			monster.hitPoints = monster.maxHitPoints;
			DevHitMonster(player, monster);
		} while (monster.hitPoints == monster.maxHitPoints);
		return monster.maxHitPoints - monster.hitPoints;
	};
	SetRndSeed(1);
	for (HeroClass heroClass : { HeroClass::Warlock, HeroClass::Warrior }) {
		fresh(heroClass);
		bind(1);
		player._pIMinDam = player._pIMaxDam = 200;
		SetPlayerHitPoints(player, 20 << 6);
		const int damage = blow();
		const int gained = player._pHitPoints - (20 << 6);
		if (heroClass == HeroClass::Warrior) {
			seen = { gained, FullMaxLife(player) - player._pMaxHP };
			put("warrior");
			continue;
		}
		seen = { damage, gained };
		SetPlayerHitPoints(player, player._pMaxHP - 1);
		blow();
		seen.push_back(player._pHitPoints);
		seen.push_back(player._pMaxHP);
		put("stolen");
	}
	json.put("warlock/skills", { static_cast<int64_t>(GetSpellBitmask(SpellID::Null)) });
	DevPretendBound(before);
}

/** Golem from book learnt, scroll, staff, book in the bag, and among the spells of a held staff: can the hero use it? */
void GolemRules(Json &json)
{
	const int cursor = std::exchange(pcurs, CURSOR_HAND);
	for (const auto &[heroClass, key] : { std::pair { HeroClass::Warlock, "warlock/golem" }, std::pair { HeroClass::Sorcerer, "sorcerer/golem" } }) {
		MakeHero(static_cast<int>(heroClass), 1);
		Player &player = *MyPlayer;
		player._pMaxMana = player._pMana = 500 << 6;
		player._pSplLvl[static_cast<int8_t>(SpellID::Golem)] = 1;
		Item scroll;
		InitializeItem(scroll, IDI_GOLD);
		scroll._itype = ItemType::Misc;
		scroll._iMiscId = IMISC_SCROLL;
		scroll._iSpell = SpellID::Golem;
		Item book = scroll;
		book._iMiscId = IMISC_BOOK;
		player.InvList[0] = scroll;
		player._pNumInv = 1;
		Item staff;
		InitializeItem(staff, IDI_SHORTSTAFF);
		staff._iMiscId = IMISC_STAFF;
		staff._iSpell = SpellID::Golem;
		staff._iCharges = staff._iMaxCharges = 5;
		player.InvBody[INVLOC_HAND_LEFT] = staff;
		CalcPlrInv(player, false);
		json.put(key, { CheckSpell(player, SpellID::Golem, SpellType::Spell, true) == SpellCheckResult::Success ? 1 : 0,
		                  player.CanUseItem(scroll) && CanUseScroll(player, SpellID::Golem) ? 1 : 0,
		                  CanUseStaff(player, SpellID::Golem) ? 1 : 0,
		                  player.CanUseItem(book) ? 1 : 0,
		                  (player._pISpells & GetSpellBitmask(SpellID::Golem)) != 0 ? 1 : 0 });
	}
	pcurs = cursor;
}

/** What a hundred blows of his own take from his demon; how it and a Zombie stand after a hard one (MonsterMode). */
void DemonRules(Json &json)
{
	MakeHero(static_cast<int>(HeroClass::Warlock), 30);
	Monster &monster = Monsters[MonsterSlot];
	Numbers seen;
	CMonster &shape = LevelMonsterTypes[PactMonsterType];
	shape = {};
	shape.type = MT_PACT1;
	InitMonsterGFX(shape);
	for (const bool demon : { true, false }) {
		UseMonsterType(MT_NZOMBIE);
		if (demon) {
			monster.levelType = PactMonsterType;
			monster.flags |= MFLAG_GOLEM;
			for (int i = 0; i < 100; i++)
				DevHitMonster(*MyPlayer, monster);
			seen.push_back(monster.maxHitPoints - monster.hitPoints);
		}
		monster.mode = MonsterMode::Stand;
		M_StartHit(monster, 500 << 6);
		seen.push_back(static_cast<int64_t>(monster.mode));
	}
	json.put("warlock/demon", seen);
}

/** Is it prey: awake and asleep in his sight, awake and asleep behind a wall. On two cells of the level that is loaded. */
void PreyRules(Json &json)
{
	MakeHero(static_cast<int>(HeroClass::Warlock), 1);
	Monster minion {};
	const size_t count = std::exchange(ActiveMonsterCount, 1);
	const auto first = std::exchange(ActiveMonsters[0], static_cast<int>(MonsterSlot));
	Numbers seen;
	// what he sees through a grating or past one of the level's own monsters his demon may have no way to
	const auto onFoot = [&minion](Point here, Point there) { return LineClear([&minion](Point cell) { return IsTileAvailable(minion, cell); }, here, there); };
	for (const bool inSight : { true, false }) {
		const auto place = [&]() -> bool {
			for (int x = 16; x < 96; x++) {
				for (int y = 16; y < 96; y++) {
					const Point here { x, y };
					if (!IsTileWalkable(here))
						continue;
					for (int dx = -5; dx <= 5; dx++) {
						const Point there { x + dx, y + 5 };
						if (!IsTileWalkable(there) || LineClearMissile(here, there) != inSight || (inSight && !onFoot(here, there)))
							continue;
						MyPlayer->position.tile = here;
						minion.position.tile = here;
						UseMonsterType(MT_NZOMBIE);
						Monsters[MonsterSlot].position.tile = there;
						Monsters[MonsterSlot].position.future = there;
						return true;
					}
				}
			}
			return false;
		};
		const bool placed = place();
		for (const uint8_t awake : { UINT8_MAX, 0 }) {
			Monsters[MonsterSlot].activeForTicks = awake;
			seen.push_back(!placed ? -1 : FindPrey(minion, *MyPlayer) != nullptr ? 1 : 0);
		}
	}
	ActiveMonsterCount = count;
	ActiveMonsters[0] = first;
	json.put("warlock/prey", seen);
}

/** Two cells of the level that is loaded, the second at most 25 to each side of the first. */
std::optional<std::pair<Point, Point>> TwoCells(tl::function_ref<bool(Point here, Point there)> fit)
{
	for (int x = 16; x < 96; x++) {
		for (int y = 16; y < 96; y++) {
			if (!IsTileWalkable({ x, y }))
				continue;
			for (int dx = -25; dx <= 25; dx++) {
				for (int dy = -25; dy <= 25; dy++) {
					const Point there { x + dx, y + dy };
					if (InDungeonBounds(there) && IsTileWalkable(there) && fit({ x, y }, there))
						return std::pair { Point { x, y }, there };
				}
			}
		}
	}
	return {};
}

/**
 * How far his demons hunt; -1 where the level has no such place. All of them asleep: at the edge of what a phone shows of his
 * surroundings, beyond it, behind a wall for him but not for the demon, one that nobody can reach with another one behind it.
 */
void HuntRules(Json &json)
{
	constexpr size_t OtherSlot = MonsterSlot + 1;
	const auto onFoot = [](Point here, Point there) { return LineClear([](Point cell) { return IsTileWalkable(cell); }, here, there); };
	const auto cellsOff = [](Point here, Point there) { return std::abs(here.x - there.x) + std::abs(here.y - there.y); };
	MakeHero(static_cast<int>(HeroClass::Warlock), 1);
	Monster minion {};
	UseMonsterType(MT_NZOMBIE);
	Monster &prey = Monsters[MonsterSlot];
	Monster &other = Monsters[OtherSlot];
	Monster kept = std::move(other);
	const std::vector<int8_t> heroOn(&dPlayer[0][0], &dPlayer[0][0] + sizeof(dPlayer) / sizeof(dPlayer[0][0]));
	const std::vector<int16_t> monstersOn(&dMonster[0][0], &dMonster[0][0] + sizeof(dMonster) / sizeof(dMonster[0][0]));
	memset(dPlayer, 0, sizeof(dPlayer));
	memset(dMonster, 0, sizeof(dMonster));
	const size_t count = std::exchange(ActiveMonsterCount, 1);
	const std::array<int, 2> first { ActiveMonsters[0], ActiveMonsters[1] };
	ActiveMonsters[0] = static_cast<int>(MonsterSlot);
	ActiveMonsters[1] = static_cast<int>(OtherSlot);
	Numbers seen;
	const auto look = [&](std::optional<std::pair<Point, Point>> cells, Point his) {
		if (!cells) {
			seen.push_back(-1);
			return;
		}
		MyPlayer->position.tile = his;
		minion.position.tile = cells->first;
		prey.position.tile = cells->second;
		prey.position.future = cells->second;
		seen.push_back(FindPrey(minion, *MyPlayer) == &prey ? 1 : 0);
	};
	const auto edge = TwoCells([&](Point here, Point there) { return here.WalkingDistance(there) >= 12 && cellsOff(here, there) <= 18 && onFoot(here, there); });
	look(edge, edge ? edge->first : Point {});
	const auto beyond = TwoCells([&](Point here, Point there) { return cellsOff(here, there) >= 22 && cellsOff(here, there) <= 24 && LineClearMissile(here, there); });
	look(beyond, beyond ? beyond->first : Point {});

	Point his {};
	look(TwoCells([&](Point here, Point there) {
		if (here.WalkingDistance(there) != 5 || !onFoot(here, there))
			return false;
		for (const Displacement aside : { Displacement { 6, 0 }, Displacement { 0, 6 }, Displacement { -6, 0 }, Displacement { 0, -6 } }) {
			his = here + aside;
			if (IsTileWalkable(his) && !LineClearMissile(his, there))
				return true;
		}
		return false;
	}),
	    his);

	Point near {};
	const auto fenced = TwoCells([&](Point here, Point there) {
		near = here + Displacement { 3, 0 };
		if (here.WalkingDistance(there) != 8 || !onFoot(here, there) || !onFoot(here, near) || there.WalkingDistance(near) < 4)
			return false;
		bool open = true;
		for (int dx = -2; dx <= 2; dx++) {
			for (int dy = -2; dy <= 2; dy++)
				open = open && IsTileWalkable(near + Displacement { dx, dy });
		}
		return open;
	});
	if (fenced) {
		other = {};
		other.uniqueType = UniqueMonsterType::None;
		other.talkMsg = TEXT_NONE;
		other.hitPoints = prey.hitPoints;
		other.position.tile = near;
		other.position.future = near;
		ActiveMonsterCount = 2;
		for (int dx = -1; dx <= 1; dx++) {
			for (int dy = -1; dy <= 1; dy++)
				dMonster[near.x + dx][near.y + dy] = static_cast<int16_t>(OtherSlot + 1);
		}
	}
	look(fenced, fenced ? fenced->first : Point {});

	std::copy(heroOn.begin(), heroOn.end(), &dPlayer[0][0]);
	std::copy(monstersOn.begin(), monstersOn.end(), &dMonster[0][0]);
	other = std::move(kept);
	ActiveMonsterCount = count;
	ActiveMonsters[0] = first[0];
	ActiveMonsters[1] = first[1];
	json.put("warlock/hunt", seen);
}

/** How many cells of the map say that he is there, is he on one of them; the same for his own demon. */
Numbers CellsOfHisAndIts()
{
	const Point his = MyPlayer->position.tile;
	const Point its = Monsters[MyPlayerId].position.tile;
	int64_t hisCells = 0;
	int64_t itsCells = 0;
	for (int x = 0; x < MAXDUNX; x++) {
		for (int y = 0; y < MAXDUNY; y++) {
			hisCells += std::abs(dPlayer[x][y]) == static_cast<int>(MyPlayerId) + 1 ? 1 : 0;
			itsCells += std::abs(dMonster[x][y]) == static_cast<int>(MyPlayerId) + 1 ? 1 : 0;
		}
	}
	return { hisCells, dPlayer[his.x][his.y] == static_cast<int>(MyPlayerId) + 1 ? 1 : 0,
		itsCells, dMonster[its.x][its.y] == static_cast<int>(MyPlayerId) + 1 ? 1 : 0 };
}

/** What a flail does in his hands (item 152), beside his staff and beside another hero's flail. */
void FlailRules(Json &json)
{
	Player &player = *MyPlayer;
	const int before = DevPretendBound(0);
	Item flail;
	for (int i = IDI_GOLD; i <= IDI_LAST; i++) {
		if (AllItemsList[i].iItemId == UITYPE_FLAIL)
			InitializeItem(flail, static_cast<_item_indexes>(i));
	}
	flail._iStatFlag = true;
	const auto hero = [&](HeroClass heroClass, bool withFlail) {
		MakeHero(static_cast<int>(heroClass), 30);
		SetDemonState({ false, 0 });
		player._pBaseVit = 100;
		for (Item &item : player.InvBody)
			item.clear();
		if (withFlail)
			player.InvBody[INVLOC_HAND_LEFT] = flail;
		else
			Hold(INVLOC_HAND_LEFT, ItemType::Staff, ILOC_TWOHAND);
		CalcPlrInv(player, false);
	};
	const std::tuple<HeroClass, bool, bool, const char *> cases[] {
		{ HeroClass::Warlock, false, false, "staff" },
		{ HeroClass::Warlock, false, true, "staff_fury" },
		{ HeroClass::Warlock, true, false, "flail" },
		{ HeroClass::Warlock, true, true, "flail_fury" },
		{ HeroClass::Warrior, true, false, "warrior" },
	};
	SetRndSeed(1);
	for (const auto &[heroClass, withFlail, furious, key] : cases) {
		hero(heroClass, withFlail);
		StartFury(player, furious ? 1000 : 0, 1);
		json.put(StrCat("warlock/flail/", key, "/hero"), { player._pDamageMod, player.GetMeleeToHit(), player._pAFNum, SkippedBySwing(player, 0), SkippedBySwing(player, 2) });

		UseMonsterType(MT_NGOATMC); // a demon: the mace does no more to it and no less
		Monster &monster = Monsters[MonsterSlot];
		monster.goal = MonsterGoal::Normal;
		monster.maxHitPoints = 1000000 << 6;
		player._pIMinDam = player._pIMaxDam = 200;
		Direction ahead = Direction::South;
		const auto cellFree = [&](Direction direction) {
			const Point cell = player.position.tile + direction;
			return FindObjectAtPosition(cell, false) == nullptr && dMonster[cell.x][cell.y] == 0;
		};
		while (!cellFree(ahead) || !cellFree(Left(ahead)) || !cellFree(Right(ahead)))
			ahead = Right(ahead);
		Numbers struck;
		for (const Direction side : { ahead, Left(ahead), Right(ahead), Left(Left(ahead)), Opposite(ahead) }) {
			const Point cell = player.position.tile + side;
			dMonster[cell.x][cell.y] = static_cast<int16_t>(MonsterSlot) + 1;
			monster.position.tile = monster.position.future = monster.position.old = cell;
			monster.hitPoints = monster.maxHitPoints;
			SetPlayerHitPoints(player, 1 << 6);
			for (int n = 0; n < 40 && monster.hitPoints == monster.maxHitPoints; n++)
				DevStrike(player, ahead);
			struck.push_back(monster.maxHitPoints - monster.hitPoints);
			if (side == ahead)
				struck.push_back(player._pHitPoints - (1 << 6)); // what it gave him
			dMonster[cell.x][cell.y] = 0;
		}
		json.put(StrCat("warlock/flail/", key, "/struck"), struck);

		Numbers bindable;
		monster.maxHitPoints = 1000 << 6;
		for (const int life : { 333, 334, 500, 501 }) {
			monster.hitPoints = life << 6;
			bindable.push_back(CanBind(player, monster) == BindResult::Ok ? 1 : 0);
		}
		json.put(StrCat("warlock/flail/", key, "/bind"), bindable);
	}
	StartFury(player, 0, 1);
	DevPretendBound(before);
}

/** Which kinds he can bind, and when never. */
void BindRules(Json &json)
{
	Monster &monster = Monsters[MonsterSlot];
	for (const auto &[heroClass, key] : { std::pair { HeroClass::Sorcerer, "sorcerer/bindable" }, std::pair { HeroClass::Warlock, "warlock/bindable" } }) {
		MakeHero(static_cast<int>(heroClass), 1);
		Numbers kinds;
		for (int type = MT_NZOMBIE; type < NUM_MTYPES; type++) {
			UseMonsterType(static_cast<_monster_id>(type));
			monster.goal = MonsterGoal::Normal;
			monster.hitPoints = 1 << 6;
			if (CanBind(*MyPlayer, monster) == BindResult::Ok)
				kinds.push_back(type);
		}
		json.put(key, kinds);
	}
	Numbers refused;
	const auto never = [&](auto &&change) {
		UseMonsterType(MT_NGOATMC);
		monster.goal = MonsterGoal::Normal;
		monster.hitPoints = 1 << 6;
		change();
		refused.push_back(IsAnyOf(CanBind(*MyPlayer, monster), BindResult::Never, BindResult::NotNow) ? 1 : 0);
	};
	never([&] { monster.uniqueType = UniqueMonsterType::Garbud; });
	never([&] { monster.talkMsg = TEXT_GARBUD1; });
	never([&] { monster.mode = MonsterMode::Petrified; });
	never([&] { monster.flags |= MFLAG_HIDDEN; });
	never([&] { monster.flags |= MFLAG_GOLEM | MFLAG_BOUND; });
	json.put("warlock/bind_refused", refused);
}

/**
 * Has anyone lost life in 100 tries: a bound goat by his Fireball, he by its arrow and by its claws, a Zombie by its arrow;
 * and is the goat in stone after his Stone Curse.
 */
void HarmlessRules(Json &json)
{
	constexpr size_t OtherSlot = 2;
	MakeHero(static_cast<int>(HeroClass::Warlock), 30);
	Player &player = *MyPlayer;
	player._pInvincible = false;
	UseMonsterType(MT_NGOATMC);
	Monster &goat = Monsters[MonsterSlot];
	goat.flags |= MFLAG_GOLEM | MFLAG_BOUND;
	goat.golemToHit = 200;
	const Point cell { 5, 5 };
	const Point next { 5, 6 };
	player.position.tile = next;
	Monster &zombie = Monsters[OtherSlot];
	Monster otherBefore = std::move(zombie);
	zombie = {};
	const int8_t playerBefore = std::exchange(dPlayer[next.x][next.y], static_cast<int8_t>(player.getId() + 1));
	LevelMonsterTypes[1] = {};
	LevelMonsterTypes[1].type = MT_NZOMBIE;
	InitMonsterGFX(LevelMonsterTypes[1]);
	const Point far { 9, 9 };
	zombie.levelType = 1;
	zombie.uniqueType = UniqueMonsterType::None;
	zombie.talkMsg = TEXT_NONE;
	zombie.mode = MonsterMode::Stand;
	zombie.hitPoints = zombie.maxHitPoints = 1 << 28;
	zombie.position.tile = zombie.position.old = zombie.position.future = far;
	dMonster[cell.x][cell.y] = static_cast<int16_t>(MonsterSlot + 1);
	dMonster[far.x][far.y] = static_cast<int16_t>(OtherSlot + 1);

	Missile his {};
	his._mitype = MissileID::Fireball;
	his._micaster = TARGET_MONSTERS;
	his._misource = player.getId();
	Missile its {};
	its._mitype = MissileID::Arrow;
	its._micaster = TARGET_PLAYERS;
	its._misource = MonsterSlot;
	Numbers lost;
	const auto tries = [&](const int &life, auto &&strike) {
		const int before = life;
		SetRndSeed(1);
		for (int i = 0; i < 100 && life == before; i++)
			strike();
		lost.push_back(life < before ? 1 : 0);
	};
	tries(goat.hitPoints, [&] { DevMissileHits(his, 1, cell); });
	tries(player._pHitPoints, [&] { DevMissileHits(its, 1, next); });
	tries(player._pHitPoints, [&] { DevMonsterStrikes(goat, player, 1000, 1); });
	tries(zombie.hitPoints, [&] { DevMissileHits(its, 1, far); });
	dMonster[far.x][far.y] = 0;
	Missile curse {};
	curse._misource = player.getId();
	AddMissileParameter parameter { cell, Direction::South, nullptr, false };
	AddStoneCurse(curse, parameter);
	lost.push_back(goat.mode == MonsterMode::Petrified ? 1 : 0);
	json.put("warlock/harmless", lost);
	dPlayer[next.x][next.y] = playerBefore;
	zombie = std::move(otherBefore);
}

/** What is made against demons, on those that are demons to a Warlock only, on a goat, which is one to all, and on a Scavenger. */
void DemonsToHim(Json &json)
{
	Player &player = *MyPlayer;
	Monster &monster = Monsters[MonsterSlot];
	for (const auto &[heroClass, key] : { std::pair { HeroClass::Warlock, "warlock/" }, std::pair { HeroClass::Warrior, "warrior/" } }) {
		MakeHero(static_cast<int>(heroClass), 30);
		player._pInvincible = false;
		player.position.tile = { 5, 6 };
		player._pIMinDam = player._pIMaxDam = 200;
		Numbers triple;
		for (const _monster_id type : { MT_RFALLSP, MT_BIGFALL, MT_NECRMORB, MT_FIREBAT, MT_HORNED, MT_NGOATMC, MT_NSCAV }) {
			std::array<int64_t, 2> damage {};
			for (const bool on : { false, true }) {
				player._pIFlags = on ? ItemSpecialEffect::TripleDemonDamage : ItemSpecialEffect::None;
				UseMonsterType(type);
				for (uint32_t seed = 1; seed <= 60; seed++) {
					monster.hitPoints = monster.maxHitPoints;
					SetRndSeed(seed * 7919);
					DevHitMonster(player, monster);
					damage[on ? 1 : 0] += monster.maxHitPoints - monster.hitPoints;
				}
			}
			triple.push_back(damage[0] == 0 ? -1 : damage[1] * 100 / damage[0]);
		}
		json.put(StrCat(key, "triple"), triple);
		player._pIFlags = ItemSpecialEffect::None;
		Numbers helps;
		for (const _monster_id type : { MT_RFALLSP, MT_NGOATMC, MT_NSCAV }) {
			std::array<int, 2> hits {};
			for (const bool on : { false, true }) {
				player.pDamAcFlags = on ? ItemSpecialEffectHf::ACAgainstDemons : ItemSpecialEffectHf::None;
				UseMonsterType(type);
				const int chance = 30 + player.GetArmor() + 2 * (player._pLevel - static_cast<int>(monster.level(DIFF_NORMAL))); // 60 of 100
				for (uint32_t seed = 1; seed <= 200; seed++) {
					SetPlayerHitPoints(player, player._pMaxHP);
					SetRndSeed(seed * 7919);
					DevMonsterStrikes(monster, player, chance, 1);
					hits[on ? 1 : 0] += player._pHitPoints < player._pMaxHP ? 1 : 0;
				}
			}
			helps.push_back(hits[1] < hits[0] ? 1 : 0);
		}
		json.put(StrCat(key, "demon_armour"), helps);
	}
}

/** Forty throws of every level: how many of its common kinds he can bind, and the throws in which the dice themselves gave none. */
void PackRules(Json &json)
{
	const dungeon_type place = std::exchange(leveltype, DTYPE_CATHEDRAL);
	const auto throwDice = [](int level, uint32_t seed) {
		currlevel = level;
		glSeedTbl[level] = seed;
		for (CMonster &type : LevelMonsterTypes)
			type = {};
		LevelMonsterTypeCount = 0;
		DevSwapMonsterBudget(0);
		SetRndSeed(seed);
		GetLevelMTypes();
	};
	const auto kindsToBind = [] {
		int64_t kinds = 0;
		for (size_t i = 0; i < LevelMonsterTypeCount; i++) {
			const CMonster &type = LevelMonsterTypes[i];
			if ((type.placeFlags & PLACE_SCATTER) != 0 && IsDemonFor(*MyPlayer, type.type) && MonstersData[type.type].availability != MonsterAvailability::Never)
				kinds++;
		}
		return kinds;
	};
	for (const HeroClass heroClass : { HeroClass::Warlock, HeroClass::Sorcerer }) {
		MakeHero(static_cast<int>(heroClass), 1);
		int64_t added = 0;
		for (int level = 1; level <= 24; level++) {
			const uint32_t before = glSeedTbl[level];
			Numbers kinds;
			Numbers bare;
			for (uint32_t seed = 1; seed <= 40; seed++) {
				throwDice(level, seed);
				if (kindsToBind() == 0)
					bare.push_back(seed);
				const size_t types = LevelMonsterTypeCount;
				const uint32_t dice = GetLCGEngineState();
				AddDemonPack(false);
				added += LevelMonsterTypeCount - types + (GetLCGEngineState() == dice ? 0 : 1);
				kinds.push_back(kindsToBind());
			}
			glSeedTbl[level] = before;
			if (heroClass == HeroClass::Sorcerer)
				continue;
			json.put(StrCat("warlock/kinds_to_bind/", level), kinds);
			json.put(StrCat("warlock/bare_seeds/", level), bare);
		}
		if (heroClass == HeroClass::Sorcerer)
			json.put("sorcerer/kinds_added", { added });
	}
	leveltype = place;
}

/** His five books: in the place of common ones, at Adria's, packed and unpacked by a Warrior's game, and in the other classes' hands. */
void WarlockBooks(Json &json)
{
	const Point floor = Point { 50, 50 };
	const auto dropBook = [&] { CreateTypeItem(floor, false, ItemType::Misc, IMISC_BOOK, false, false); };
	for (const bool hellfire : { false, true }) {
		gbIsHellfire = hellfire;
		const std::string game = hellfire ? "hellfire" : "diablo";
		MakeHero(static_cast<int>(HeroClass::Warlock), 1);
		for (uint8_t level : { 1, 4, 8, 15 }) {
			currlevel = level;
			Drops(json, StrCat("warlock/books/", game, "/", static_cast<int>(level)), 300, dropBook);
		}
		UseMonsterType(MT_BALROG);
		Drops(json, StrCat("warlock/books/", game, "/monster"), 5000, [&] { SpawnItem(Monsters[MonsterSlot], floor, false); });

		std::array<Item, PactBookCount> dropped;
		std::array<Item, PactBookCount> bought;
		for (uint32_t seed = 1; seed <= 300; seed++) {
			SetRndSeed(seed);
			dropBook();
			const Item &item = Items[ActiveItems[ActiveItemCount - 1]];
			if (IsPactBook(item))
				dropped[item.IDidx - IDI_PACTBOOK1] = item;
			dItem[item.position.x][item.position.y] = 0;
			DeleteItem(ActiveItemCount - 1);
		}
		for (int level : { 6, 16 }) {
			Numbers stocks;
			for (uint32_t seed = 1; seed <= 40; seed++) {
				SetRndSeed(seed);
				SpawnWitch(level);
				int his = 0;
				int64_t which = -1;
				for (const Item &item : witchitem) {
					if (!IsPactBook(item))
						continue;
					his++;
					which = item.IDidx;
					bought[item.IDidx - IDI_PACTBOOK1] = item;
				}
				const bool ends = witchitem[WITCH_ITEMS - 1].isEmpty();
				stocks.push_back(his == 1 && ends ? which : -his - (ends ? 0 : 100));
			}
			json.put(StrCat("warlock/stock/", game, "/", level), stocks);
		}

		MakeHero(static_cast<int>(HeroClass::Warrior), 1);
		Numbers same;
		for (int book = 0; book < PactBookCount; book++) {
			bool right = true;
			for (const Item &item : { dropped[book], bought[book] }) {
				ItemPack packed;
				PackItem(packed, item, hellfire);
				Item back;
				UnPackItem(packed, *MyPlayer, back, hellfire);
				right = right && back.IDidx == IDI_PACTBOOK1 + book && back._iSpell == item._iSpell && string_view(back._iName) == item._iName
				    && back._ivalue == item._ivalue && back._iSeed == item._iSeed && back._iCreateInfo == item._iCreateInfo && !back._iStatFlag;
			}
			same.push_back(right ? 1 : 0);
		}
		json.put(StrCat("warlock/rebuilt/", game), same);
	}

	Numbers readable;
	for (int heroClass = 0; heroClass < OldClasses; heroClass++) {
		MakeHero(heroClass, 50);
		int64_t books = 0;
		for (int book = 0; book < PactBookCount; book++) {
			Item item;
			InitializeItem(item, static_cast<_item_indexes>(IDI_PACTBOOK1 + book));
			item.updateRequiredStatsCacheForPlayer(*MyPlayer);
			books += item._iStatFlag ? 1 : 0;
		}
		readable.push_back(books);
	}
	json.put("warlock/others_books", readable);
}

/** The spells of his own page of the book, then the first two of the next one. */
void WarlockBook(Json &json)
{
	MakeHero(static_cast<int>(HeroClass::Warlock), 1);
	Numbers spells;
	for (size_t place = 0; place < 9; place++)
		spells.push_back(static_cast<int64_t>(GetSpellFromSpellPage(place / 7, place % 7)));
	json.put("warlock/book/pages", spells);
}

/** Two fifths of the way to the most that his class can have, as a hero of level 30 about is. */
void Grow(Player &player)
{
	const auto part = [&player](CharacterAttribute attribute, int now) { return now + (player.GetMaximumAttributeValue(attribute) - now) * 2 / 5; };
	player._pStrength = player._pBaseStr = part(CharacterAttribute::Strength, player._pBaseStr);
	player._pMagic = player._pBaseMag = part(CharacterAttribute::Magic, player._pBaseMag);
	player._pDexterity = player._pBaseDex = part(CharacterAttribute::Dexterity, player._pBaseDex);
	player._pVitality = player._pBaseVit = part(CharacterAttribute::Vitality, player._pBaseVit);
}

/**
 * What Diablo leaves behind (plan item 153), three times for each class and difficulty: for each thing its number, its type, its quality,
 * the unique item it is, its spell, its price, what the hero can do with it (1 now or soon, 2 with all the attributes his class
 * can have, 0 never), and whether its seed gives the same again.
 */
void EndLoot(Json &json)
{
	for (const bool hellfire : { false, true }) {
		gbIsHellfire = hellfire;
		for (int heroClass = 0; heroClass <= static_cast<int>(HeroClass::Warlock); heroClass++) {
			for (int difficulty = 0; difficulty < 3; difficulty++) {
				MakeHero(heroClass, 30);
				Player &player = *MyPlayer;
				Grow(player);
				for (int turn = 0; turn < 3; turn++) {
					std::fill(std::begin(UniqueItemFlags), std::end(UniqueItemFlags), false);
					SetRndSeed(1000 * turn + 77);
					Numbers numbers;
					for (Item &item : EndLootFor(player, difficulty)) {
						Item again = {};
						std::fill(std::begin(UniqueItemFlags), std::end(UniqueItemFlags), false);
						RecreateItem(player, again, item.IDidx, item._iCreateInfo, item._iSeed, item._ivalue, hellfire);
						Fingerprint one;
						Fingerprint two;
						one.add(item);
						two.add(again);
						const auto fits = [&](int more) {
							return MeetsNeeds(player, item, player._pStrength + more, player._pMagic + more, player._pDexterity + more, player._pVitality + more);
						};
						const bool ever = MeetsNeeds(player, item, player.GetMaximumAttributeValue(CharacterAttribute::Strength), player.GetMaximumAttributeValue(CharacterAttribute::Magic),
						    player.GetMaximumAttributeValue(CharacterAttribute::Dexterity), player.GetMaximumAttributeValue(CharacterAttribute::Vitality));
						const int use = !MayHold(player, item) ? 0 : fits(10) ? 1 : ever ? 2 : 0;
						for (const int64_t value : std::initializer_list<int64_t> { item.IDidx, static_cast<int64_t>(item._itype), item._iMagical,
						         item._iMagical == ITEM_QUALITY_UNIQUE ? item._iUid : -1, static_cast<int64_t>(item._iSpell), item._iIvalue, use, one.value() == two.value() ? 1 : 0 })
							numbers.push_back(value);
					}
					json.put(StrCat("end_loot/", hellfire ? "hellfire" : "diablo", "/class", heroClass, "/", difficulty, "/", turn), numbers);
				}
			}
		}
	}
}

} // namespace
#endif

std::string DumpClassRules()
{
#ifdef _DEBUG
	ScopedBridgeStateLock lock;
	if (MyPlayer == nullptr || gbIsMultiplayer)
		return "{}";
	Json json;
	json.put("warlock/cells", CellsOfHisAndIts());
	const Borrowed borrowed;
	size_t size = 0; // before gbIsHellfire changes: a save's name depends on it
	std::optional<SaveReader> save = OpenSaveArchive(gSaveNumber);
	json.put("warlock/save/pact", { save && ReadArchive(*save, "pact", &size) != nullptr ? 1 : 0 });
	for (const bool hellfire : { false, true }) {
		gbIsHellfire = hellfire;
		const std::string game = hellfire ? "hellfire/" : "diablo/";
		for (int heroClass = 0; heroClass < OldClasses; heroClass++) {
			for (int level : HeroLevels) {
				const std::string key = StrCat(game, "class", heroClass, "/level", level, "/");
				currlevel = 1;
				MakeHero(heroClass, level);
				Start(json, key);
				Chances(json, key);
				ManaCosts(json, key);
				Healing(json, key);
				Arrows(json, key);
				Blows(json, key);
				Boy(json, key);
				Weapons(json, key);
			}
		}
		MakeHero(static_cast<int>(HeroClass::Warrior), 1);
		Treasure(json, game);
		LevelTypes(json, game, hellfire ? 24 : 16);
	}
	Numbers voices;
	for (int heroClass = 0; heroClass < OldClasses; heroClass++)
		voices.push_back(static_cast<int64_t>(VoiceOf(static_cast<HeroClass>(heroClass))));
	json.put("voices", voices);
	WarlockRules(json);
	WarlockLife(json);
	FlailRules(json);
	WarlockBook(json);
	WarlockBooks(json);
	GolemRules(json);
	DemonRules(json);
	PreyRules(json);
	HuntRules(json);
	BindRules(json);
	HarmlessRules(json);
	DemonsToHim(json);
	PackRules(json);
	EndLoot(json);
	return json.finish();
#else
	return {};
#endif
}

} // namespace devilution
