extends "res://scripts/remake/cathedral_style_frame.gd"

# Monster style frame for the owner's look review (plan 2026-12-13-remake-cathedral-monsters-spells.md, Task 3): the
# Cathedral style-frame room with one figure of every Cathedral monster family in a characteristic pose, a Firebolt
# and a Lightning in flight, and the hero. MONSTER_SHOT picks the shot (capture_monster_style_frame.gd):
#   lineup   every family, the room lit round its centre
#   closeup  the front row close (zombie, the Fallen, the skeleton)
#   crowd30  30 animated figures of mixed families round the hero, for the frame-time measurement

const Figure = preload("res://scripts/remake/monster/monster_figure.gd")
const MissileFx = preload("res://scripts/remake/fx/missile_fx.gd")

# [engine monster type, patch cell x, y, engine action, anim_frame, fade, (engine dir, default 0)]
const LINEUP := [
	[0, 2.6, 2.6, "STAND", 1, 1.0],          # Zombie, reaching
	[4, 4.3, 2.6, "ATTACK", 6, 1.0],         # Fallen One, spear drawn back
	[12, 6.0, 2.6, "STAND", 1, 1.0],         # Fallen One, scimitar and buckler
	[8, 7.7, 2.6, "ATTACK", 6, 1.0],         # Skeleton, axe raised
	[20, 7.9, 6.6, "RANGED", 10, 1.0],       # Skeleton archer, drawing
	[24, 4.3, 4.5, "STAND", 1, 1.0],         # Skeleton Captain
	[16, 6.0, 4.6, "ATTACK", 5, 1.0],        # Scavenger, lunging
	[38, 7.7, 4.5, "STAND", 1, 1.0],         # Fiend, hovering
	[34, 2.6, 6.5, "ATTACK", 6, 1.0],        # Flesh Clan, mace raised
	[42, 4.3, 6.5, "STAND", 1, 1.0],         # Flesh Clan archer
	[29, 6.0, 6.5, "STAND", 1, 0.55],        # Hidden, half faded
	[51, 3.3, 8.6, "ATTACK", 6, 1.0],        # The Butcher, cleaver raised
	[50, 6.6, 8.6, "STAND", 1, 1.0],         # Skeleton King
]
# Plan item 10, the Catacombs band (MONSTER_BAND=catacombs): its new families, a variant or two, and the Cathedral
# families that live on in levels 5-8 in their deeper colours; Acid and a Magma Ball in flight.
const LINEUP_CATACOMBS := [
	[52, 2.6, 2.6, "STAND", 1, 1.0],         # Overlord
	[54, 4.3, 2.6, "ATTACK", 8, 1.0],        # Toad Demon, punching
	[60, 6.0, 2.6, "STAND", 1, 1.0],         # Magma Demon
	[61, 7.7, 2.6, "ATTACK", 4, 1.0],        # Blood Stone
	[46, 4.3, 4.6, "ATTACK", 7, 1.0, 2],     # Acid Beast, lunging, side on
	[41, 6.2, 4.7, "STAND", 1, 1.0],         # Familiar
	[81, 7.9, 4.5, "WALK", 5, 1.0, 1],       # Winged-Demon, flying low
	[105, 2.6, 6.5, "STAND", 1, 1.0],        # Counselor (Zhar the Mad on level 8)
	[82, 4.3, 6.5, "ATTACK", 0, 1.0, 0, 7],   # Gargoyle, asleep as stone
	[30, 6.0, 6.5, "STAND", 1, 0.55],        # Stalker, half faded
	[36, 7.7, 6.6, "ATTACK", 6, 1.0],        # Fire Clan, mace raised
	[64, 3.3, 8.6, "STAND", 1, 1.0, 1],      # Horned Demon, the minotaur
	[65, 6.6, 8.6, "WALK", 3, 1.0, 6],       # Mud Runner, charging
]
# Plan item 10, the Caves band (MONSTER_BAND=caves): its new families, a variant each, and Catacombs families that live
# on in levels 9-12; a Lightning and a Blood Star in flight. An 8th field is the engine's MonsterMode (12: the special
# cast, 7 on frame 0: a Gargoyle asleep).
const LINEUP_CAVES := [
	[77, 2.6, 2.6, "STAND", 1, 1.0, 1],           # Storm Rider
	[76, 4.3, 2.6, "RANGED", 7, 1.0, 7, 12],      # Red Storm, casting
	[85, 6.3, 2.9, "STAND", 1, 1.0],              # Slayer
	[88, 8.3, 3.0, "ATTACK", 5, 1.0],             # Balrog
	[89, 2.6, 4.7, "STAND", 1, 1.0, 1],           # Cave Viper
	[90, 4.4, 4.7, "ATTACK", 7, 1.0],             # Fire Drake
	[93, 6.3, 4.9, "STAND", 1, 1.0],              # Black Knight
	[96, 8.0, 4.9, "ATTACK", 6, 1.0],             # Blood Knight
	[101, 2.6, 6.7, "STAND", 1, 1.0],             # Succubus
	[102, 4.4, 6.7, "RANGED", 10, 1.0, 7],        # Snow Witch, casting
	[48, 6.2, 6.7, "ATTACK", 7, 1.0, 2],          # Pit Beast
	[55, 8.0, 6.8, "STAND", 1, 1.0],              # Flayed One
	[84, 3.3, 8.7, "WALK", 5, 1.0, 1],            # Death Wing
	[67, 6.6, 8.7, "STAND", 1, 1.0, 1],           # Obsidian Lord
]
# Plan item 10, the Hell band (MONSTER_BAND=hell): Diablo at the back, the quest uniques by name (a 9th field), and
# the Caves and Catacombs families in their deepest colours.
const LINEUP_HELL := [
	[110, 5.3, 3.3, "STAND", 1, 1.0],                                      # Diablo
	[95, 2.6, 2.7, "STAND", 1, 1.0, 0, -1, "Warlord of Blood"],
	[96, 7.9, 2.7, "STAND", 1, 1.0, 0, -1, "Lachdanan"],
	[108, 2.6, 5.0, "STAND", 1, 1.0, 0, -1, "Arch-Bishop Lazarus"],
	[103, 4.3, 5.2, "RANGED", 10, 1.0, 7, -1, "Red Vex"],
	[103, 6.2, 5.2, "STAND", 1, 1.0, 0, -1, "Black Jade"],
	[79, 8.0, 5.2, "STAND", 1, 1.0, 1],                                    # Maelstrom
	[94, 2.6, 7.0, "ATTACK", 6, 1.0],                                      # Doom Guard
	[104, 4.4, 7.0, "STAND", 1, 1.0],                                      # Soul Burner
	[92, 6.2, 7.0, "STAND", 1, 1.0, 1],                                    # Azure Drake
	[88, 8.2, 7.4, "ATTACK", 4, 1.0],                                      # Balrog
	[107, 3.3, 8.8, "STAND", 1, 1.0],                                      # Cabalist
	[86, 6.6, 8.8, "STAND", 1, 1.0],                                       # Guardian
]
# Plan item 10, the Hive (MONSTER_BAND=hive): Hellfire levels 17-20, the Defiler at the back.
const LINEUP_HIVE := [
	[124, 5.2, 3.0, "STAND", 1, 1.0, 1],                                   # the Defiler
	[112, 2.6, 2.8, "STAND", 1, 1.0, 0],                                   # Hellboar
	[121, 7.9, 2.8, "STAND", 1, 1.0, 7],                                   # Lashworm
	[115, 3.4, 5.2, "WALK", 4, 1.0, 1],                                    # Arachnon
	[120, 5.2, 5.6, "STAND", 1, 1.0, 2],                                   # Spider Lord
	[114, 6.6, 5.0, "STAND", 1, 1.0, 1],                                   # Psychorb
	[119, 8.2, 5.4, "STAND", 1, 1.0, 7],                                   # Necromorb
	[113, 2.8, 7.2, "WALK", 3, 1.0, 1],                                    # Stinger
	[118, 4.4, 7.6, "ATTACK", 6, 1.0, 2],                                  # Venomtail
	[116, 6.2, 7.2, "STAND", 1, 1.0, 1],                                   # Felltwin
	[122, 7.9, 7.4, "RANGED", 8, 1.0, 7],                                  # Torchant spitting fire
	[97, 3.6, 9.0, "WALK", 3, 1.0, 1],                                     # The Shredded
	[117, 6.4, 9.0, "STAND", 1, 1.0, 1],                                   # Hork Spawn
	[123, 5.0, 9.4, "STAND", 1, 1.0, 1],                                   # the Hork Demon (plan item 66)
]
# Plan item 10, the Crypt (MONSTER_BAND=crypt): Hellfire levels 21-24, Na-Krul at the back.
const LINEUP_CRYPT := [
	[137, 5.2, 2.8, "STAND", 1, 1.0, 1],                                   # Na-Krul
	[136, 3.6, 3.8, "STAND", 1, 1.0, 1],                                   # Reaper
	[33, 7.8, 3.0, "STAND", 1, 1.0, 7],                                    # Satyr Lord
	[134, 2.6, 5.2, "STAND", 1, 1.0, 1],                                   # Biclops
	[130, 4.4, 5.2, "WALK", 4, 1.0, 1],                                    # Crypt Demon
	[133, 6.2, 5.2, "RANGED", 6, 1.0, 1],                                  # Arch Lich casting
	[129, 8.0, 5.2, "STAND", 1, 1.0, 7],                                   # Lich
	[135, 2.8, 7.2, "STAND", 1, 1.0, 1],                                   # Flesh Thing
	[132, 4.6, 7.2, "STAND", 1, 1.0, 1],                                   # Bone Demon
	[128, 6.4, 7.2, "WALK", 3, 1.0, 2],                                    # Skullwing
	[80, 8.0, 7.4, "STAND", 1, 1.0, 7],                                    # Devil Kin Brute
	[125, 3.0, 9.0, "STAND", 1, 1.0, 1],                                   # Gravedigger
	[126, 4.8, 9.2, "WALK", 3, 1.0, 1],                                    # Tomb Rat
	[127, 6.4, 9.0, "STAND", 1, 1.0, 1],                                   # Firebat
	[131, 8.0, 9.0, "STAND", 1, 1.0, 7],                                   # Hellbat
]
# Plan item 11, the rest of the engine's missile graphics (MONSTER_BAND=spells, 2026-12-15): every effect the Remake
# had no 3D for, in a grid in the Crypt room: (graphic, cell x, cell y, heading, seconds into the effect).
const LINEUP_SPELLS := [
	[123, 4.2, 3.4, "STAND", 1, 1.0, 1],                                   # the Hork Demon (it throws the Hork Spawn)
	[133, 7.6, 2.8, "RANGED", 6, 1.0, 1],                                  # an Arch Lich casting
]
const FX_SPELLS := [
	[MissileFx.GFX_ORANGE_FLARE, 3.0, 4.4, -PI * 0.5, 0.2], [MissileFx.GFX_BLUE_FLARE, 4.6, 4.4, -PI * 0.5, 0.2],
	[MissileFx.GFX_RED_FLARE, 6.2, 4.4, -PI * 0.5, 0.2], [MissileFx.GFX_YELLOW_FLARE, 7.8, 4.4, -PI * 0.5, 0.2],
	[MissileFx.GFX_BLUE_FLARE_2, 3.0, 6.0, -PI * 0.5, 0.2], [MissileFx.GFX_RUNE, 4.6, 6.0, 0.0, 0.3],
	[MissileFx.GFX_REFLECT, 6.2, 6.0, 0.0, 0.3], [MissileFx.GFX_HORK_SPAWN, 7.8, 6.0, -PI * 0.5, 0.1],
	[MissileFx.GFX_YELLOW_FLARE_EXPLOSION, 3.0, 7.6, 0.0, 0.1], [MissileFx.GFX_BLUE_FLARE_EXPLOSION, 4.6, 7.6, 0.0, 0.1],
	[MissileFx.GFX_RED_FLARE_EXPLOSION, 6.2, 7.6, 0.0, 0.1], [MissileFx.GFX_BLUE_FLARE_EXPLOSION_2, 7.8, 7.6, 0.0, 0.1],
	[MissileFx.GFX_ORANGE_FLARE_EXPLOSION, 3.0, 9.2, 0.0, 0.2], [MissileFx.GFX_DOOM_SERPENTS, 4.6, 9.2, 0.0, 0.3],
	[MissileFx.GFX_GOLEM, 6.2, 9.2, 0.0, 0.6], [MissileFx.GFX_SPURT, 7.8, 9.2, 0.0, 0.12],
]
# Plan items 58, 61, 62 (MONSTER_BAND=summons): the Sorcerer's summons in the Cathedral room: two Golems among
# a few Fallen and skeletons, two Guardians (one still rising out of its crack) and two Elementals running.
const LINEUP_SUMMONS := [
	[109, 4.0, 4.0, "STAND", 1, 1.0, 1],
	[109, 6.6, 6.4, "ATTACK", 6, 1.0, 7],
	[17, 7.6, 5.6, "STAND", 1, 1.0, 3],
	[1, 3.0, 7.4, "WALK", 3, 1.0, 1],
	[8, 8.2, 3.4, "STAND", 1, 1.0, 5],
]
## [graphic, cell x, cell y, heading, seconds into the effect]
const FX_SUMMONS := [
	[MissileFx.GFX_GUARDIAN, 5.6, 4.6, -PI * 0.75, 2.0],    # facing the camera
	[MissileFx.GFX_GUARDIAN, 3.2, 5.6, -PI * 0.6, 0.36],    # still rising out of its crack
	[MissileFx.GFX_ELEMENTAL, 4.6, 7.4, -PI * 0.25, 0.37],  # running across the view
	[MissileFx.GFX_ELEMENTAL, 7.2, 8.4, PI * 0.75, 0.21],
]
const CROWD_TYPES := [0, 1, 4, 12, 8, 20, 24, 16, 29, 34, 42, 38, 2, 5, 9]
const ROOM_CENTRE := Vector2(5.2, 5.8)

