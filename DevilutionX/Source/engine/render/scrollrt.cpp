/**
 * @file scrollrt.cpp
 *
 * Implementation of functionality for rendering the dungeons, monsters and calling other render routines.
 */
#include "engine/render/scrollrt.h"

#include <cstdint>

#include "DiabloUI/ui_flags.hpp"
#include "automap.h"
#include "control.h"
#include "controls/plrctrls.h"
#include "cursor.h"
#include "dead.h"
#include "doom.h"
#include "engine/backbuffer_state.hpp"
#include "engine/dx.h"
#include "engine/frame_update.hpp"
#include "engine/render_bridge.hpp"
#include "engine/render/dun_render.hpp"
#include "engine/render/primitive_render.hpp"
#include "engine/render/text_render.hpp"
#include "engine/trn.hpp"
#include "error.h"
#include "gmenu.h"
#include "host/image.hpp"
#include "host/keys.hpp"
#include "hwcursor.hpp"
#include "init.h"
#include "inv.h"
#include "lighting.h"
#include "missiles.h"
#include "options.h"
#include "plrmsg.h"
#include "qol/floatingnumbers.h"
#include "qol/stash.h"
#include "stores.h"
#include "towners.h"
#include "utils/display.h"
#include "utils/endian_read.hpp"
#include "utils/log.hpp"
#include "utils/str_cat.hpp"


#ifdef _DEBUG
#endif

#ifdef DUN_RENDER_STATS
#endif

namespace devilution {

bool AutoMapShowItems;


ZoomMode CurrentZoomMode = ZoomMode::Zoomed_2x;

void CycleZoomMode()
{
	if (CurrentZoomMode == ZoomMode::Normal)
		CurrentZoomMode = ZoomMode::Balanced_1_5x;
	else if (CurrentZoomMode == ZoomMode::Balanced_1_5x)
		CurrentZoomMode = ZoomMode::Zoomed_2x;
	else if (CurrentZoomMode == ZoomMode::Zoomed_2x)
		CurrentZoomMode = ZoomMode::UltraClose_2_5x;
	else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x)
		CurrentZoomMode = ZoomMode::MacroClose_3x;
	else
		CurrentZoomMode = ZoomMode::Normal;
	sgOptions.Graphics.zoom.SetValue(CurrentZoomMode != ZoomMode::Normal);
	CalcViewportGeometry();
}

void ZoomInMode()
{
	if (CurrentZoomMode == ZoomMode::Normal) {
		CurrentZoomMode = ZoomMode::Balanced_1_5x;
	} else if (CurrentZoomMode == ZoomMode::Balanced_1_5x) {
		CurrentZoomMode = ZoomMode::Zoomed_2x;
	} else if (CurrentZoomMode == ZoomMode::Zoomed_2x) {
		CurrentZoomMode = ZoomMode::UltraClose_2_5x;
	} else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) {
		CurrentZoomMode = ZoomMode::MacroClose_3x;
	}
	sgOptions.Graphics.zoom.SetValue(CurrentZoomMode != ZoomMode::Normal);
	CalcViewportGeometry();
}

void ZoomOutMode()
{
	if (CurrentZoomMode == ZoomMode::MacroClose_3x) {
		CurrentZoomMode = ZoomMode::UltraClose_2_5x;
	} else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) {
		CurrentZoomMode = ZoomMode::Zoomed_2x;
	} else if (CurrentZoomMode == ZoomMode::Zoomed_2x) {
		CurrentZoomMode = ZoomMode::Balanced_1_5x;
	} else if (CurrentZoomMode == ZoomMode::Balanced_1_5x) {
		CurrentZoomMode = ZoomMode::Normal;
	}
	sgOptions.Graphics.zoom.SetValue(CurrentZoomMode != ZoomMode::Normal);
	CalcViewportGeometry();
}

namespace {

Displacement tileOffset;
Displacement tileShift;
int tileColums;
int tileRows;

/**
 * @brief Update part of the screen from the back buffer
 * @param x Back buffer coordinate
 * @param y Back buffer coordinate
 * @param w Back buffer coordinate
 * @param h Back buffer coordinate
 */
void DoBlitScreen(int x, int y, int w, int h)
{
#ifdef DEBUG_DO_BLIT_SCREEN
	const Surface &out = GlobalBackBuffer();
	const uint8_t debugColor = PAL8_RED;
	DrawHorizontalLine(out, Point(x, y), w, debugColor);
	DrawHorizontalLine(out, Point(x, y + h - 1), w, debugColor);
	DrawVerticalLine(out, Point(x, y), h, debugColor);
	DrawVerticalLine(out, Point(x + w - 1, y), h, debugColor);
#endif
	host::Rect srcRect = MakeRect(x, y, w, h);
	host::Rect dstRect = MakeRect(x, y, w, h);
	BltFast(&srcRect, &dstRect);
}

} // namespace

