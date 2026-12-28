extends RefCounted

## Written by tools/hud/hud.cpp (`hud places`), as its pictures are: where everything stands on the PC's bar, in pixels at
## 2560x1440. x goes from the bar's middle, y from the screen's lower edge upwards; a Rect2 here has its corner at the upper left.

const TOP := 156
const ORB := Vector2(655, 113)
const GLASS := 84.0
const PICTURE := Rect2(-820, -310, 1640, 310)
const KEY_Y := 17
const PLACES := {
	&"quick_1": Rect2(-492.5, -111, 78, 78),
	&"quick_2": Rect2(-403.5, -111, 78, 78),
	&"quick_3": Rect2(-314.5, -111, 78, 78),
	&"quick_4": Rect2(-225.5, -111, 78, 78),
	&"attack": Rect2(-123.5, -111, 78, 78),
	&"right": Rect2(-34.5, -111, 78, 78),
	&"potion_life": Rect2(67.5, -111, 62, 78),
	&"potion_mana": Rect2(140.5, -111, 62, 78),
	&"potion_rejuv": Rect2(213.5, -111, 62, 78),
	&"town_portal": Rect2(286.5, -111, 62, 78),
	&"character": Rect2(372.5, -111, 34, 34),
	&"inventory": Rect2(415.5, -111, 34, 34),
	&"spellbook": Rect2(458.5, -111, 34, 34),
	&"quests": Rect2(372.5, -67, 34, 34),
	&"automap": Rect2(415.5, -67, 34, 34),
	&"menu": Rect2(458.5, -67, 34, 34),
	&"xp": Rect2(-481, -139, 962, 10),
	&"level": Rect2(-79, -144, 158, 20),
}
