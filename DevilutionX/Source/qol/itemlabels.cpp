#include "itemlabels.h"

#include "cursor.h"
#include "diablo.h"
#include "gmenu.h"
#include "items.h"
#include "objects.h"
#include "options.h"
#include "player.h"
#include "stores.h"

namespace devilution {

namespace {

bool highlightKeyPressed = false;
bool isLabelHighlighted = false;
int labelUnderMouse = -1;

} // namespace

void ToggleItemLabelHighlight()
{
	sgOptions.Gameplay.showItemLabels.SetValue(!*sgOptions.Gameplay.showItemLabels);
}

void HighlightKeyPressed(bool pressed)
{
	highlightKeyPressed = pressed;
}

bool IsItemLabelHighlighted()
{
	return isLabelHighlighted;
}

void ResetItemlabelHighlighted()
{
	isLabelHighlighted = false;
	labelUnderMouse = -1;
}

bool IsHighlightingLabelsEnabled()
{
	return stextflag == TalkID::None && highlightKeyPressed != *sgOptions.Gameplay.showItemLabels;
}

void SetItemLabelUnderMouse(int itemId)
{
	labelUnderMouse = itemId;
	TakeItemOfLabel();
}

void TakeItemOfLabel()
{
	isLabelHighlighted = false;
	if (labelUnderMouse < 0 || labelUnderMouse >= MAXITEMS || !IsHighlightingLabelsEnabled())
		return;
	const Item &item = Items[labelUnderMouse];
	if (!InDungeonBounds(item.position) || dItem[item.position.x][item.position.y] != labelUnderMouse + 1)
		return; // taken since
	if (gmenu_is_active() || PauseMode != 0 || MyPlayerIsDead || LastMouseButtonAction != MouseActionType::None)
		return;
	isLabelHighlighted = true;
	cursPosition = item.position;
	pcursitem = labelUnderMouse;
	pcursmonst = -1;
	pcursplr = -1;
	ObjectUnderCursor = nullptr;
}

} // namespace devilution
