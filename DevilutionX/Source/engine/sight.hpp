/**
 * @file engine/sight.hpp
 *
 * How far the hero sees and lights (plan item 118): what his items make of it, and what the view adds when it is zoomed far out, so
 * that the wider picture is not black at its edges.
 */
#pragma once

#include <algorithm>

namespace devilution {

struct Player;

/** Without items and without zoom. */
constexpr int PlainSight = 10;

/** The two add up, within what the engine's light tables have. */
constexpr int SightRadius(int worn, int zoomAdds)
{
	return std::clamp(worn + zoomAdds, 2, 15);
}

/** What the view's zoom adds for the player's own hero, 0 to 5. Engine thread only. */
void SetZoomSight(int zoomAdds);
/** How far this hero sees and lights now. */
int SightOf(const Player &player);
/** To be called when _pLightRad has changed: his light and his vision on the level follow. */
void ShowSight(const Player &player);

} // namespace devilution