VisibleTiles GetVisibleTiles(Point position)
{
	Displacement offset;
	// Adjust by player offset and tile grid alignment
	Player &myPlayer = *MyPlayer;
	offset = tileOffset;
	if (myPlayer.isWalking())
		offset += GetOffsetForWalking(myPlayer.AnimInfo, myPlayer._pdir, true);

	position += tileShift;

	// Draw areas moving in and out of the screen
	if (myPlayer.isWalking()) {
		switch (myPlayer._pdir) {
		case Direction::North:
		case Direction::NorthEast:
			offset.deltaY -= TILE_HEIGHT;
			position += Direction::North;
			break;
		case Direction::SouthWest:
		case Direction::West:
			offset.deltaX -= TILE_WIDTH;
			position += Direction::West;
			break;
		case Direction::NorthWest:
			offset.deltaX -= TILE_WIDTH / 2;
			offset.deltaY -= TILE_HEIGHT / 2;
			position += Direction::NorthWest;
		default:
			break;
		}
	}

	int columns = tileColums;
	int rows = tileRows;

	// Draw areas moving in and out of the screen
	if (MyPlayer->isWalking()) {
		switch (MyPlayer->_pdir) {
		case Direction::NoDirection:
			break;
		case Direction::North:
		case Direction::South:
			rows += 2;
			break;
		case Direction::NorthEast:
			columns++;
			rows += 2;
			break;
		case Direction::East:
		case Direction::West:
			columns++;
			break;
		case Direction::SouthEast:
		case Direction::SouthWest:
		case Direction::NorthWest:
			columns++;
			rows++;
			break;
		}
	}

	return { position, offset, rows, columns };
}

Displacement GetOffsetForWalking(const AnimationInfo &animationInfo, const Direction dir, bool cameraMode /*= false*/)
{
	// clang-format off
	//                                           South,        SouthWest,    West,         NorthWest,    North,        NorthEast,     East,         SouthEast,
	constexpr Displacement StartOffset[8]    = { {   0, -32 }, {  32, -16 }, {  64,   0 }, {   0,   0 }, {   0,   0 }, {  0,    0 },  { -64,   0 }, { -32, -16 } };
	constexpr Displacement MovingOffset[8]   = { {   0,  32 }, { -32,  16 }, { -64,   0 }, { -32, -16 }, {   0, -32 }, {  32, -16 },  {  64,   0 }, {  32,  16 } };
	// clang-format on

	uint8_t animationProgress = animationInfo.getAnimationProgress();
	Displacement offset = MovingOffset[static_cast<size_t>(dir)];
	offset *= animationProgress;
	offset /= AnimationInfo::baseValueFraction;

	if (cameraMode) {
		offset = -offset;
	} else {
		offset += StartOffset[static_cast<size_t>(dir)];
	}

	return offset;
}

void ShiftGrid(int *x, int *y, int horizontal, int vertical)
{
	*x += vertical + horizontal;
	*y += vertical - horizontal;
}

int RowsCoveredByPanel()
{
	auto &mainPanelSize = GetMainPanel().size;
	if (GetScreenWidth() <= mainPanelSize.width) {
		return 0;
	}

	int rows = mainPanelSize.height / TILE_HEIGHT;
	if (CurrentZoomMode == ZoomMode::Zoomed_2x) {
		rows /= 2;
	} else if (CurrentZoomMode == ZoomMode::Balanced_1_5x) {
		rows = (rows * 2 + 2) / 3;
	} else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) {
		rows = (rows * 2 + 4) / 5;
	} else if (CurrentZoomMode == ZoomMode::MacroClose_3x) {
		rows = (rows + 2) / 3;
	}

	return rows;
}

void CalcTileOffset(int *offsetX, int *offsetY)
{
	uint16_t screenWidth = GetScreenWidth();
	uint16_t viewportHeight = GetViewportHeight();

	int x;
	int y;

	if (CurrentZoomMode == ZoomMode::Normal) {
		x = screenWidth % TILE_WIDTH;
		y = viewportHeight % TILE_HEIGHT;
	} else if (CurrentZoomMode == ZoomMode::Balanced_1_5x) {
		x = ((screenWidth * 2) / 3) % TILE_WIDTH;
		y = ((viewportHeight * 2) / 3) % TILE_HEIGHT;
	} else if (CurrentZoomMode == ZoomMode::Zoomed_2x) {
		x = (screenWidth / 2) % TILE_WIDTH;
		y = (viewportHeight / 2) % TILE_HEIGHT;
	} else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) {
		x = ((screenWidth * 2) / 5) % TILE_WIDTH;
		y = ((viewportHeight * 2) / 5) % TILE_HEIGHT;
	} else {
		x = (screenWidth / 3) % TILE_WIDTH;
		y = (viewportHeight / 3) % TILE_HEIGHT;
	}

	if (x != 0)
		x = (TILE_WIDTH - x) / 2;
	if (y != 0)
		y = (TILE_HEIGHT - y) / 2;

	*offsetX = x;
	*offsetY = y;
}

