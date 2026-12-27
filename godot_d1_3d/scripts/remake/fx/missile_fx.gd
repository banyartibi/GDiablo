class_name RemakeMissileFx
extends MeshInstance3D

# One Remake missile effect (plan 2026-12-13-remake-cathedral-monsters-spells.md, Tasks 3 and 6), keyed by the
# engine's MissileGraphicID (`type` of get_active_missiles(); DevilutionX misdat.h). The engine moves the missile
# and decides what it hits (GEMINI.md Rule #8); this only draws it where the engine says. A graphic not listed
# here keeps the engine's 2D sprite.
#
# Task 3 (style frame): Firebolt (Fireball graphic) and Lightning. Task 6: arrows, the Firebolt's impact (the engine
# spawns a MagmaBallExplosion missile), Charged Bolt, blood hits and the Town Portal. Lightning is drawn per engine
# segment: the spell spawns a chain of Lightning missiles along its path, each one a short jagged piece of the bolt,
# turned along the chain (`heading` from the host). Healing has no missile in the engine and is not drawn.
#
# Plan item 54 (the fire family): Fireball shares the Firebolt's graphic in flight and bursts as BigExplosion (the engine
# switches the same missile's _miAnimType, the host rebuilds the effect); Fire Wall, Flame Wave and Ring of Fire draw
# FireWall segments (standing flames); Inferno spouts; Fire Arrow flies burning and bursts as FireArrowExplosion; the
# monsters' Magma Ball and the Elemental are fire balls of their own colour.
# Plan item 54, second batch: Holy Bolt and its burst; the monsters' Acid, its splat and puddle; Blood Star (and the
# blue / yellow / red ones) and their bursts; Krull's and the Bone Spirit's balls; Apocalypse and Diablo's; the
# Guardian; Flash (floor ring and dome); Mana Shield; Stone Curse's shatter; bone and metal hit sparks; Thin
# Lightning (drawn like Lightning) and the Lightning Arrow; the red portal; Resurrect and Etherealize columns.
#
# Plan item 99 (2026-12-24): what there can be a hundred of (balls, bursts, flames, bolts, arrows, stars, blood, acid) is one
# mesh, this node's own, whose parts move on the video card (fx_parts.gd). The rest is built of nodes here.

const GLOW := preload("res://shaders/remake/remake_fx_glow.gdshader")
const Parts = preload("res://scripts/remake/fx/fx_parts.gd")