var monsters: Array = []   # [figure, state]
var effects: Array = []    # [fx, state]
var crowd := false

func _init() -> void:
	super()
	var band := OS.get_environment("MONSTER_BAND")
	var catacombs := band == "catacombs"
	var caves := band == "caves" or band == "hell" or band == "hive"
	var lineup: Array = {"catacombs": LINEUP_CATACOMBS, "caves": LINEUP_CAVES, "hell": LINEUP_HELL, "summons": LINEUP_SUMMONS, "hive": LINEUP_HIVE, "crypt": LINEUP_CRYPT, "spells": LINEUP_SPELLS}.get(band, LINEUP)
	for e: Array in lineup:
		var f := Figure.new(int(e[0]), str(e[8]) if e.size() > 8 else "")
		add_child(f)
		var c: Vector2 = world_cell(Vector2(float(e[1]), float(e[2])))
		var st := {"world": Vector3(c.x, 0.0, c.y), "dir": int(e[6]) if e.size() > 6 else 0, "action": e[3], "anim_frame": int(e[4]), "is_visible": true,
			"mode": int(e[7]) if e.size() > 7 else -1}
		f.drive(0.0, st)
		f.set_fade(float(e[5]))
		monsters.append([f, st])
	if band == "summons" or band == "spells":
		for e: Array in (FX_SPELLS if band == "spells" else FX_SUMMONS):
			var sfx := MissileFx.new(int(e[0]))
			add_child(sfx)
			var sc := world_cell(Vector2(float(e[1]), float(e[2])))
			var sst := {"world": Vector3(sc.x, 0.0, sc.y), "heading": float(e[3]), "hold": true}
			sfx.drive(float(e[4]), sst)   # the frozen moment of the effect: rising, mid-stride
			effects.append([sfx, sst])
		Figure.set_light_map(_light_tex)
		return
	var fb := MissileFx.new(MissileFx.GFX_ACID if catacombs else (MissileFx.GFX_BLOOD_STAR if caves else MissileFx.GFX_FIREBALL))
	add_child(fb)
	var fc := world_cell(Vector2(5.0, 10.3))
	effects.append([fb, {"world": Vector3(fc.x, 0.0, fc.y), "heading": 0.0}])
	if catacombs:
		var mb := MissileFx.new(MissileFx.GFX_MAGMA_BALL)
		add_child(mb)
		var mc := world_cell(Vector2(8.6, 8.6))
		effects.append([mb, {"world": Vector3(mc.x, 0.0, mc.y), "heading": -PI * 0.5}])
	for i in (0 if catacombs else (2 if caves else 3)):
		var lz := MissileFx.new(MissileFx.GFX_LIGHTNING)
		add_child(lz)
		var lc := world_cell(Vector2(8.4 + float(i), 8.6))
		effects.append([lz, {"world": Vector3(lc.x, 0.0, lc.y), "heading": -PI * 0.5}])
	for e: Array in effects:
		(e[0] as Node3D).call("drive", 0.0, e[1])