void TilesInView(int *rcolumns, int *rrows)
{
	uint16_t screenWidth = GetScreenWidth();
	uint16_t viewportHeight = GetViewportHeight();

	int columns = screenWidth / TILE_WIDTH;
	if ((screenWidth % TILE_WIDTH) != 0) {
		columns++;
	}
	int rows = viewportHeight / TILE_HEIGHT;
	if ((viewportHeight % TILE_HEIGHT) != 0) {
		rows++;
	}

	if (CurrentZoomMode == ZoomMode::Zoomed_2x) {
		if ((columns & 1) != 0) {
			columns++;
		}
		columns /= 2;
		if ((rows & 1) != 0) {
			rows++;
		}
		rows /= 2;
	} else if (CurrentZoomMode == ZoomMode::Balanced_1_5x) {
		columns = (columns * 2 + 2) / 3;
		rows = (rows * 2 + 2) / 3;
	} else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) {
		columns = (columns * 2 + 4) / 5;
		rows = (rows * 2 + 4) / 5;
	} else if (CurrentZoomMode == ZoomMode::MacroClose_3x) {
		columns = (columns + 2) / 3;
		rows = (rows + 2) / 3;
	}

	*rcolumns = columns;
	*rrows = rows;
}

void CalcViewportGeometry()
{
	int divisor = 1;
	int multiplier = 1;
	if (CurrentZoomMode == ZoomMode::Zoomed_2x) {
		divisor = 2;
		multiplier = 1;
	} else if (CurrentZoomMode == ZoomMode::Balanced_1_5x) {
		divisor = 3;
		multiplier = 2;
	} else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) {
		divisor = 5;
		multiplier = 2;
	} else if (CurrentZoomMode == ZoomMode::MacroClose_3x) {
		divisor = 3;
		multiplier = 1;
	}

	const int screenWidth = (GetScreenWidth() * multiplier) / divisor;
	const int screenHeight = (GetScreenHeight() * multiplier) / divisor;
	const int panelHeight = (GetMainPanel().size.height * multiplier) / divisor;
	const int pixelsToPanel = screenHeight - panelHeight;
	Point playerPosition { screenWidth / 2, pixelsToPanel / 2 };

	if (CurrentZoomMode == ZoomMode::Zoomed_2x)
		playerPosition.y += TILE_HEIGHT / 4;
	else if (CurrentZoomMode == ZoomMode::Balanced_1_5x)
		playerPosition.y += TILE_HEIGHT / 6;
	else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x)
		playerPosition.y += (TILE_HEIGHT * 3) / 10;
	else if (CurrentZoomMode == ZoomMode::MacroClose_3x)
		playerPosition.y += TILE_HEIGHT / 3;

	const int tilesToTop = (playerPosition.y + TILE_HEIGHT - 1) / TILE_HEIGHT;
	const int tilesToLeft = (playerPosition.x + TILE_WIDTH - 1) / TILE_WIDTH;

	// Location of the center of the tile from which to start rendering, relative to the viewport origin
	Point startPosition = playerPosition - Displacement { tilesToLeft * TILE_WIDTH, tilesToTop * TILE_HEIGHT };

	// Position of the tile from which to start rendering in tile space,
	// relative to the tile the player character occupies
	tileShift = { 0, 0 };
	tileShift += Displacement(Direction::North) * tilesToTop;
	tileShift += Displacement(Direction::West) * tilesToLeft;

	// The rendering loop expects to start on a row with fewer columns
	if (tilesToLeft * TILE_WIDTH >= playerPosition.x) {
		startPosition += Displacement { TILE_WIDTH / 2, -TILE_HEIGHT / 2 };
		tileShift += Displacement(Direction::NorthEast);
	} else if (tilesToTop * TILE_HEIGHT < playerPosition.y) {
		// There is one row above the current row that needs to be rendered,
		// but we skip to the row above it because it has too many columns
		startPosition += Displacement { 0, -TILE_HEIGHT };
		tileShift += Displacement(Direction::North);
	}

	// Location of the bottom-left corner of the bounding box around the
	// tile from which to start rendering, relative to the viewport origin
	tileOffset = { startPosition.x - TILE_WIDTH / 2, startPosition.y + TILE_HEIGHT / 2 - 1 };

	// Compute the number of rows to be rendered as well as
	// the number of columns to be rendered in the first row.
	// Add ~30% overscan margin (+4 rows, +5 columns) so tall walls, archways, and diagonal
	// structures outside viewport borders are fully evaluated and rendered without vertical seams or movement pop-in.
	const int viewportHeight = (GetViewportHeight() * multiplier) / divisor;
	const Point renderStart = startPosition - Displacement { TILE_WIDTH / 2, TILE_HEIGHT / 2 };
	tileRows = (viewportHeight - renderStart.y + TILE_HEIGHT / 2 - 1) / (TILE_HEIGHT / 2) + 4;
	tileColums = (screenWidth - renderStart.x + TILE_WIDTH - 1) / TILE_WIDTH + 5;
}