const GFX_ARROW := 0
const GFX_FIREBALL := 1
const GFX_LIGHTNING := 3
const GFX_EXPLOSION := 5      # MagmaBallExplosion: the Firebolt's impact
const GFX_TOWN_PORTAL := 6
const GFX_FIRE_WALL := 4     # Fire Wall, Flame Wave, Ring of Fire segments
const GFX_BLOOD_HIT := 10
const GFX_FIRE_ARROW := 13
const GFX_BIG_EXPLOSION := 19 # the Fireball's impact
const GFX_INFERNO := 20
const GFX_MAGMA_BALL := 24
const GFX_CHARGED_BOLT := 26
const GFX_FIRE_ARROW_EXPLOSION := 30
const GFX_ELEMENTAL := 35
const GFX_GUARDIAN := 2
const GFX_FLASH_BOTTOM := 7
const GFX_FLASH_TOP := 8
const GFX_MANA_SHIELD := 9
const GFX_BONE_HIT := 11
const GFX_METAL_HIT := 12
const GFX_APOCALYPSE := 17
const GFX_STONE_SHATTER := 18
const GFX_THIN_LIGHTNING := 21
const GFX_BLOOD_STAR := 22
const GFX_BLOOD_STAR_EXPLOSION := 23
const GFX_KRULL := 25
const GFX_HOLY_BOLT := 27
const GFX_HOLY_BOLT_EXPLOSION := 28
const GFX_LIGHTNING_ARROW := 29
const GFX_ACID := 31
const GFX_ACID_SPLAT := 32
const GFX_ACID_PUDDLE := 33
const GFX_ETHEREALIZE := 34
const GFX_RESURRECT := 36
const GFX_BONE_SPIRIT := 37
const GFX_RED_PORTAL := 38
const PORTALS := [GFX_TOWN_PORTAL, GFX_RED_PORTAL]
const PORTAL_SIZE := Vector2(3.0, 3.4)
const PORTAL := preload("res://shaders/remake/remake_portal.gdshader")
const GFX_DIABLO_APOCALYPSE := 39
const GFX_BLOOD_STAR_BLUE := 40
const GFX_BLOOD_STAR_BLUE_EXPLOSION := 41
const GFX_BLOOD_STAR_YELLOW := 42
const GFX_BLOOD_STAR_YELLOW_EXPLOSION := 43
const GFX_BLOOD_STAR_RED := 44
const GFX_BLOOD_STAR_RED_EXPLOSION := 45
# The rest of the engine's MissileGraphicID (plan item 11, 2026-12-15): Hellfire's flares, runes, Reflect, the Hork
# spawn, Doom Serpents, and the two graphics the original draws nothing for (Golem, Spurt).
const GFX_DOOM_SERPENTS := 14
const GFX_GOLEM := 15
const GFX_SPURT := 16
const GFX_HORK_SPAWN := 46
const GFX_REFLECT := 47
const GFX_ORANGE_FLARE := 48
const GFX_BLUE_FLARE := 49
const GFX_RED_FLARE := 50
const GFX_YELLOW_FLARE := 51
const GFX_RUNE := 52
const GFX_YELLOW_FLARE_EXPLOSION := 53
const GFX_BLUE_FLARE_EXPLOSION := 54
const GFX_RED_FLARE_EXPLOSION := 55
const GFX_BLUE_FLARE_2 := 56
const GFX_ORANGE_FLARE_EXPLOSION := 57
const GFX_BLUE_FLARE_EXPLOSION_2 := 58
## Every MissileGraphicID the engine has (0..58; 59 is None).
const GRAPHIC_COUNT := 59
## The Warlock's spells (plan item 105). The core draws them all with a Hell Spawn's red star; what they are says the missile's
## `pact` (pact_spells.hpp PactLook, from 1 on). Dark blood with a burning edge, all of them, the serpents too.
const PACT := 100
const GFX_PACT_ARROW := PACT + 1
const GFX_PACT_STRUCK := PACT + 2
const GFX_PACT_DRAINED := PACT + 3
const GFX_PACT_RAGED := PACT + 4
const GFX_PACT_TRADED := PACT + 5
const GFX_PACT_RITUAL := PACT + 6
const PACT_LIGHT := Color(1.0, 0.24, 0.1)
## What is no missile of the engine (plan item 116): the pieces of a barrel, an urn, a pod that breaks. The original has them in
## the object's own pictures. The host plays them (RemakeFxHost.play()).
const GFX_BREAK_BARREL := 200
const GFX_BREAK_URN := 201
const GFX_BREAK_POD := 202
## And the fire of the explosive ones (plan item 123): a keg of powder going up, over in under half a second.
const GFX_POWDER_BLAST := 203
const PIECES := [GFX_BREAK_BARREL, GFX_BREAK_URN, GFX_BREAK_POD]
const PIECES_TIME := 1.5      # s they fly and lie on the floor (remake_fx_solid.gdshader LIE)
## Balls of light in flight: graphic -> [core, flame, rim, size, light colour] (the Firebolt's shape in other colours).
const BALLS := {
	GFX_HOLY_BOLT: [Color(1.0, 1.0, 0.92), Color(1.0, 0.9, 0.55), Color(0.85, 0.7, 0.3), 0.8, Color(1.0, 0.92, 0.6)],
	GFX_ACID: [Color(0.85, 1.0, 0.5), Color(0.35, 0.85, 0.12), Color(0.1, 0.4, 0.04), 0.6, Color(0.45, 0.9, 0.2)],
	GFX_KRULL: [Color(1.0, 0.85, 0.7), Color(0.9, 0.25, 0.1), Color(0.45, 0.05, 0.05), 1.0, Color(1.0, 0.35, 0.15)],
	GFX_BONE_SPIRIT: [Color(0.95, 0.98, 1.0), Color(0.6, 0.7, 0.85), Color(0.2, 0.25, 0.35), 0.9, Color(0.7, 0.8, 1.0)],
	# Hellfire's flares: the orange and blue ones a glowing ball in a dark smoky shell, the others a sparkle
	GFX_ORANGE_FLARE: [Color(1.0, 0.85, 0.5), Color(1.0, 0.4, 0.08), Color(0.12, 0.1, 0.25), 0.75, Color(1.0, 0.45, 0.12)],
	GFX_BLUE_FLARE: [Color(0.85, 0.9, 1.0), Color(0.3, 0.4, 1.0), Color(0.08, 0.08, 0.3), 0.75, Color(0.4, 0.5, 1.0)],
	GFX_RED_FLARE: [Color(1.0, 0.85, 0.85), Color(1.0, 0.2, 0.15), Color(0.5, 0.04, 0.04), 0.5, Color(1.0, 0.3, 0.2)],
	GFX_YELLOW_FLARE: [Color(1.0, 1.0, 0.85), Color(1.0, 0.9, 0.15), Color(0.5, 0.4, 0.04), 0.5, Color(1.0, 0.9, 0.3)],
	GFX_BLUE_FLARE_2: [Color(0.9, 0.92, 1.0), Color(0.2, 0.25, 1.0), Color(0.04, 0.04, 0.4), 0.5, Color(0.35, 0.4, 1.0)],
}
## Bursts in other colours: graphic -> [core, shell, rim, spark, size, light colour].
const BURSTS := {
	GFX_HOLY_BOLT_EXPLOSION: [Color(1.0, 1.0, 0.9), Color(1.0, 0.85, 0.45), Color(0.7, 0.55, 0.2), Color(1.0, 0.95, 0.7), 0.9, Color(1.0, 0.9, 0.6)],
	GFX_ACID_SPLAT: [Color(0.8, 1.0, 0.5), Color(0.3, 0.8, 0.1), Color(0.08, 0.35, 0.03), Color(0.5, 0.95, 0.25), 0.7, Color(0.4, 0.9, 0.2)],
	GFX_APOCALYPSE: [Color(1.0, 0.95, 0.8), Color(1.0, 0.45, 0.1), Color(0.6, 0.1, 0.02), Color(1.0, 0.7, 0.3), 1.3, Color(1.0, 0.5, 0.2)],
	GFX_DIABLO_APOCALYPSE: [Color(1.0, 0.9, 0.9), Color(1.0, 0.2, 0.1), Color(0.5, 0.02, 0.02), Color(1.0, 0.45, 0.3), 1.6, Color(1.0, 0.3, 0.15)],
	GFX_STONE_SHATTER: [Color(0.85, 0.85, 0.8), Color(0.55, 0.55, 0.5), Color(0.25, 0.25, 0.22), Color(0.75, 0.72, 0.65), 0.8, Color(0.7, 0.7, 0.65)],
	GFX_BONE_HIT: [Color(1.0, 0.98, 0.9), Color(0.85, 0.82, 0.7), Color(0.4, 0.38, 0.3), Color(0.95, 0.92, 0.8), 0.35, Color(0.9, 0.88, 0.8)],
	GFX_METAL_HIT: [Color(1.0, 1.0, 0.9), Color(1.0, 0.85, 0.5), Color(0.5, 0.4, 0.2), Color(1.0, 0.9, 0.6), 0.35, Color(1.0, 0.9, 0.6)],
	GFX_YELLOW_FLARE_EXPLOSION: [Color(1.0, 1.0, 0.9), Color(1.0, 0.9, 0.45), Color(0.7, 0.6, 0.2), Color(1.0, 0.95, 0.6), 0.55, Color(1.0, 0.9, 0.5)],
	GFX_BLUE_FLARE_EXPLOSION: [Color(1.0, 1.0, 1.0), Color(0.6, 0.7, 1.0), Color(0.2, 0.25, 0.6), Color(0.8, 0.85, 1.0), 0.55, Color(0.6, 0.7, 1.0)],
	GFX_RED_FLARE_EXPLOSION: [Color(1.0, 0.95, 0.95), Color(1.0, 0.45, 0.4), Color(0.6, 0.08, 0.06), Color(1.0, 0.6, 0.55), 0.7, Color(1.0, 0.45, 0.4)],
	GFX_BLUE_FLARE_EXPLOSION_2: [Color(1.0, 1.0, 1.0), Color(0.45, 0.5, 1.0), Color(0.15, 0.1, 0.5), Color(0.7, 0.75, 1.0), 0.7, Color(0.5, 0.55, 1.0)],
	GFX_ORANGE_FLARE_EXPLOSION: [Color(1.0, 0.85, 0.5), Color(1.0, 0.45, 0.1), Color(0.35, 0.08, 0.02), Color(1.0, 0.6, 0.25), 0.45, Color(1.0, 0.5, 0.15)],
}
## Blood Star (owner, 2026-12-14: "a plain red star, bloody"): a spinning six-point star like the red portal's spokes,
## dripping blood behind it, and on impact a star of blades flung out with a blood splash. graphic -> [blade, core,
## blood, light colour, burst]. The blue / yellow / red kinds keep their own colours in the same shape.
const STARS := {
	GFX_BLOOD_STAR: [Color(0.9, 0.04, 0.06), Color(1.0, 0.45, 0.4), Color(0.30, 0.01, 0.01), Color(0.9, 0.12, 0.1), GFX_BLOOD_STAR_EXPLOSION],
	GFX_BLOOD_STAR_BLUE: [Color(0.25, 0.4, 1.0), Color(0.8, 0.88, 1.0), Color(0.04, 0.06, 0.3), Color(0.35, 0.5, 1.0), GFX_BLOOD_STAR_BLUE_EXPLOSION],
	GFX_BLOOD_STAR_YELLOW: [Color(1.0, 0.8, 0.1), Color(1.0, 1.0, 0.75), Color(0.4, 0.28, 0.02), Color(1.0, 0.85, 0.3), GFX_BLOOD_STAR_YELLOW_EXPLOSION],
	GFX_BLOOD_STAR_RED: [Color(1.0, 0.18, 0.04), Color(1.0, 0.7, 0.55), Color(0.38, 0.03, 0.01), Color(1.0, 0.3, 0.15), GFX_BLOOD_STAR_RED_EXPLOSION],
}