# 30 walking and fighting figures spread over the room and its margin; the lineup and the effects go.
func make_crowd(n: int) -> void:
	crowd = true
	for m: Array in monsters:
		(m[0] as Node).queue_free()
	monsters.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 30
	for i in n:
		var f := Figure.new(int(CROWD_TYPES[i % CROWD_TYPES.size()]))
		add_child(f)
		var c := world_cell(Vector2(rng.randf_range(1.0, 10.0), rng.randf_range(1.0, 10.0)))
		var st := {"centre": Vector3(c.x, 0.0, c.y), "phase": rng.randf() * TAU, "world": Vector3(c.x, 0.0, c.y), "dir": 0,
			"action": "WALK" if i % 3 != 0 else "ATTACK", "anim_frame": 1, "is_visible": true, "clock": rng.randf()}
		monsters.append([f, st])

# Plan item 54: the fire family over the lineup's middle rows, each held at a telling moment (effect clock `t` s; a
# held effect is driven with no time step after that).
const FIRE_ROW := [
	[4, 2.6, 4.5, 0.4, 0.0],       # Fire Wall: three segments side by side
	[4, 3.4, 4.5, 0.7, 0.0],
	[4, 4.2, 4.5, 1.1, 0.0],
	[20, 5.6, 4.0, 0.3, 0.0],      # Inferno spout
	[19, 7.4, 4.2, 0.22, 0.0],     # the Fireball's burst
	[13, 3.0, 7.6, 0.2, -PI * 0.5],  # Fire Arrow flying east
	[30, 4.4, 7.6, 0.12, 0.0],     # its burst
	[24, 6.0, 7.6, 0.3, PI * 0.25],  # Magma Ball
	[35, 7.6, 7.6, 0.3, PI * 0.5],   # Elemental
	[1, 5.0, 10.3, 0.3, 0.0],      # the Firebolt / Fireball in flight
]

