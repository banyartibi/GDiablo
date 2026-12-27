#include "hwcursor.hpp"

#include "DiabloUI/diabloui.h"

#include "cursor.h"
#include "engine/size.hpp"
#include "player.h"

namespace devilution {

bool HardwareCursorVisible = true;

namespace {

CursorInfo CurrentCursorInfo;

bool IsCursorSizeAllowed(Size size)
{
	if (*sgOptions.Graphics.hardwareCursorMaxSize <= 0)
		return true;
	return size.width <= *sgOptions.Graphics.hardwareCursorMaxSize
	    && size.height <= *sgOptions.Graphics.hardwareCursorMaxSize;
}

bool IsGameCursorAllowed(int pcurs)
{
	const bool isItem = !MyPlayer->HoldItem.isEmpty();
	if (isItem && !*sgOptions.Graphics.hardwareCursorForItems)
		return false;

	const int outlineWidth = isItem ? 1 : 0;

	auto size = GetInvItemSize(pcurs);
	size.width += 2 * outlineWidth;
	size.height += 2 * outlineWidth;

	return IsCursorSizeAllowed(size);
}

} // namespace

CursorInfo &GetCurrentCursorInfo()
{
	return CurrentCursorInfo;
}

void SetHardwareCursor(CursorInfo cursorInfo)
{
	CurrentCursorInfo = cursorInfo;
	CurrentCursorInfo.setNeedsReinitialization(false);
	switch (cursorInfo.type()) {
	case CursorType::Game:
		CurrentCursorInfo.SetEnabled(IsGameCursorAllowed(cursorInfo.id()));
		break;
	case CursorType::UserInterface:
		// ArtCursor is null while loading the game on the progress screen,
		// called via palette fade from ShowProgress.
		CurrentCursorInfo.SetEnabled(
		    ArtCursor && IsCursorSizeAllowed(Size { (*ArtCursor)[0].width(), (*ArtCursor)[0].height() }));
		break;
	case CursorType::Unknown:
		CurrentCursorInfo.SetEnabled(false);
		break;
	}
	if (!CurrentCursorInfo.Enabled())
		SetHardwareCursorVisible(false);
}

} // namespace devilution
