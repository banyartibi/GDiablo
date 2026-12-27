extends SceneTree

# Offscreen check of the shared character atlas (RemakeCharacterAtlas, plan Task 7). Fills an atlas with a LOD 0
# Warrior and LOD 1 stand-ins of every class in different actions, renders it, and writes to scratch/remake_heroes/
# (gitignored):
#   atlas_raw.png      the atlas texture as rendered (transparent background)
#   atlas_on_grey.png  the same over mid grey, region outlines in yellow, feet points in red
#   atlas_sprites.png  2D sprites showing their slots through apply_to_sprite() on a grey floor with a red cross
#                      at each sprite's position and a cyan one feet_lift px above it (where the feet must be)
# Needs a display (xvfb):
#   env -u WAYLAND_DISPLAY xvfb-run -a -s "-screen 0 1280x720x24" tools/godot4/godot4 --display-driver x11 \
#     --path godot_d1_3d --script res://scripts/remake/character/capture_character_atlas.gd

const RemakeCharacterAtlas = preload("res://scripts/remake/character/remake_character_atlas.gd")
const RemakeCharacter = preload("res://scripts/remake/character/remake_character.gd")
const RemakeGearState = preload("res://scripts/remake/character/remake_gear.gd")

const OUT_DIR := "res://../scratch/remake_heroes"
const FEET_LIFT := 16.0
const SETTLE_FRAMES := 30
const STAND_INS := [
	[1, "WALK", 0.3, 1], [2, "ATTACK", 0.45, 2], [3, "DEATH", 1.0, 3], [4, "SPELL", 0.5, 4],
	[5, "GOTHIT", 0.5, 5], [0, "BLOCK", 0.5, 6], [3, "RATTACK", 0.5, 7],
]


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("capture_character_atlas needs a display (run it under xvfb-run)")
		quit(2)
		return
	var atlas = RemakeCharacterAtlas.new()
	root.add_child(atlas)
	atlas.set_slot_px(256)
	var slots: Array[int] = []
	var states: Array[Dictionary] = []
	var hero: int = atlas.add(RemakeCharacter.new(0), 0)
	slots.append(hero)
	states.append(_state("ATTACK", 0.45, 1))
	for e: Array in STAND_INS:
		var c = RemakeCharacter.new(int(e[0]))
		var g := RemakeGearState.new()
		g.tier = int(e[3]) % 3
		c.set_gear(g)
		slots.append(atlas.add(c, 1))
		states.append(_state(str(e[1]), float(e[2]), int(e[3])))
	var hero2: int = atlas.add(RemakeCharacter.new(0), 0)
	slots.append(hero2)
	states.append(_state("DEATH", 1.0, 0))

	# 2D check: one sprite per slot on a grey floor
	var floor_rect := ColorRect.new()
	floor_rect.color = Color(0.35, 0.35, 0.35)
	floor_rect.size = Vector2(1280, 720)
	root.add_child(floor_rect)
	var marks: Array[Vector2] = []
	for i in slots.size():
		var spr := Sprite2D.new()
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var pos := Vector2(120.0 + 150.0 * float(i % 8), 260.0 + 300.0 * float(i / 8))
		spr.position = pos
		marks.append(pos)
		root.add_child(spr)
		var tex := AtlasTexture.new()
		atlas.apply_to_sprite(slots[i], spr, tex, FEET_LIFT, "feet_pad")
		spr.scale *= 1.8   # bigger than the engine's size for the check image
	for p in marks:
		_cross(p, Color(1, 0, 0))
		_cross(p - Vector2(0.0, FEET_LIFT * 1.8), Color(0, 1, 1))

	for f in SETTLE_FRAMES:
		for i in slots.size():
			atlas.drive(slots[i], 1.0 / 60.0, states[i])
		await process_frame
	await RenderingServer.frame_post_draw

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var img: Image = atlas.texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	_save(img, "atlas_raw.png")
	var grey := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	grey.fill(Color(0.5, 0.5, 0.5))
	grey.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	for s in slots:
		var r: Rect2 = atlas.region(s)
		_outline(grey, Rect2i(r), Color(1, 1, 0))
		var fp: Vector2 = r.position + atlas.feet_offset_px(s)
		for d in range(-4, 5):
			_px(grey, Vector2i(fp) + Vector2i(d, 0), Color(1, 0, 0))
			_px(grey, Vector2i(fp) + Vector2i(0, d), Color(1, 0, 0))
	_save(grey, "atlas_on_grey.png")
	var shot: Image = root.get_texture().get_image()
	_save(shot, "atlas_sprites.png")
	print("atlas %s, %d slots, slot_px %d" % [str(img.get_size()), slots.size(), atlas.slot_px()])
	atlas.dispose()
	quit(0)


func _state(action: String, t: float, dir: int) -> Dictionary:
	var frames := 16
	return {"action": action, "dir": dir, "anim_frame": int(t * float(frames - 1)), "num_frames": frames,
		"action_frame": 9, "tick_in_frame": 0, "ticks_per_frame": 1, "world": Vector3.ZERO, "town": false}


func _cross(p: Vector2, col: Color) -> void:
	for horiz in [true, false]:
		var line := ColorRect.new()
		line.color = col
		line.size = Vector2(13, 1) if horiz else Vector2(1, 13)
		line.position = p - (Vector2(6, 0) if horiz else Vector2(0, 6))
		line.z_index = 10
		root.add_child(line)


func _outline(img: Image, r: Rect2i, col: Color) -> void:
	for x in range(r.position.x, r.end.x):
		_px(img, Vector2i(x, r.position.y), col)
		_px(img, Vector2i(x, r.end.y - 1), col)
	for y in range(r.position.y, r.end.y):
		_px(img, Vector2i(r.position.x, y), col)
		_px(img, Vector2i(r.end.x - 1, y), col)


func _px(img: Image, p: Vector2i, col: Color) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
		img.set_pixelv(p, col)


func _save(img: Image, file: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file))
	var err := img.save_png(path)
	print("saved %s (%s)" % [path, error_string(err)])
