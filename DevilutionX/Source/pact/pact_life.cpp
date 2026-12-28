#include "pact/pact_life.hpp"

#include <algorithm>
#include <utility>

#include "items.h"
#include "pact/pact_demons.hpp"
#include "pact/pact_rules.hpp"
#include "player.h"

namespace devilution {

namespace {

constexpr int OnePoint = 64;

int Locked;    // of the player's own hero, by the last count of his items
int Lent;      // see HoldOnToLife()
int GivenByCast; // by the spell he has cast last
int Pretended; // demons, for tests

} // namespace

int FullMaxLife(const Player &player)
{
	return player._pMaxHP + (&player == MyPlayer ? Locked : 0);
}

int LockLife(const Player &player, int fullMaxLife)
{
	if (&player != MyPlayer)
		return 0;
	Locked = player._pClass == HeroClass::Warlock ? HeldLife(fullMaxLife, HasDemon(player), BoundCount() + Pretended) : 0;
	return Locked;
}

void HoldOnToLife(Player &player, int lifeBefore, int addedBefore)
{
	if (&player != MyPlayer)
		return;
	if (Locked == 0) {
		Lent = 0;
		return;
	}
	const int more = player._pMaxHP - player._pMaxHPBase - addedBefore;
	if (more > 0 && Lent > 0) {
		const int back = std::min({ more, Lent, player._pHitPoints - OnePoint });
		if (back > 0) {
			SetPlayerHitPoints(player, player._pHitPoints - back);
			Lent -= back;
		}
	}
	if (lifeBefore >= OnePoint && player._pHitPoints < OnePoint) {
		Lent += OnePoint - player._pHitPoints;
		SetPlayerHitPoints(player, OnePoint);
	}
}

void UpdateHeldLife(Player &player)
{
	const int life = player._pHitPoints;
	const int lent = Lent;
	CalcPlrInv(player, false);
	if (Locked > 0)
		Lent = lent;
	if (life >= OnePoint)
		SetPlayerHitPoints(player, std::clamp(life, OnePoint, player._pMaxHP));
}

bool PayLife(Player &player, int cost)
{
	if (!CanPay(player._pHitPoints, cost))
		return false;
	SetPlayerHitPoints(player, player._pHitPoints - cost);
	return true;
}

void GiveLife(Player &player, int amount)
{
	if (amount > 0 && player._pHitPoints >= OnePoint)
		SetPlayerHitPoints(player, std::min(player._pHitPoints + amount, player._pMaxHP));
}

void StartCast(const Player &player)
{
	if (&player == MyPlayer)
		GivenByCast = 0;
}

void GiveLifeOfCast(Player &player, int amount)
{
	if (&player == MyPlayer) {
		amount = std::min(amount, MostFromOneCast(player._pMaxHP) - GivenByCast);
		GivenByCast += std::max(amount, 0);
	}
	GiveLife(player, amount);
}

#ifdef _DEBUG
int DevPretendBound(int count)
{
	return std::exchange(Pretended, count);
}
#endif

} // namespace devilution
