/**
 * @file stores.h
 *
 * Interface of functionality for stores and towner dialogs.
 */
#pragma once

#include <cstdint>

#include "DiabloUI/ui_flags.hpp"
#include "control.h"
#include "engine.h"
#include "engine/clx_sprite.hpp"
#include "utils/attributes.h"
#include "utils/stdcompat/optional.hpp"

#include "towners.h"

namespace devilution {

#define WITCH_ITEMS 25
#define SMITH_ITEMS 25
#define SMITH_PREMIUM_ITEMS 15
#define STORE_LINES 104

enum class TalkID : uint8_t {
	None,
	Smith,
	SmithBuy,
	SmithSell,
	SmithRepair,
	Witch,
	WitchBuy,
	WitchSell,
	WitchRecharge,
	NoMoney,
	NoRoom,
	Confirm,
	Boy,
	BoyBuy,
	Healer,
	Storyteller,
	HealerBuy,
	StorytellerIdentify,
	SmithPremiumBuy,
	Gossip,
	StorytellerIdentifyShow,
	Tavern,
	Drunk,
	Barmaid,
};

/** Currently active store */
extern TalkID stextflag;

/** Currently active talker / store NPC */
extern _talker_id talker;

/** Export modal/dialog text lines (NPC talk + store menu) for the Godot bridge. */
struct D1StoreLineInfo {
	std::string text;
	bool selectable = false;
	int price = 0;
	bool power = false; // what the magic of the item above adds
};
std::vector<D1StoreLineInfo> GetStoreDialogLines();

/** Where a shop list longer than its four places stands: its first item shown and the last value that can take. */
struct D1StorePage {
	int first = -1; // -1: no such list is open
	int max = 0;
};
D1StorePage GetStorePage();
/** Moves the list on (or back) by some items and fills its lines again. Engine thread. */
void ScrollStore(int items);
int GetCurrentStextSel();

/** What an open shop list is for. */
enum class StoreListKind : uint8_t {
	None,
	Buy,
	Sell,
	Repair,
	Recharge,
	Identify,
};

struct StoreGood {
	const Item *item;
	int price;
	bool worn; // on the hero's body, not in the bag
};

enum class StoreAnswer : uint8_t {
	Done,
	NoMoney,
	NoRoom,
	Nothing, // no such row
};

/** The last deal made with DealWithStoreItem(). */
struct StoreDeal {
	int count = 0; // grows by one with each
	StoreAnswer answer = StoreAnswer::Done;
	Item item; // what was bought, sold, repaired, recharged or identified
};

StoreListKind GetStoreListKind();
/** The whole list, not the four rows the engine shows of it. Valid until the engine's next turn. */
std::vector<StoreGood> GetStoreGoods();
/** Picks a row of the open list and says yes. The engine's own checks for money and room apply; the list is open again afterwards. */
void DealWithStoreItem(int index);
const StoreDeal &GetLastStoreDeal();
bool IsRenderGold();
uint32_t GetStoreGold();
void ActivateStextItem(int index);
void SelectStextItem(int index);
std::string GetActiveTalkerName();

/** Current index into storehidx/storehold */
extern DVL_API_FOR_TEST int storenumh;
/** Map of inventory items being presented in the store */
extern int8_t storehidx[48];
/** Copies of the players items as presented in the store */
extern DVL_API_FOR_TEST Item storehold[48];

/** Items sold by Griswold */
extern Item smithitem[SMITH_ITEMS];
/** Number of premium items for sale by Griswold */
extern int numpremium;
/** Base level of current premium items sold by Griswold */
extern int premiumlevel;
/** Premium items sold by Griswold */
extern Item premiumitems[SMITH_PREMIUM_ITEMS];

/** Items sold by Pepin */
extern Item healitem[20];

/** Items sold by Adria */
extern Item witchitem[WITCH_ITEMS];

/** Current level of the item sold by Wirt */
extern int boylevel;
/** Current item sold by Wirt */
extern Item boyitem;

void AddStoreHoldRepair(Item *itm, int8_t i);

/** Clears premium items sold by Griswold and Wirt. */
void InitStores();

/** Spawns items sold by vendors, including premium items sold by Griswold and Wirt. */
void SetupTownStores();

void FreeStoreMem();

void ClearSText(int s, int e);
void StartStore(TalkID s);
void StoreESC();
void StoreUp();
void StoreDown();
void StorePrior();
void StoreNext();
void TakePlrsMoney(int cost);
void StoreEnter();

} // namespace devilution
