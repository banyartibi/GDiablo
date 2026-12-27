/**
 * @file frame_update.hpp
 *
 * What a frame of the game decides without a picture: Godot draws the game, the engine only says what is where.
 */
#pragma once

#include "engine/direction.hpp"
#include "engine/displacement.hpp"
#include "engine/path.h"
#include "engine/point.hpp"
#include "levels/gendung.h"
#include "utils/bitset2d.hpp"
#include "utils/ui_fwd.h"

namespace devilution {

/**
 * @brief One frame of the game: missiles between two ticks, item labels and what is under the mouse, texts, the game menu
 */
void UpdateGameFrame();

/**
 * @brief Moves the missiles to where they are between two game ticks
 */
void UpdateMissilesRendererData();

inline bool IsWall(Point position)
{
	return TileHasAny(dPiece[position.x][position.y], TileProperties::Solid) || dSpecial[position.x][position.y] != 0;
}

/**
 * @brief Calls visit(tile, screen) once for each tile that can touch the picture, back to front
 * @param first The first tile of the top row
 * @param offset Place of that tile's lower left corner in the picture
 * @param rows Number of rows of floor in the picture
 * @param columns Tiles in a row
 */
template <typename Visitor>
void VisitVisibleTiles(Point first, Displacement offset, int rows, int columns, Visitor &&visit)
{
	Bitset2d<MAXDUNX, MAXDUNY> visited;
	const auto visitOnce = [&](Point tile, Point screen) {
		if (visited.test(tile.x, tile.y))
			return;
		visited.set(tile.x, tile.y);
		visit(tile, screen);
	};

	Point tile = first;
	Point screen = Point {} + offset;
	// Keep evaluating until MicroTiles can't affect screen
	rows += MicroTileLen;

	for (int i = 0; i < rows; i++) {
		for (int j = 0; j < columns; j++) {
			if (InDungeonBounds(tile)) {
				if (tile.x + 1 < MAXDUNX && tile.y - 1 >= 0 && screen.x + TILE_WIDTH <= gnScreenWidth) {
					// Objects behind walls come first, so that sprites that are moving between tiles
					// do not poke through the walls as they exceed the tile bounds.
					if (IsWall(tile) && (IsWall(tile + Displacement { 1, 0 }) || (tile.x > 0 && IsWall(tile + Displacement { -1, 0 })))) { // Part of a wall aligned on the x-axis
						if (IsTileNotSolid(tile + Displacement { 1, -1 }) && IsTileNotSolid(tile + Displacement { 0, -1 })) {              // Has walkable area behind it
							visitOnce(tile + Direction::East, { screen.x + TILE_WIDTH, screen.y });
						}
					}
				}
				visitOnce(tile, screen);
			}
			tile += Direction::East;
			screen.x += TILE_WIDTH;
		}
		// Return to start of row
		tile += Displacement(Direction::West) * columns;
		screen.x -= columns * TILE_WIDTH;

		// Jump to next row
		screen.y += TILE_HEIGHT / 2;
		if ((i & 1) != 0) {
			tile.x++;
			columns--;
			screen.x += TILE_WIDTH / 2;
		} else {
			tile.y++;
			columns++;
			screen.x -= TILE_WIDTH / 2;
		}
	}
}

} // namespace devilution