## Columns of light (Resurrect, Etherealize): graphic -> colour.
const COLUMNS := {GFX_RESURRECT: Color(1.0, 0.95, 0.75), GFX_ETHEREALIZE: Color(0.55, 0.7, 1.0), GFX_GOLEM: Color(1.0, 0.55, 0.25)}
## Flares drawn as a sparkle: a small ball with star blades through it.
const SPARKLES := [GFX_RED_FLARE, GFX_YELLOW_FLARE, GFX_BLUE_FLARE_2]
const SUPPORTED := [GFX_ARROW, GFX_FIREBALL, GFX_LIGHTNING, GFX_EXPLOSION, GFX_TOWN_PORTAL, GFX_BLOOD_HIT, GFX_CHARGED_BOLT,
	GFX_FIRE_WALL, GFX_FIRE_ARROW, GFX_BIG_EXPLOSION, GFX_INFERNO, GFX_MAGMA_BALL, GFX_FIRE_ARROW_EXPLOSION, GFX_ELEMENTAL,
	GFX_GUARDIAN, GFX_FLASH_BOTTOM, GFX_FLASH_TOP, GFX_MANA_SHIELD, GFX_BONE_HIT, GFX_METAL_HIT, GFX_APOCALYPSE,
	GFX_STONE_SHATTER, GFX_THIN_LIGHTNING, GFX_BLOOD_STAR, GFX_BLOOD_STAR_EXPLOSION, GFX_KRULL, GFX_HOLY_BOLT,
	GFX_HOLY_BOLT_EXPLOSION, GFX_LIGHTNING_ARROW, GFX_ACID, GFX_ACID_SPLAT, GFX_ACID_PUDDLE, GFX_ETHEREALIZE, GFX_RESURRECT,
	GFX_BONE_SPIRIT, GFX_RED_PORTAL, GFX_DIABLO_APOCALYPSE, GFX_BLOOD_STAR_BLUE, GFX_BLOOD_STAR_BLUE_EXPLOSION,
	GFX_BLOOD_STAR_YELLOW, GFX_BLOOD_STAR_YELLOW_EXPLOSION, GFX_BLOOD_STAR_RED, GFX_BLOOD_STAR_RED_EXPLOSION,
	GFX_DOOM_SERPENTS, GFX_GOLEM, GFX_SPURT, GFX_HORK_SPAWN, GFX_REFLECT, GFX_ORANGE_FLARE, GFX_BLUE_FLARE, GFX_RED_FLARE,
	GFX_YELLOW_FLARE, GFX_RUNE, GFX_YELLOW_FLARE_EXPLOSION, GFX_BLUE_FLARE_EXPLOSION, GFX_RED_FLARE_EXPLOSION,
	GFX_BLUE_FLARE_2, GFX_ORANGE_FLARE_EXPLOSION, GFX_BLUE_FLARE_EXPLOSION_2,
	GFX_PACT_ARROW, GFX_PACT_STRUCK, GFX_PACT_DRAINED, GFX_PACT_RAGED, GFX_PACT_TRADED, GFX_PACT_RITUAL,
	GFX_BREAK_BARREL, GFX_BREAK_URN, GFX_BREAK_POD, GFX_POWDER_BLAST]
## Graphics drawn as a Lightning segment (the host turns a still one along its chain).
const LIGHTNING_LIKE := [GFX_LIGHTNING, GFX_THIN_LIGHTNING]
## Height of the effect's centre above the floor.
const HEIGHT := {GFX_ARROW: 0.95, GFX_FIREBALL: 0.9, GFX_LIGHTNING: 0.7, GFX_EXPLOSION: 0.7, GFX_TOWN_PORTAL: 0.0,
	GFX_BLOOD_HIT: 0.9, GFX_CHARGED_BOLT: 0.3, GFX_FIRE_WALL: 0.0, GFX_FIRE_ARROW: 0.95, GFX_BIG_EXPLOSION: 0.8,
	GFX_INFERNO: 0.0, GFX_MAGMA_BALL: 0.6, GFX_FIRE_ARROW_EXPLOSION: 0.9, GFX_ELEMENTAL: 0.0,
	GFX_GUARDIAN: 0.0, GFX_FLASH_BOTTOM: 0.0, GFX_FLASH_TOP: 0.0, GFX_MANA_SHIELD: 0.0, GFX_BONE_HIT: 0.9,
	GFX_METAL_HIT: 0.9, GFX_APOCALYPSE: 0.6, GFX_STONE_SHATTER: 0.8, GFX_THIN_LIGHTNING: 0.7, GFX_BLOOD_STAR: 0.9,
	GFX_BLOOD_STAR_EXPLOSION: 0.9, GFX_KRULL: 0.9, GFX_HOLY_BOLT: 0.9, GFX_HOLY_BOLT_EXPLOSION: 0.9,
	GFX_LIGHTNING_ARROW: 0.95, GFX_ACID: 0.8, GFX_ACID_SPLAT: 0.5, GFX_ACID_PUDDLE: 0.0, GFX_ETHEREALIZE: 0.0,
	GFX_RESURRECT: 0.0, GFX_BONE_SPIRIT: 0.9, GFX_RED_PORTAL: 0.0, GFX_DIABLO_APOCALYPSE: 0.6, GFX_BLOOD_STAR_BLUE: 0.9,
	GFX_BLOOD_STAR_BLUE_EXPLOSION: 0.9, GFX_BLOOD_STAR_YELLOW: 0.9, GFX_BLOOD_STAR_YELLOW_EXPLOSION: 0.9,
	GFX_BLOOD_STAR_RED: 0.9, GFX_BLOOD_STAR_RED_EXPLOSION: 0.9,
	GFX_DOOM_SERPENTS: 0.0, GFX_GOLEM: 0.0, GFX_SPURT: 0.9, GFX_HORK_SPAWN: 0.5, GFX_REFLECT: 0.0, GFX_ORANGE_FLARE: 0.9,
	GFX_BLUE_FLARE: 0.9, GFX_RED_FLARE: 0.9, GFX_YELLOW_FLARE: 0.9, GFX_RUNE: 0.0, GFX_YELLOW_FLARE_EXPLOSION: 0.6,
	GFX_BLUE_FLARE_EXPLOSION: 0.6, GFX_RED_FLARE_EXPLOSION: 0.7, GFX_BLUE_FLARE_2: 0.9, GFX_ORANGE_FLARE_EXPLOSION: 0.3,
	GFX_BLUE_FLARE_EXPLOSION_2: 0.7, GFX_PACT_ARROW: 0.95, GFX_PACT_STRUCK: 0.9, GFX_PACT_DRAINED: 0.9, GFX_PACT_RAGED: 0.0,
	GFX_PACT_TRADED: 0.0, GFX_PACT_RITUAL: 0.0, GFX_BREAK_BARREL: 0.0, GFX_BREAK_URN: 0.0, GFX_BREAK_POD: 0.0, GFX_POWDER_BLAST: 0.0}