# Plan item 54, second batch (MONSTER_SHOT=spells): [graphic, cell x, y, t, heading] as FIRE_ROW.
const SPELL_ROW := [
	[27, 2.6, 2.8, 0.3, -PI * 0.5],   # Holy Bolt
	[28, 4.0, 2.8, 0.15, 0.0],        # its burst
	[31, 5.4, 2.8, 0.3, -PI * 0.5],   # Acid
	[32, 6.6, 2.8, 0.12, 0.0],        # Acid splat
	[33, 7.8, 2.8, 0.5, 0.0],         # Acid puddle
	[22, 2.6, 5.0, 0.3, -PI * 0.5],   # Blood Star
	[23, 4.0, 5.0, 0.15, 0.0],        # Blood Star burst (blood splash)
	[2, 5.4, 4.8, 0.5, 0.0],          # Guardian
	[9, 7.4, 5.2, 0.5, 0.0],          # Mana Shield
	[17, 2.8, 7.6, 0.2, 0.0],         # Apocalypse
	[7, 4.6, 7.8, 0.16, 0.0],         # Flash (floor ring)
	[18, 6.0, 7.6, 0.15, 0.0],        # Stone Curse shatter
	[36, 7.6, 7.6, 0.6, 0.0],         # Resurrect
	[21, 3.0, 9.8, 0.1, -PI * 0.5],   # Thin Lightning
	[37, 5.6, 9.8, 0.3, -PI * 0.5],   # Bone Spirit
	[38, 7.6, 9.6, 0.5, 0.0],         # red portal
]