extern host::PixelBuffer *PalSurface;

void ClearScreenBuffer()
{
	if (HeadlessMode)
		return;

	assert(PalSurface != nullptr);
	host::FillRect(*PalSurface, nullptr, 0);
}

#ifdef _DEBUG
void ScrollView()
{
	if (!MyPlayer->HoldItem.isEmpty())
		return;

	if (MousePosition.x < 20) {
		if (dmaxPosition.y - 1 <= ViewPosition.y || dminPosition.x >= ViewPosition.x) {
			if (dmaxPosition.y - 1 > ViewPosition.y) {
				ViewPosition.y++;
			}
			if (dminPosition.x < ViewPosition.x) {
				ViewPosition.x--;
			}
		} else {
			ViewPosition.y++;
			ViewPosition.x--;
		}
	}
	if (MousePosition.x > gnScreenWidth - 20) {
		if (dmaxPosition.x - 1 <= ViewPosition.x || dminPosition.y >= ViewPosition.y) {
			if (dmaxPosition.x - 1 > ViewPosition.x) {
				ViewPosition.x++;
			}
			if (dminPosition.y < ViewPosition.y) {
				ViewPosition.y--;
			}
		} else {
			ViewPosition.y--;
			ViewPosition.x++;
		}
	}
	if (MousePosition.y < 20) {
		if (dminPosition.y >= ViewPosition.y || dminPosition.x >= ViewPosition.x) {
			if (dminPosition.y < ViewPosition.y) {
				ViewPosition.y--;
			}
			if (dminPosition.x < ViewPosition.x) {
				ViewPosition.x--;
			}
		} else {
			ViewPosition.x--;
			ViewPosition.y--;
		}
	}
	if (MousePosition.y > gnScreenHeight - 20) {
		if (dmaxPosition.y - 1 <= ViewPosition.y || dmaxPosition.x - 1 <= ViewPosition.x) {
			if (dmaxPosition.y - 1 > ViewPosition.y) {
				ViewPosition.y++;
			}
			if (dmaxPosition.x - 1 > ViewPosition.x) {
				ViewPosition.x++;
			}
		} else {
			ViewPosition.x++;
			ViewPosition.y++;
		}
	}
}
#endif

void scrollrt_draw_game_screen()
{
	if (HeadlessMode)
		return;

	int hgt = 0;

	if (IsRedrawEverything()) {
		RedrawComplete();
		hgt = gnScreenHeight;
	}

	if (gbActive && hgt > 0)
		DoBlitScreen(0, 0, gnScreenWidth, hgt);

	RenderPresent();
}

Point TileToScreenCoords(Point tilePosition, Displacement subTileOffset)
{
	if (MyPlayer == nullptr || gnScreenWidth <= 0 || gnScreenHeight <= 0)
		return Point { 0, 0 };

	const VisibleTiles tiles = GetVisibleTiles(ViewPosition);

	Displacement worldOffset = tiles.first - tilePosition;
	worldOffset = worldOffset.worldToScreen() + tiles.offset + Displacement { TILE_WIDTH / 2, -TILE_HEIGHT / 2 } + subTileOffset;

	if (CurrentZoomMode == ZoomMode::Zoomed_2x) {
		worldOffset *= 2;
	} else if (CurrentZoomMode == ZoomMode::Balanced_1_5x) {
		worldOffset.deltaX = (worldOffset.deltaX * 3) / 2;
		worldOffset.deltaY = (worldOffset.deltaY * 3) / 2;
	} else if (CurrentZoomMode == ZoomMode::UltraClose_2_5x) {
		worldOffset.deltaX = (worldOffset.deltaX * 5) / 2;
		worldOffset.deltaY = (worldOffset.deltaY * 5) / 2;
	} else if (CurrentZoomMode == ZoomMode::MacroClose_3x) {
		worldOffset *= 3;
	}

	return Point { worldOffset.deltaX, worldOffset.deltaY };
}

} // namespace devilution