## Bursts: [seconds to fade out, peak light energy, growth]; the shells swell and fade, the sparks fly out and fall.
const BURST := {GFX_EXPLOSION: [0.5, 4.0, 1.2], GFX_BIG_EXPLOSION: [0.75, 6.0, 1.5], GFX_FIRE_ARROW_EXPLOSION: [0.4, 3.0, 1.0],
	GFX_HOLY_BOLT_EXPLOSION: [0.45, 3.5, 1.1], GFX_ACID_SPLAT: [0.4, 2.0, 1.0], GFX_BLOOD_STAR_EXPLOSION: [0.45, 3.0, 1.1],
	GFX_BLOOD_STAR_BLUE_EXPLOSION: [0.45, 3.0, 1.1], GFX_BLOOD_STAR_YELLOW_EXPLOSION: [0.45, 3.0, 1.1],
	GFX_BLOOD_STAR_RED_EXPLOSION: [0.45, 3.0, 1.1], GFX_APOCALYPSE: [0.6, 5.0, 1.4], GFX_DIABLO_APOCALYPSE: [0.7, 6.0, 1.6],
	GFX_STONE_SHATTER: [0.5, 1.5, 0.9], GFX_BONE_HIT: [0.25, 1.0, 0.8], GFX_METAL_HIT: [0.2, 1.5, 0.8],
	GFX_YELLOW_FLARE_EXPLOSION: [0.5, 4.0, 1.3], GFX_BLUE_FLARE_EXPLOSION: [0.5, 4.0, 1.3], GFX_RED_FLARE_EXPLOSION: [0.45, 5.0, 1.6],
	GFX_BLUE_FLARE_EXPLOSION_2: [0.5, 5.0, 1.6], GFX_ORANGE_FLARE_EXPLOSION: [0.6, 2.5, 1.2],
	GFX_PACT_STRUCK: [0.45, 3.0, 1.0], GFX_PACT_DRAINED: [0.75, 2.6, 0.7], GFX_PACT_RAGED: [0.75, 3.5, 0.9], GFX_PACT_TRADED: [0.7, 3.5, 0.9],
	GFX_PACT_RITUAL: [0.78, 7.0, 1.5],
	GFX_BREAK_BARREL: [PIECES_TIME, 0.0, 0.0], GFX_BREAK_URN: [PIECES_TIME, 0.0, 0.0], GFX_BREAK_POD: [PIECES_TIME, 0.0, 0.0],
	GFX_POWDER_BLAST: [0.45, 12.0, 0.0]}
const FIRE_TRAIL := 7
## Light of the graphics made of parts: graphic -> [colour, energy, range, height above the effect's own].
const LAMPS := {GFX_FIREBALL: [Color(1.0, 0.55, 0.2), 2.6, 4.0, 0.15], GFX_MAGMA_BALL: [Color(1.0, 0.4, 0.12), 2.6, 3.8, 0.15],
	GFX_FIRE_ARROW: [Color(1.0, 0.55, 0.2), 1.6, 3.0, 0.15], GFX_LIGHTNING_ARROW: [Color(0.6, 0.75, 1.0), 1.4, 3.0, 0.15],
	GFX_EXPLOSION: [Color(1.0, 0.55, 0.2), 4.0, 5.0, 0.15], GFX_BIG_EXPLOSION: [Color(1.0, 0.55, 0.15), 6.0, 6.4, 0.15],
	GFX_FIRE_ARROW_EXPLOSION: [Color(1.0, 0.6, 0.2), 3.0, 4.9, 0.15], GFX_FIRE_WALL: [Color(1.0, 0.55, 0.15), 2.4, 3.5, 0.6],
	GFX_INFERNO: [Color(1.0, 0.75, 0.35), 2.4, 3.5, 0.6], GFX_LIGHTNING: [Color(0.6, 0.75, 1.0), 2.2, 3.5, 0.15],
	GFX_THIN_LIGHTNING: [Color(0.6, 0.75, 1.0), 2.2, 3.5, 0.15], GFX_CHARGED_BOLT: [Color(0.55, 0.7, 1.0), 1.2, 2.2, 0.15],
	GFX_ACID_PUDDLE: [Color(0.4, 0.85, 0.2), 0.8, 2.0, 0.15], GFX_DOOM_SERPENTS: [PACT_LIGHT, 1.6, 2.8, 0.5],
	GFX_PACT_ARROW: [PACT_LIGHT, 2.0, 3.2, 0.15], GFX_PACT_STRUCK: [PACT_LIGHT, 3.0, 4.2, 0.15], GFX_PACT_DRAINED: [PACT_LIGHT, 2.6, 4.2, 0.15],
	GFX_PACT_RAGED: [PACT_LIGHT, 3.5, 4.2, 1.0], GFX_PACT_TRADED: [PACT_LIGHT, 3.5, 4.5, 1.0], GFX_PACT_RITUAL: [PACT_LIGHT, 7.0, 7.0, 0.9],
	GFX_POWDER_BLAST: [Color(1.0, 0.68, 0.32), 12.0, 7.0, 0.7]}
