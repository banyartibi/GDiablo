extends RefCounted

# Plan items 71 and 100: which picture the loading screen shows. Pure logic (test_remake_loading_screen.gd). The engine
# says at the start of every load where it is heading (get_loading_level(): dungeon type and quest level); until
# 2026-12-24 this guessed it from the stairs by the hero, and a game being started had no picture.
#
# Only the Definitive look shows the pictures (owner's decision, 2026-12-15); Legacy keeps the black "Loading..." screen.
# They are made by scripts/render_remake_loading_screens.sh.

const DIR := "res://assets/remake/loading/"
const THEMES: Array[String] = ["town", "cathedral", "catacombs", "caves", "hell", "hive", "crypt"]   # by dungeon type (gendung.h)
const FALLBACK := "cathedral"
const SKELETON_KINGS_LAIR := 1   # SL_SKELKING: the one quest level with a master of its own

## to: get_loading_level(). "" for the plain black screen: Legacy, no load, or a saved game that has not told yet.
static func image_path(definitive: bool, to: Vector2i) -> String:
	if not definitive or to.x < 0:
		return ""
	if to.y == SKELETON_KINGS_LAIR:
		return DIR + "skeleton_king.png"
	return DIR + (THEMES[to.x] if to.x < THEMES.size() else FALLBACK) + ".png"
