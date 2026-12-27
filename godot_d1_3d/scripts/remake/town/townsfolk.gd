class_name RemakeTownsfolk
extends "res://scripts/remake/figures/figure_body.gd"

# One of Tristram's people or cows: a baked figure (assets/figures/town_<name>.res, sculpted in tools/figures/town.py after
# the original's sprite) with its idle movement. Positions, facing and talking stay the engine's (Rule #8).

const Animator = preload("res://scripts/remake/character/remake_animator.gd")
const Store = preload("res://scripts/remake/figures/figure_store.gd")

const FIGURE_OF := {"slain": "wounded"}        # one body, another table
const ANYBODY := "lester"                       # a townsman without a figure of his own
# A cow stands on four cells and the engine names the southern one (towners.cpp InitCows): its middle is half a cell back.
const COW_OFFSET := Vector3(-0.5, 0.0, -0.5)

var npc_key := ""
var label_height := 2.0         # the name's height over the feet; low over somebody lying down
var _table := {}
var _length := 4.0
var _turn := 0.0
var _offset := Vector3.ZERO


static func figure_id(key: String) -> String:
	var id := "town_" + str(FIGURE_OF.get(key, key))
	return id if Store.has(id) else "town_" + ANYBODY


func _init(key: String = "") -> void:
	var id := figure_id(key)
	npc_key = key
	super(Store.data(id), Store.material(id, "town"))
	name = "RemakeTownsfolk_" + (key if key != "" else ANYBODY)
	_table = data.table("SLAIN" if key == "slain" else "STAND")
	_length = float(_table.get("length_key", _length))
	_turn = deg_to_rad(float(data.meta.get("turn", 0.0)))
	label_height = float(data.meta.get("label", label_height))
	if key == "cow":
		_offset = COW_OFFSET
	idle(0.0)


func idle(t: float) -> void:
	apply_pose(Animator.sample(_table, fposmod(t / _length, 1.0)))


func place(world_pos: Vector3, dir: int) -> void:
	set_facing(Animator.dir_to_angle(dir) + _turn)
	position = world_pos + _offset
