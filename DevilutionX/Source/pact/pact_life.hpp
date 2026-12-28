/**
 * @file pact/pact_life.hpp
 *
 * The Warlock's life (plan item 105): his demons lock a part of it while they live, his spells are paid with it, and he steals
 * it back. Only the player's own hero has demons. Engine thread only, or with the bridge's state lock.
 */
#pragma once

namespace devilution {

struct Player;

/** His most life with nothing locked, in 1/64 points. */
int FullMaxLife(const Player &player);

/** Works out anew what his demons hold. The life he has stays, or what of it still fits: a demon's death heals nobody. */
void UpdateHeldLife(Player &player);

/** False, and nothing is taken, when it would leave him less than one point. */
bool PayLife(Player &player, int cost);

/** Up to the part that is not locked. */
void GiveLife(Player &player, int amount);

/** For the life that a spell of his brings back: a single cast gives no more than MostFromOneCast(). StartCast() begins the next one. */
void StartCast(const Player &player);
void GiveLifeOfCast(Player &player, int amount);

/** For CalcPlrItemVals(): what is locked of this much life. */
int LockLife(const Player &player, int fullMaxLife);

/**
 * For CalcPlrItemVals(): an item with life that comes off does not kill him while his demons hold life; what that gave him is
 * taken back when the item comes on again.
 * @param lifeBefore his life before the items were counted
 * @param addedBefore what items, and demons, made of his most life then
 */
void HoldOnToLife(Player &player, int lifeBefore, int addedBefore);

#ifdef _DEBUG
/** As if so many demons were bound; answers the number before. For tests. */
int DevPretendBound(int count);
#endif

} // namespace devilution