func add_fire_row(rows: Array = FIRE_ROW) -> void:
	for e: Array in effects:
		(e[0] as Node).queue_free()
	effects.clear()
	for m: Array in monsters:
		(m[0] as Node3D).visible = false
	for e: Array in rows:
		var fx := MissileFx.new(int(e[0]))
		add_child(fx)
		var c := world_cell(Vector2(float(e[1]), float(e[2])))
		var st := {"world": Vector3(c.x, 0.0, c.y), "heading": float(e[4]), "hold": true}
		var steps := int(round(float(e[3]) * 60.0))
		for i in steps:
			fx.drive(1.0 / 60.0, st)
		fx.drive(0.0, st)
		effects.append([fx, st])

func set_monster_shot(shot: String) -> void:
	if shot == "fire":
		add_fire_row()
	elif shot == "spells":
		add_fire_row(SPELL_ROW)
	var hc := world_cell(Vector2(5.0, 11.2))
	hero.position = Vector3(hc.x, 0.0, hc.y)
	hero.set_facing(0.0)
	var centre := world_cell(ROOM_CENTRE)
	focus = Vector3(centre.x, 0.8, centre.y)
	if shot == "closeup":
		var cc := world_cell(Vector2(4.4, 3.6))
		focus = Vector3(cc.x, 0.8, cc.y)
	var torch_cells: Array[Vector2] = []
	for t in TORCHES:
		torch_cells.append(world_cell(Vector2(t["cell"] as Vector2i)) + Vector2(0.5, 0.5))
	# the whole lineup lit evenly (engine level 2), falling off to dark three cells outside it
	var lit := Rect2(world_cell(Vector2(1.6, 1.6)), Vector2(8.8, 10.4))
	var levels := light_levels(centre, torch_cells)
	for y in LIGHT_CELLS:
		for x in LIGHT_CELLS:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := Vector2(maxf(maxf(lit.position.x - p.x, p.x - lit.end.x), 0.0), maxf(maxf(lit.position.y - p.y, p.y - lit.end.y), 0.0)).length()
			levels[y * LIGHT_CELLS + x] = mini(levels[y * LIGHT_CELLS + x], light_level(d, 0.0, 3.0) + 2)
	_light_img.set_data(LIGHT_CELLS, LIGHT_CELLS, false, Image.FORMAT_R8, levels)
	_light_tex.update(_light_img)
	Figure.set_light_map(_light_tex)

func _process(delta: float) -> void:
	super._process(delta)
	for m: Array in monsters:
		var f: Figure = m[0]
		var st: Dictionary = m[1]
		if crowd:
			st["clock"] = float(st["clock"]) + delta
			var fr: PackedInt32Array = f.family["frames"]
			if st["action"] == "WALK":
				var a := float(st["phase"]) + float(st["clock"]) * 0.9
				st["world"] = (st["centre"] as Vector3) + Vector3(cos(a), 0.0, sin(a)) * 0.6
				st["anim_frame"] = int(float(st["clock"]) * 12.0) % maxi(int(fr[1]), 1)
			else:
				st["anim_frame"] = int(float(st["clock"]) * 14.0) % maxi(int(fr[2]), 1)
		f.drive(delta, st)
	for e: Array in effects:
		(e[0] as Node3D).call("drive", 0.0 if (e[1] as Dictionary).get("hold", false) else delta, e[1])