## How their light trembles: [depth, speed].
const FLICKER := {GFX_FIRE_ARROW: [0.15, 29.0], GFX_FIRE_WALL: [0.2, 23.0], GFX_INFERNO: [0.2, 23.0], GFX_LIGHTNING: [0.3, 97.0],
	GFX_THIN_LIGHTNING: [0.3, 97.0], GFX_CHARGED_BOLT: [0.4, 97.0], GFX_LIGHTNING_ARROW: [0.0, 0.0], GFX_ACID_PUDDLE: [0.0, 0.0]}
const YOUNG := 0.2           # s an Inferno spout takes to stand

var graphic := -1
## The light it gives, null for none. The host keeps it from the effects too far away for one (own_light false in _init()):
## those get a node for it only when they come near (light_up()).
var light: OmniLight3D = null
## What the host keeps of the missile this is drawn for: its id, where and in which picture it was last, which way it flies,
## and the host's count when it saw it.
var missile := -1
var seen_at := Vector3.ZERO
var seen_frame := 0
var seen := 0
var heading := 0.0
var played := false           # by the host itself: it ends when it is over, not when the engine drops it
var _lamp: Array = []         # colour, energy, range, where
var _t := 0.0
var _height := 0.9
var _turn := 0.0
var _rng := RandomNumberGenerator.new()
var _head: Array[MeshInstance3D] = []
var _trail: Array[MeshInstance3D] = []
var _spin: Node3D = null
var gate: MeshInstance3D = null       # of a portal
var _pool: MeshInstance3D = null      # and its light on the floor
static var _lit := {}         # albedo colour -> StandardMaterial3D (arrows, blood): lit by the scene, no glow

static var _materials := {}

func _init(missile_graphic: int = -1, own_light: bool = true) -> void:
	name = "RemakeMissileFx"
	if not SUPPORTED.has(missile_graphic):
		return
	graphic = missile_graphic
	_height = HEIGHT.get(graphic, 0.9)
	_rng.seed = 1996
	mesh = Parts.mesh_of(graphic)
	if mesh != null:
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lamp := _lamp_of(graphic)
		if not lamp.is_empty():
			_light(lamp[0], lamp[1], lamp[2], Vector3(0, lamp[3], 0))
	else:
		_build()
	if own_light:
		light_up()


func _build() -> void:
	match graphic:
		GFX_ELEMENTAL:
			_build_elemental()
		GFX_GUARDIAN:
			_build_guardian()
		GFX_FLASH_BOTTOM, GFX_FLASH_TOP:
			_build_flash()
		GFX_MANA_SHIELD:
			_build_mana_shield()
		GFX_TOWN_PORTAL:
			_build_portal([Color(0.05, 0.13, 0.95), Color(0.22, 0.48, 1.0), Color(0.78, 0.9, 1.0)])
		GFX_RED_PORTAL:
			_build_portal([Color(0.8, 0.02, 0.02), Color(1.0, 0.16, 0.05), Color(1.0, 0.82, 0.55)])
		GFX_RESURRECT, GFX_ETHEREALIZE, GFX_GOLEM:
			_build_column(COLUMNS[graphic])
		GFX_REFLECT:
			_build_reflect()
		GFX_HORK_SPAWN:
			_build_hork_spawn()
		GFX_RUNE:
			_build_rune()


# [colour, energy, range, height] of an effect made of parts; empty for blood and plain arrows.
static func _lamp_of(g: int) -> Array:
	if LAMPS.has(g):
		return LAMPS[g]
	if STARS.has(g):
		return [STARS[g][3], 2.2, 3.5, 0.15]
	var star := star_of_burst(g)
	if star >= 0:
		return [STARS[star][3], BURST[g][1], 4.5, 0.15]
	if BALLS.has(g):
		return [BALLS[g][4], 2.6, 4.0 * sqrt(float(BALLS[g][3])), 0.15]
	if BURSTS.has(g):
		return [BURSTS[g][5], BURST[g][1], 4.0 + 1.5 * float(BURSTS[g][4]), 0.15]
	return []


func gives_light() -> bool:
	return not _lamp.is_empty()


## Its light, made when it is first wanted.
func light_up(on: bool = true) -> void:
	if light == null and on and not _lamp.is_empty():
		light = OmniLight3D.new()
		light.light_color = _lamp[0]
		light.light_energy = _lamp[1]
		light.omni_range = _lamp[2]
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.position = _lamp[3]
		add_child(light)
	if light != null:
		light.visible = on


## The Blood Star in flight whose impact graphic is `g`, or -1.
static func star_of_burst(g: int) -> int:
	for k in STARS:
		if int((STARS[k] as Array)[4]) == g:
			return k
	return -1

## The effect for a missile of get_active_missiles().
static func graphic_of(m: Dictionary) -> int:
	var look: int = m.get("pact", 0)
	return PACT + look if look > 0 else int(m.get("type", -1))

func is_valid() -> bool:
	return graphic >= 0


## A burst that has run its time.
func is_over() -> bool:
	return BURST.has(graphic) and _t >= float((BURST[graphic] as Array)[0])

static func glow_material(c: Color, energy: float, edge: float, flicker: float) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f|%.2f" % [c.to_html(), energy, edge, flicker]
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = GLOW
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("edge", edge)
	m.set_shader_parameter("flicker", flicker)
	_materials[key] = m
	return m

