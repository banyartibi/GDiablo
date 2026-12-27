/**
 * @file frame_update.cpp
 *
 * What a frame of the game decides without a picture: Godot draws the game, the engine only says what is where.
 */
#include "engine/frame_update.hpp"

#include <cstdint>

#include "control.h"
#include "diablo.h"
#include "engine/backbuffer_state.hpp"
#include "engine/clx_sprite.hpp"
#include "engine/dx.h"
#include "engine/render/scrollrt.h"
#include "engine/render_bridge.hpp"
#include "gmenu.h"
#include "items.h"
#include "missiles.h"
#include "monster.h"
#include "nthread.h"
#include "player.h"
#include "qol/floatingnumbers.h"
#include "qol/itemlabels.h"
#include "utils/enum_traits.h"

namespace devilution {

namespace {

/**
 * @brief Could the missile (at the next game tick) collide? This method is a simplified version of CheckMissileCol (for example without random).
 */
bool CouldMissileCollide(Point tile, bool checkPlayerAndMonster)
{
	if (!InDungeonBounds(tile))
		return true;
	if (checkPlayerAndMonster) {
		if (dMonster[tile.x][tile.y] > 0)
			return true;
		if (dPlayer[tile.x][tile.y] > 0)
			return true;
	}

	return IsMissileBlockedByTile(tile);
}

void UpdateMissilePositionForRendering(Missile &m, int progress)
{
	DisplacementOf<int64_t> velocity = m.position.velocity;
	velocity *= progress;
	velocity /= AnimationInfo::baseValueFraction;
	Displacement pixelsTravelled = (m.position.traveled + Displacement { static_cast<int>(velocity.deltaX), static_cast<int>(velocity.deltaY) }) >> 16;
	Displacement tileOffset = pixelsTravelled.screenToMissile();

	// calculcate the future missile position
	m.position.tileForRendering = m.position.start + tileOffset;
	m.position.offsetForRendering = pixelsTravelled + tileOffset.worldToScreen();
}

void UpdateMissileRendererData(Missile &m)
{
	m.position.tileForRendering = m.position.tile;
	m.position.offsetForRendering = m.position.offset;

	const MissileMovementDistribution missileMovement = GetMissileData(m._mitype).movementDistribution;
	// don't calculate missile position if they don't move
	if (missileMovement == MissileMovementDistribution::Disabled || m.position.velocity == Displacement {})
		return;

	int progress = ProgressToNextGameTick;
	UpdateMissilePositionForRendering(m, progress);

	// In some cases this calculcated position is invalid.
	// For example a missile shouldn't move inside a wall.
	// In this case the game logic don't advance the missile position and removes the missile or shows an explosion animation at the old position.
	// For the animation distribution logic this means we are not allowed to move to a tile where the missile could collide, cause this could be a invalid position.

	// If we are still at the current tile, this tile was already checked and is a valid tile
	if (m.position.tileForRendering == m.position.tile)
		return;

	// If no collision can happen at the new tile we can advance
	if (!CouldMissileCollide(m.position.tileForRendering, missileMovement == MissileMovementDistribution::Blockable))
		return;

	// The new tile could be invalid, so don't advance to it.
	// We search the last offset that is in the old (valid) tile.
	// Implementation note: If someone knows the correct math to calculate this without the loop, I would really appreciate it.
	while (m.position.tile != m.position.tileForRendering) {
		progress -= 1;

		if (progress <= 0) {
			m.position.tileForRendering = m.position.tile;
			m.position.offsetForRendering = m.position.offset;
			return;
		}

		UpdateMissilePositionForRendering(m, progress);
	}
}

// D1DE plan item 57: a player without sprites is repaired here, on the engine thread, the only writer of player
// graphics; otherwise nothing would show the hero again.
void RepairPlayerSprites()
{
	for (Player &player : Players) {
		if (player.plractive && player.isOnActiveLevel() && !player.previewCelSprite && !player.AnimInfo.sprites)
			EnsurePlayerAnimSprites(player);
	}
}

void QueueItemLabel(Point tile, Point screen)
{
	const int8_t itemId = dItem[tile.x][tile.y];
	if (itemId <= 0)
		return;
	const Item &item = Items[itemId - 1];
	// An item that still falls has no label
	if (!item.AnimInfo.isLastFrame() && item._iCurs != ICURS_MAGIC_ROCK)
		return;
	const ClxSprite sprite = item.AnimInfo.currentSprite();
	AddItemToLabelQueue(itemId - 1, { screen.x - CalculateWidth2(sprite.width()), screen.y });
}

void UpdateDeadPlayerFlag(Point tile)
{
	if (!TileContainsDeadPlayer(tile))
		return;
	dFlags[tile.x][tile.y] &= ~DungeonFlag::DeadPlayer;
	for (const Player &player : Players) {
		if (player.plractive && player._pHitPoints == 0 && player.isOnActiveLevel() && player.position.tile == tile)
			dFlags[tile.x][tile.y] |= DungeonFlag::DeadPlayer;
	}
}

} // namespace

void UpdateMissilesRendererData()
{
	for (Missile &missile : Missiles)
		UpdateMissileRendererData(missile);
}

void UpdateGameFrame()
{
	if (!gbRunGame || HeadlessMode)
		return;

	{
		// Godot reads what changes here in its own thread
		ScopedBridgeStateLock bridgeLock;
		nthread_UpdateProgressToNextGameTick();
		UpdateMissilesRendererData();
		RepairPlayerSprites();
		const VisibleTiles tiles = GetVisibleTiles(ViewPosition);
		VisitVisibleTiles(tiles.first, tiles.offset, tiles.rows, tiles.columns, [](Point tile, Point screen) {
			QueueItemLabel(tile, screen);
			UpdateDeadPlayerFlag(tile);
		});
		LayOutItemLabels();
		UpdateFloatingNumbers();
	}

	gmenu_update(); // its options may save or load a game, so not under the lock

	{
		ScopedBridgeStateLock bridgeLock;
		UpdateInfoText();
		control_update_life_mana();
	}

	RedrawComplete();
	for (PanelDrawComponent component : enum_values<PanelDrawComponent>()) {
		if (IsRedrawComponent(component))
			RedrawComponentComplete(component);
	}

	PresentGameFrame();
}

} // namespace devilution
