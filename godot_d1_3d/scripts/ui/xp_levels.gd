class_name XpLevels
extends RefCounted
## Per-level experience thresholds, copied from the engine's ExpLvlsTbl
## (DevilutionX/Source/playerdat.cpp). The bottom XP bar shows progress within
## the current level: (xp - floor) / (next - floor), where floor is the XP at
## which this level started. Owner, 2027-01-02: not lifetime totals.

const LEVELS: Array[int] = [
	0, 2000, 4620, 8040, 12489, 18258, 25712, 35309, 47622, 63364,
	83419, 108879, 141086, 181683, 231075, 313656, 424067, 571190, 766569, 1025154,
	1366227, 1814568, 2401895, 3168651, 4166200, 5459523, 7130496, 9281874, 12042092, 15571031,
	20066900, 25774405, 32994399, 42095202, 53525811, 67831218, 85670061, 107834823, 135274799, 169122009,
	210720231, 261657253, 323800420, 399335440, 490808349, 601170414, 733825617, 892680222, 1082908612, 1310707109,
]


## XP owned when this level started (ExpLvlsTbl[level - 1] in the engine).
static func floor_of(level: int) -> int:
	return LEVELS[clampi(level - 1, 0, LEVELS.size() - 1)]


## Bar fill within the current level. Full at max level, empty without a goal.
static func ratio(level: int, xp: int, next_xp: int) -> float:
	if next_xp <= 0:
		return 0.0
	var span := next_xp - floor_of(level)
	if span <= 0:
		return 1.0 if xp >= next_xp else 0.0
	return clampf(float(xp - floor_of(level)) / float(span), 0.0, 1.0)


## Numbers shown beside the bar: within-level pair, raw totals when degenerate.
static func shown_span(level: int, xp: int, next_xp: int) -> Vector2i:
	var floor := floor_of(level)
	if next_xp <= 0 or next_xp - floor <= 0:
		return Vector2i(xp, next_xp)
	return Vector2i(maxi(xp - floor, 0), next_xp - floor)