func _sphere(r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _light(c: Color, energy: float, rng_range: float, at := Vector3(0, 0.15, 0)) -> void:
	_lamp = [c, energy, rng_range, at]


## Plan item 62: a body of fire that keeps its shape: an albedo lit by the scene plus its own emission (the glow
## shader's rim would melt the limbs into one blob).
static func ember_material(c: Color, emit: float) -> StandardMaterial3D:
	var key := "ember|%s|%.2f" % [c.to_html(), emit]
	if _lit.has(key):
		return _lit[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = emit
	m.roughness = 0.8
	_lit[key] = m
	return m

static func lit_material(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [c.to_html(), rough, metal]
	if _lit.has(key):
		return _lit[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	_lit[key] = m
	return m

func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## The Town Portal and the red one (plan item 116): remake_portal.gdshader on a picture that stands on the floor and faces
## the viewer, and on one that lies before it. It tells the time since it began to open.
func _build_portal(colours: Array) -> void:
	gate = _portal_part(PORTAL_SIZE, colours, false)
	gate.position = Vector3(0, PORTAL_SIZE.y * 0.5, 0)
	gate.rotation = Vector3(0, PI * 0.25, 0)
	_pool = _portal_part(Vector2(3.8, 3.8), colours, true)
	_pool.position = Vector3(0, 0.02, 0)
	_pool.rotation = Vector3(-PI * 0.5, 0, 0)
	_light(colours[1], 2.6, 5.0, Vector3(0, 1.2, 0))


func _portal_part(size: Vector2, colours: Array, on_floor: bool) -> MeshInstance3D:
	var key := "portal|%s|%s" % [colours[1], on_floor]
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = PORTAL
		made.set_shader_parameter(&"deep", colours[0])
		made.set_shader_parameter(&"body", colours[1])
		made.set_shader_parameter(&"hot", colours[2])
		made.set_shader_parameter(&"size", size)
		made.set_shader_parameter(&"on_floor", on_floor)
		_materials[key] = made
	var part := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	part.mesh = quad
	part.material_override = _materials[key]
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.set_instance_shader_parameter(&"age", 0.0)
	add_child(part)
	return part


## The portal has long been open (the hero comes back to it).
func open_already() -> void:
	if PORTALS.has(graphic):
		_t = maxf(_t, 10.0)


# Plan item 61, the Guardian after the original: a three-headed fire hydra that rises out of a glowing crack in the
# floor (only its chest and necks show) and spits Firebolts from its mouths (the engine fires them). Dark red scales,
# a pale yellow belly, horned heads on swaying necks; the mouths glow.
const GUARDIAN_RISE_S := 0.6
var _necks: Array = []    # [pivot Node3D, phase, mouth glow MeshInstance3D]
var _body: Node3D = null

## A sphere under `parent` (_sphere adds to the effect root itself).
func _sphere_on(parent: Node3D, r: float, mat: Material) -> MeshInstance3D:
	var mi := _sphere(r, mat)
	remove_child(mi)
	parent.add_child(mi)
	return mi

func _capsule(r: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(h, r * 2.0)
	cm.radial_segments = 10
	cm.rings = 4
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_guardian() -> void:
	var scale_m := lit_material(Color(0.34, 0.05, 0.03), 0.45, 0.15)
	var dark_m := lit_material(Color(0.16, 0.02, 0.02), 0.5, 0.1)
	var belly_m := lit_material(Color(0.55, 0.50, 0.12), 0.55)
	var horn_m := lit_material(Color(0.55, 0.45, 0.32), 0.5)
	var mouth_m := glow_material(Color(1.0, 0.7, 0.2), 3.0, 0.8, 0.3)
	# the crack in the floor it rises from
	var crack := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.55
	cyl.height = 0.02
	crack.mesh = cyl
	crack.material_override = glow_material(Color(1.0, 0.35, 0.05), 1.4, 2.0, 0.4)
	crack.position = Vector3(0, 0.012, 0)
	crack.scale = Vector3(1.0, 1.0, 0.75)
	add_child(crack)
	_body = Node3D.new()
	_body.scale = Vector3.ONE * 1.25
	add_child(_body)
	var chest := _capsule(0.32, 0.9, scale_m)
	chest.position = Vector3(0, 0.3, 0)
	chest.scale = Vector3(1.0, 1.0, 0.8)
	_body.add_child(chest)
	for k in 5:   # spines down the back
		var bs := _capsule(0.03, 0.2, horn_m)
		bs.position = Vector3(0, 0.05 + 0.13 * float(k), 0.26)
		bs.rotation = Vector3(-1.0, 0, 0)
		_body.add_child(bs)
	var belly := _capsule(0.2, 0.6, belly_m)
	belly.position = Vector3(0, 0.32, -0.17)
	belly.scale = Vector3(1.0, 1.0, 0.5)
	_body.add_child(belly)
	for i in 3:
		var side := float(i - 1)
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 0.18, 0.62, -0.02)
		pivot.rotation = Vector3(-0.55, -side * 0.5, side * 0.55)
		_body.add_child(pivot)
		var neck_len := 0.75 if i == 1 else 0.6
		for k in 3:   # a neck of three tapering scaled segments
			var seg := _capsule(0.1 - 0.018 * float(k), neck_len / 3.0 + 0.1, scale_m if k % 2 == 0 else dark_m)
			seg.position = Vector3(0, neck_len * (float(k) + 0.5) / 3.0, -0.03 * float(k))
			pivot.add_child(seg)
		var head := Node3D.new()
		head.position = Vector3(0, neck_len + 0.04, -0.08)
		pivot.add_child(head)
		var skull := _capsule(0.12, 0.42, scale_m)
		skull.rotation = Vector3(PI * 0.5 - 0.3, 0, 0)
		skull.position = Vector3(0, 0, -0.08)
		head.add_child(skull)
		var jaw := _capsule(0.07, 0.3, dark_m)
		jaw.rotation = Vector3(PI * 0.5 - 0.6, 0, 0)
		jaw.position = Vector3(0, -0.06, -0.12)
		head.add_child(jaw)
		var mouth := _sphere_on(head, 0.05, mouth_m)
		mouth.position = Vector3(0, -0.04, -0.3)
		for sgn in [-1.0, 1.0]:
			var horn := _capsule(0.018, 0.2, horn_m)
			horn.position = Vector3(sgn * 0.05, 0.08, 0.04)
			horn.rotation = Vector3(0.9, 0, -sgn * 0.4)
			head.add_child(horn)
			var eye := _sphere_on(head, 0.018, glow_material(Color(1.0, 0.85, 0.2), 3.0, 0.5, 0.2))
			eye.position = Vector3(sgn * 0.045, 0.03, -0.14)
		for k in 4:   # a row of spines down the back of the neck
			var sp := _capsule(0.022, 0.12, horn_m)
			sp.position = Vector3(0, neck_len * (0.2 + 0.22 * float(k)), 0.08)
			sp.rotation = Vector3(-0.9, 0, 0)
			pivot.add_child(sp)
		_necks.append([pivot, float(i) * 2.1, mouth])
	_light(Color(1.0, 0.45, 0.15), 2.0, 4.0, Vector3(0, 1.0, -0.3))

# Plan item 62, the Elemental after the original: a man of fire running at its target. A torso, head and limbs of
# glowing flame on a run cycle, flame tongues licking up off head and shoulders, embers falling behind.
var _limbs := {}    # name -> Node3D pivot
var _tongues: Array = []

func _build_elemental() -> void:
	var core := ember_material(Color(1.0, 0.78, 0.3), 2.2)
	var flame := ember_material(Color(0.95, 0.38, 0.05), 1.6)
	var tongue := glow_material(Color(1.0, 0.5, 0.1), 1.6, 2.0, 0.55)
	var root := Node3D.new()
	root.name = "Runner"
	add_child(root)
	_body = root
	var hips := Node3D.new()
	hips.position = Vector3(0, 0.82, 0)
	root.add_child(hips)
	_limbs["hips"] = hips
	var torso := _capsule(0.17, 0.58, core)
	torso.position = Vector3(0, 0.3, 0)
	torso.scale = Vector3(1.0, 1.0, 0.75)
	hips.add_child(torso)
	var head := _sphere_on(hips, 0.12, core)
	head.position = Vector3(0, 0.7, -0.03)
	for side in [-1.0, 1.0]:
		var sx: float = side
		var nm := "L" if sx < 0.0 else "R"
		var thigh := Node3D.new()
		thigh.position = Vector3(sx * 0.1, 0.0, 0)
		hips.add_child(thigh)
		var tl := _capsule(0.09, 0.46, flame)
		tl.position = Vector3(0, -0.21, 0)
		thigh.add_child(tl)
		var shin := Node3D.new()
		shin.position = Vector3(0, -0.42, 0)
		thigh.add_child(shin)
		var sl := _capsule(0.075, 0.46, flame)
		sl.position = Vector3(0, -0.2, 0)
		shin.add_child(sl)
		var arm := Node3D.new()
		arm.position = Vector3(sx * 0.2, 0.5, 0)
		hips.add_child(arm)
		var al := _capsule(0.07, 0.5, flame)
		al.position = Vector3(0, -0.22, 0)
		arm.add_child(al)
		_limbs["thigh." + nm] = thigh
		_limbs["shin." + nm] = shin
		_limbs["arm." + nm] = arm
	for k in 7:   # flame tongues off the head and shoulders
		var t := _capsule(0.05, 0.26, tongue)
		var a := float(k) / 7.0 * TAU
		t.position = Vector3(0.1 * cos(a), 0.62 + 0.08 * sin(a * 2.0), 0.08 * sin(a))
		hips.add_child(t)
		_tongues.append([t, t.position, float(k) * 1.3])
	for k in FIRE_TRAIL:   # embers falling behind
		var e := _sphere_on(root, 0.05, tongue)
		_trail.append(e)
	_light(Color(1.0, 0.55, 0.2), 2.6, 4.5, Vector3(0, 1.0, 0))

# Flash: a ring of white-blue light racing out over the floor and a dome above it, gone in ~0.4 s.
func _build_flash() -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 6
	ring.mesh = tm
	ring.material_override = glow_material(Color(0.8, 0.9, 1.0), 3.5, 0.6, 0.2)
	ring.position = Vector3(0, 0.1 if graphic == GFX_FLASH_BOTTOM else 0.9, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_head.append(ring)
	_light(Color(0.75, 0.85, 1.0), 3.0, 5.0, Vector3(0, 0.6, 0))

# Mana Shield: a faint blue shell round the hero with a slow shimmer.
func _build_mana_shield() -> void:
	var shell := _sphere(0.62, glow_material(Color(0.3, 0.5, 1.0), 0.35, 0.25, 0.15))
	shell.position = Vector3(0, 0.85, 0)
	shell.scale = Vector3(1.0, 1.45, 1.0)
	_head.append(shell)
	_light(Color(0.4, 0.55, 1.0), 0.8, 2.5, Vector3(0, 0.9, 0))

# Resurrect / Etherealize: a column of light standing on the spot, fading in and out.
func _build_column(c: Color) -> void:
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = 0.4
	cm.height = 2.2
	cm.radial_segments = 16
	col.mesh = cm
	col.material_override = glow_material(c, 0.5, 1.4, 0.2)   # faint, fading to its edges (a pillar of light, not a post)
	col.position = Vector3(0, 1.1, 0)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(col)
	_head.append(col)
	_light(c, 2.0, 3.5, Vector3(0, 1.0, 0))

# Reflect (Hellfire): the original shows a small silver shield over the hero; here a silver kite shield turning
# slowly above the head with a faint glow.
func _build_reflect() -> void:
	var shield := Node3D.new()
	add_child(shield)
	var plate := _box(Vector3(0.24, 0.3, 0.03), Vector3.ZERO, lit_material(Color(0.78, 0.8, 0.84), 0.3, 0.8))
	remove_child(plate)
	shield.add_child(plate)
	var boss := _box(Vector3(0.08, 0.08, 0.04), Vector3(0, 0.02, -0.02), lit_material(Color(0.86, 0.7, 0.3), 0.3, 0.8))
	remove_child(boss)
	shield.add_child(boss)
	var rim := _sphere(0.24, glow_material(Color(0.8, 0.85, 1.0), 0.5, 1.2, 0.2))
	remove_child(rim)
	shield.add_child(rim)
	rim.scale = Vector3(1.0, 1.2, 0.2)
	_spin = shield
	_light(Color(0.8, 0.85, 1.0), 1.0, 2.5, Vector3(0, 2.0, 0))

# Hork Spawn (Hellfire): the Hork Demon flings a small pink lump of flesh with claws that tumbles to the floor.
func _build_hork_spawn() -> void:
	var body := Node3D.new()
	add_child(body)
	var flesh := _sphere(0.16, lit_material(Color(0.78, 0.38, 0.40), 0.6))
	remove_child(flesh)
	body.add_child(flesh)
	flesh.scale = Vector3(1.0, 0.8, 1.1)
	var maw := _sphere(0.08, lit_material(Color(0.4, 0.06, 0.06), 0.4))
	remove_child(maw)
	body.add_child(maw)
	maw.position = Vector3(0, -0.02, -0.13)
	for i in 4:
		var a := TAU * float(i) / 4.0
		var claw := _box(Vector3(0.025, 0.12, 0.025), Vector3(0.14 * cos(a), -0.1, 0.14 * sin(a)), lit_material(Color(0.88, 0.82, 0.68), 0.4))
		remove_child(claw)
		body.add_child(claw)
	_spin = body

# Rune (Hellfire's runes of Fire, Light, Nova, Immolation, Stone): the original is a small glowing stone on the floor;
# here a dark stone carved with a glowing sigil ring, pulsing while it waits.
func _build_rune() -> void:
	var stone := _box(Vector3(0.16, 0.08, 0.16), Vector3(0, 0.04, 0), lit_material(Color(0.42, 0.30, 0.28), 0.8))
	stone.rotation.y = 0.6
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.24
	tm.outer_radius = 0.28
	tm.rings = 24
	tm.ring_segments = 4
	ring.mesh = tm
	ring.material_override = glow_material(Color(1.0, 0.45, 0.3), 2.2, 0.6, 0.3)
	ring.position = Vector3(0, 0.02, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_head.append(ring)
	var mark := _sphere(0.035, glow_material(Color(1.0, 0.6, 0.4), 3.0, 0.8, 0.3))
	mark.position = Vector3(0, 0.1, 0)
	_light(Color(1.0, 0.45, 0.3), 1.2, 2.0, Vector3(0, 0.3, 0))

## state: world (Vector3, the missile's position, floor level), heading (float, radians: forward is (-sin, 0, -cos)),
## anim_frame (int).
func drive(delta: float, state: Dictionary) -> void:
	move(delta, state.get("world", position), state.get("heading", rotation.y))


## `at`: the floor under it.
func move(delta: float, at: Vector3, turn: float) -> void:
	if graphic < 0:
		return
	_t += delta
	at.y += _height
	if at != position:
		position = at
	if turn != _turn and not PORTALS.has(graphic):
		_turn = turn
		rotation = Vector3(0, turn, 0)
	if mesh != null:
		_drive_parts()
		return
	var shine := -1.0
	match graphic:
		GFX_GUARDIAN:
			# rises out of the crack, then the necks sway and the mouths glow as it spits
			var rise := clampf(_t / GUARDIAN_RISE_S, 0.0, 1.0)
			_body.position = Vector3(0, -1.1 * (1.0 - rise) * (1.0 - rise), 0)
			for n: Array in _necks:
				var pv: Node3D = n[0]
				var ph: float = float(n[1]) + _t * 2.2
				pv.rotation.x = -0.55 + 0.18 * sin(ph)
				pv.rotation.y = -(pv.position.x / 0.18) * 0.5 + 0.15 * sin(ph * 0.7)
				var spit := maxf(sin(ph * 1.6), 0.0)
				(n[2] as MeshInstance3D).scale = Vector3.ONE * (0.7 + 0.9 * spit)
			shine = (1.2 + 1.2 * rise) * (0.85 + 0.15 * sin(_t * 17.0))
		GFX_FLASH_BOTTOM, GFX_FLASH_TOP:
			var k := clampf(_t / 0.4, 0.0, 1.0)
			_head[0].scale = Vector3.ONE * (0.3 + 1.7 * k)
			_head[0].visible = k < 0.98
			shine = 3.0 * (1.0 - k)
		GFX_MANA_SHIELD:
			_head[0].scale = Vector3(1.0, 1.45, 1.0) * (1.0 + 0.03 * sin(_t * 4.0))
		GFX_REFLECT:
			_spin.position.y = 2.1 + 0.05 * sin(_t * 3.0)
			_spin.rotation.y = _t * 1.5
			shine = 0.9 + 0.2 * sin(_t * 5.0)
		GFX_HORK_SPAWN:
			_spin.rotation = Vector3(_t * 9.0, 0, 0)
			_spin.position.y = 0.15 * absf(sin(_t * 6.0))
		GFX_RUNE:
			var glow := 0.6 + 0.4 * sin(_t * 4.0)
			_head[0].scale = Vector3.ONE * (0.9 + 0.1 * glow)
			shine = 0.8 + 0.8 * glow
		GFX_RESURRECT, GFX_ETHEREALIZE, GFX_GOLEM:
			var k := sin(clampf(_t / 1.2, 0.0, 1.0) * PI)
			_head[0].scale = Vector3(0.6 + 0.4 * k, 1.0, 0.6 + 0.4 * k)
			shine = 2.0 * maxf(k, 0.1)
		GFX_RED_PORTAL, GFX_TOWN_PORTAL:
			gate.set_instance_shader_parameter(&"age", _t)
			_pool.set_instance_shader_parameter(&"age", _t)
			shine = 2.6 * minf(_t / 0.6, 1.0) * (1.0 + 0.10 * sin(_t * 3.0) + 0.05 * sin(_t * 17.0))
		GFX_ELEMENTAL:
			# a run cycle (~1.6 strides a second), leaning into the run
			var ph := _t * 10.0
			(_limbs["hips"] as Node3D).position.y = 0.82 + 0.04 * absf(sin(ph))
			(_limbs["hips"] as Node3D).rotation.x = -0.25
			for nm in ["L", "R"]:
				var sg := 1.0 if nm == "L" else -1.0
				(_limbs["thigh." + nm] as Node3D).rotation.x = 0.75 * sin(ph) * sg
				(_limbs["shin." + nm] as Node3D).rotation.x = 0.9 * maxf(-sin(ph + 0.6) * sg, 0.0) + 0.15
				(_limbs["arm." + nm] as Node3D).rotation.x = -0.8 * sin(ph) * sg
			for tg: Array in _tongues:
				var mi: MeshInstance3D = tg[0]
				var tp: float = float(tg[2]) + _t * 11.0
				mi.position = (tg[1] as Vector3) + Vector3(0.02 * sin(tp), 0.05 * (0.5 + 0.5 * sin(tp * 1.3)), 0.06)
				mi.scale = Vector3(1.0, 0.7 + 0.5 * absf(sin(tp)), 1.0)
			for i in _trail.size():
				var age := fmod(_t * 1.6 + float(i) / float(_trail.size()), 1.0)
				_trail[i].position = Vector3(0.12 * sin(float(i) * 2.3), 1.1 - 0.9 * age, 0.2 + 0.6 * age)
				_trail[i].scale = Vector3.ONE * (1.0 - age)
			shine = 2.6 * (0.85 + 0.15 * sin(_t * 23.0))
	if shine >= 0.0 and light != null and light.visible:
		light.light_energy = shine


## Drain Life flows to `at`.
func flow_to(at: Vector3) -> void:
	set_instance_shader_parameter(&"goal", transform.affine_inverse() * at)


# The parts move by themselves; only what has an end is told its age, and only a light that is on trembles.
func _drive_parts() -> void:
	var ends := BURST.has(graphic)
	if ends or graphic == GFX_BLOOD_HIT or graphic == GFX_SPURT or (graphic == GFX_INFERNO and _t < YOUNG + 0.1):
		set_instance_shader_parameter(&"age", _t)
	if light == null or not light.visible:
		return
	var energy: float = _lamp[1]
	if ends:
		light.light_energy = energy * maxf(1.0 - _t / float(BURST[graphic][0]), 0.0)
	elif FLICKER.has(graphic):
		var f: Array = FLICKER[graphic]
		light.light_energy = energy * (1.0 - float(f[0]) + float(f[0]) * sin(_t * float(f[1])))
	else:
		light.light_energy = energy * (1.0 + 0.12 * sin(_t * 31.0) + 0.06 * sin(_t * 53.0))
