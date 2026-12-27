extends Node3D

## Everything a fight can bring on, drawn for a few frames under the Loading screen (plan item 88). A video card works
## out how to draw a thing when it is drawn for the first time. Without this that was the first firebolt, the first dead
## monster and the first item on the floor: 60 to 140 ms each on the PC, and longer on a phone.

const MissileFx = preload("res://scripts/remake/fx/missile_fx.gd")
const FxHost = preload("res://scripts/remake/fx/fx_host.gd")
const ItemHost = preload("res://scripts/remake/items/item_host.gd")
const ItemModels = preload("res://scripts/remake/items/item_models.gd")
const GoldPile = preload("res://scripts/remake/items/gold_pile.gd")
const Figure = preload("res://scripts/remake/monster/monster_figure.gd")

## Frames on the stage: the cards of some phones draw up to three behind.
const FRAMES := 4
const SPREAD := 2.0


func _init(at: Vector3) -> void:
	name = "Rehearsal"
	position = at
	var lamps := 0
	for i in MissileFx.SUPPORTED.size():
		var fx := MissileFx.new(MissileFx.SUPPORTED[i])
		add_child(fx)
		var turn := TAU * float(i) / float(MissileFx.SUPPORTED.size())
		fx.drive(0.016, {"world": Vector3(cos(turn), 0.0, sin(turn)) * SPREAD, "heading": turn, "anim_frame": 1})
		if fx.light != null:
			fx.light.visible = lamps < FxHost.MAX_FX_LIGHTS
			lamps += int(fx.light.visible)
	add_child(Figure.blood_pool(Figure.RED, 0))
	var item := ItemModels.any_ready()     # any one will do, they share their material
	for curs: int in [GoldPile.CURS_SMALL] + ([item] if item >= 0 else []):
		var piece := ItemHost.piece(Vector3i(curs, 0, 0))
		piece.position = Vector3.ZERO
		add_child(piece)
