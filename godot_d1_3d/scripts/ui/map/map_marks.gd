extends RefCounted

## What else the map shows on the way to Diablo (plan item 153): the levers of his level, the closed gate above it, Lazarus's
## staff, a red portal; and the checkpoint of each level (item 155). Each has its sign on the same plate as the stairs, and its name where the stairs have theirs.

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

## D1MapMarkKind in render_bridge.hpp.
enum Kind {LEVER, PULLED_LEVER, CLOSED_GATE, STAFF, RED_PORTAL, CHECKPOINT, SLEEPING_CHECKPOINT}

const DARK := Color(0.03, 0.022, 0.018)
const PLATE := Color(0.20, 0.13, 0.07)
const RED := Color(1.0, 0.26, 0.16)
const BLUE := Color(0.40, 0.72, 1.0)
const DONE := Color(0.55, 0.50, 0.42)      # nothing more to do there
const WORDS := {Kind.LEVER: "Lever", Kind.CLOSED_GATE: "To Diablo: closed", Kind.STAFF: "Staff of Lazarus", Kind.RED_PORTAL: "Red Portal",
	Kind.CHECKPOINT: "Checkpoint", Kind.SLEEPING_CHECKPOINT: "Checkpoint"}


static func of(kind: int) -> String:
	return GameLanguage.say(WORDS[kind]) if kind in WORDS else ""


static func colour(kind: int) -> Color:
	match kind:
		Kind.PULLED_LEVER, Kind.SLEEPING_CHECKPOINT: return DONE
		Kind.CHECKPOINT: return BLUE
		Kind.CLOSED_GATE, Kind.RED_PORTAL: return RED
	return UiTheme.GOLD_ACTIVE


## `r`: the plate's radius in px.
static func draw(on: CanvasItem, kind: int, at: Vector2, r: float) -> void:
	var ink := colour(kind)
	var thin := maxf(r * 0.17, 1.3)
	on.draw_circle(at, r + 1.5, Color(DARK, 0.9), true, -1.0, true)
	on.draw_circle(at, r, PLATE, true, -1.0, true)
	on.draw_arc(at, r, 0.0, TAU, 32, ink, thin * 0.9, true)
	match kind:
		Kind.LEVER: _lever(on, at, r, ink, thin, -1.0)
		Kind.PULLED_LEVER: _lever(on, at, r, ink, thin, 1.0)
		Kind.CLOSED_GATE: _star(on, at, r * 0.78, ink, thin * 0.75)
		Kind.STAFF:
			on.draw_line(at + Vector2(0, r * 0.62), at + Vector2(0, -r * 0.2), ink, thin, true)
			on.draw_circle(at + Vector2(0, -r * 0.38), r * 0.26, ink, true, -1.0, true)
		Kind.RED_PORTAL:
			var ring := PackedVector2Array()
			for i in 25:
				ring.append(at + Vector2(cos(TAU * i / 24.0) * r * 0.36, sin(TAU * i / 24.0) * r * 0.64))
			on.draw_colored_polygon(ring.slice(0, 24), Color(ink, 0.45))
			on.draw_polyline(ring, ink, thin, true)
		Kind.CHECKPOINT, Kind.SLEEPING_CHECKPOINT:      # the star of its stone
			var star := PackedVector2Array()
			for i in 8:
				star.append(at + Vector2.UP.rotated(TAU * i / 8.0) * r * (0.24 if i % 2 else 0.74))
			on.draw_colored_polygon(star, ink)


## As in the level: the arm leans to the left until it is pulled.
static func _lever(on: CanvasItem, at: Vector2, r: float, ink: Color, thin: float, side: float) -> void:
	var foot := at + Vector2(0, r * 0.42)
	var knob := at + Vector2(side * r * 0.40, -r * 0.42)
	on.draw_line(foot + Vector2(-r * 0.45, 0), foot + Vector2(r * 0.45, 0), ink, thin * 1.2, true)
	on.draw_line(foot, knob, ink, thin, true)
	on.draw_circle(knob, r * 0.17, ink, true, -1.0, true)


static func _star(on: CanvasItem, at: Vector2, r: float, ink: Color, thin: float) -> void:
	var points := PackedVector2Array()
	for i in 6:
		points.append(at + Vector2.UP.rotated(TAU * i * 2.0 / 5.0) * r)
	on.draw_polyline(points, ink, thin, true)
