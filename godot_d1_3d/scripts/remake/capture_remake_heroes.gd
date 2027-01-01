extends SceneTree

# In-game capture of the Remake hero (plan 2026-12-06-remake-heroes, Task 15). Run through
# scripts/capture_remake_heroes.sh (engine libraries, save backup/restore, xvfb at 2560x1440), one save per process.
#
#   CAPTURE_SAVE=2          save slot to load
#   CAPTURE_OUT=<abs dir>   where the PNGs go (local only: the shots contain the game's own 1x art, Rule #12)
#   REMAKE_HERO_ANY_CLASS   read by the view (1 = the Warrior for any class)
#   REMAKE_HERO_CLASS=<0..5> read by the view: forces that class (0 Warrior, 1 Rogue .. 5 Barbarian), dev only
#   REMAKE_HERO_TRACE=1     the view logs [TRACE] when the animator passes the action key
#
# Loads the save, switches to the Definitive look, waits for the level to settle,
# shoots "stand" (full frame + a crop around the hero). On a dungeon level it then walks the hero to within ~3
# tiles of the nearest visible monster, shoots "monster", and measures the mean luminance of the hero's, the
# monster's and the floor's pixels (a sprite's pixels = those that differ from the same shot with it hidden).

const LUM_DIFF := 8.0 / 255.0   # a pixel is the sprite's when a channel differs by more than this

var ctrl = null
var bridge = null
var view = null
var phase := "boot"
var wait := 0.0
var frames_left := 0
var save_idx := 0
var out_dir := ""
var walk_left := 10.0
var walk_tick := 0.0
var mon_id := -1
var img_normal: Image = null
var img_no_hero: Image = null
var img_no_mon: Image = null
var hero_rect := Rect2i()
var mon_rect := Rect2i()
var feet := Vector2i.ZERO
var seen_actions := {}
var shot_attack := false

func _initialize() -> void:
	save_idx = int(OS.get_environment("CAPTURE_SAVE")) if OS.get_environment("CAPTURE_SAVE") != "" else 0
	out_dir = OS.get_environment("CAPTURE_OUT")
	if out_dir == "":
		print("[CAPTURE] FAIL: CAPTURE_OUT not set")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	ctrl = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(ctrl)

func _launch() -> bool:
	bridge = ctrl.diablo_bridge
	for attempt in range(6):
		if bridge.is_game_running():
			break
		bridge.menu_select_single_player()
		OS.delay_msec(1200)
		bridge.launch_hero_game(save_idx, 0, true)
		for i in range(40):
			OS.delay_msec(100)
			if bridge.is_game_running():
				break
	return bridge.is_game_running()

func _game_image() -> Image:
	return view.get_viewport().get_texture().get_image()

func _screen_rect(s: Sprite2D, img: Image) -> Rect2i:
	if s == null or s.texture == null:
		return Rect2i()
	var sz: Vector2 = s.texture.get_size()
	var top_left: Vector2 = s.offset - (sz * 0.5 if s.centered else Vector2.ZERO)
	var xf: Transform2D = s.get_global_transform_with_canvas()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in [Vector2(0, 0), Vector2(sz.x, 0), Vector2(0, sz.y), sz]:
		var q: Vector2 = xf * (top_left + c)
		lo = lo.min(q)
		hi = hi.max(q)
	var r := Rect2i(Vector2i(lo.floor()), Vector2i((hi - lo).ceil()))
	return r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))

func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

# Mean luminance of `normal`'s pixels in r that differ from `hidden` (the same view without the sprite).
func _sprite_lum(normal: Image, hidden: Image, r: Rect2i) -> Dictionary:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var a: Color = normal.get_pixel(x, y)
			var b: Color = hidden.get_pixel(x, y)
			if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > LUM_DIFF:
				sum += _lum(a)
				n += 1
	return {"mean": sum / float(n) if n > 0 else -1.0, "n": n}

func _patch_lum(img: Image, r: Rect2i) -> float:
	r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			sum += _lum(img.get_pixel(x, y))
			n += 1
	return sum / float(n) if n > 0 else -1.0

func _hero_screen_feet() -> Vector2i:
	return Vector2i(view.player_node.get_global_transform_with_canvas().origin)

func _shot(tag: String) -> void:
	var full: Image = root.get_texture().get_image()
	full.save_png("%s/remake_hero_s%d_%s.png" % [out_dir, save_idx, tag])
	var g: Image = _game_image()
	var f := _hero_screen_feet()
	var c := Rect2i(f.x - 240, f.y - 360, 480, 480).intersection(Rect2i(Vector2i.ZERO, g.get_size()))
	g.get_region(c).save_png("%s/remake_hero_s%d_%s_crop.png" % [out_dir, save_idx, tag])

func _log_state(tag: String) -> void:
	var p: Dictionary = bridge.get_player_continuous_pos()
	var host := "none"
	if view._remake_hero_host() != null:
		host = "town_layer"
	elif view.remake_atlas != null and view.remake_hero_slot >= 0:
		host = "atlas"
	print("[CAPTURE] %s save=%d level=%d dtype=%d class=%d gfx_num=%d hand_l=(%d,%d,%s) hand_r=(%d,%d,%s) action=%s host=%s player_sprite_visible=%s" % [
		tag, save_idx, bridge.get_current_level(), bridge.get_dungeon_type(), bridge.get_player_class(), int(p.get("gfx_num", -1)),
		int(p.get("hand_l_type", -1)), int(p.get("hand_l_idx", -1)), str(p.get("hand_l_2h", false)),
		int(p.get("hand_r_type", -1)), int(p.get("hand_r_idx", -1)), str(p.get("hand_r_2h", false)),
		str(p.get("action", "")), host, str(view.player_sprite != null and view.player_sprite.visible)])

func _nearest_monster() -> int:
	var p: Dictionary = bridge.get_player_continuous_pos()
	var hp := Vector2(float(p.get("pos_x", 0)), float(p.get("pos_y", 0)))
	var best := -1
	var best_d := INF
	for m in bridge.get_active_monsters_data():
		var id: int = int(m.get("id", -1))
		if id < 0 or not bool(m.get("is_alive", true)) or not bool(m.get("is_visible", true)):
			continue
		if not view.monster_nodes.has(id) or not is_instance_valid(view.monster_nodes[id]) or not view.monster_nodes[id].visible:
			continue
		var d: float = hp.distance_to(Vector2(float(m.get("pos_x", 0)), float(m.get("pos_y", 0))))
		if d < best_d:
			best_d = d
			best = id
	return best

func _monster_pos(id: int) -> Vector2:
	for m in bridge.get_active_monsters_data():
		if int(m.get("id", -1)) == id:
			return Vector2(float(m.get("pos_x", 0)), float(m.get("pos_y", 0)))
	return Vector2(-1, -1)

func _mon_sprite() -> Sprite2D:
	return view.monster_nodes[mon_id].get_node_or_null("Sprite") as Sprite2D

func _finish(code: int) -> void:
	print("[CAPTURE] done")
	quit(code)

func _process(delta: float) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	match phase:
		"boot":
			if ctrl.diablo_bridge == null or not ctrl.diablo_bridge.is_engine_ready():
				return false
			if not _launch():
				print("[CAPTURE] FAIL: game did not start")
				quit(1)
				return false
			view = ctrl.native_25d_instance
			phase = "settle"
			wait = 5.0
		"settle":
			if view.perf_process_usec == 0:
				return false
			wait -= delta
			if wait <= 0.0:
				view.set_art_style(view.ArtStyle.DEFINITIVE)
				phase = "build"
				wait = 6.0
		"build":
			wait -= delta
			if wait <= 0.0:
				_shot("stand")
				_log_state("stand")
				if bridge.get_current_level() == 0:
					print("[CAPTURE] town level: no brightness measurement")
					_finish(0)
					return false
				mon_id = _nearest_monster()
				if mon_id < 0:
					print("[CAPTURE] no visible monster on this level: no brightness measurement")
					_finish(0)
					return false
				phase = "walk"
				walk_left = 10.0
				walk_tick = 0.0
		"walk":
			walk_left -= delta
			walk_tick -= delta
			var mp: Vector2 = _monster_pos(mon_id)
			var p: Dictionary = bridge.get_player_continuous_pos()
			var hp := Vector2(float(p.get("pos_x", 0)), float(p.get("pos_y", 0)))
			if mp.x < 0.0 or hp.distance_to(mp) <= 3.5 or walk_left <= 0.0:
				print("[CAPTURE] walk end: distance=%.1f monster=%d left=%.1fs" % [hp.distance_to(mp), mon_id, walk_left])
				phase = "monster_settle"
				wait = 0.8
			elif walk_tick <= 0.0:
				walk_tick = 0.6
				var tgt := mp + (hp - mp).normalized() * 3.0   # three tiles short of the monster
				bridge.walk_to_tile(int(round(tgt.x)), int(round(tgt.y)))
		"monster_settle":
			wait -= delta
			if wait <= 0.0:
				_shot("monster")
				_log_state("monster")
				img_normal = _game_image()
				var ms := _mon_sprite()
				if ms == null or ms.texture == null or not view.player_sprite.visible:
					print("[CAPTURE] FAIL: no monster sprite or hero sprite to measure (hero drawn by another host?)")
					_finish(1)
					return false
				hero_rect = _screen_rect(view.player_sprite, img_normal)
				mon_rect = _screen_rect(ms, img_normal)
				feet = _hero_screen_feet()
				view.player_sprite.visible = false
				phase = "hide_hero"
				frames_left = 2
		"hide_hero":
			frames_left -= 1
			if frames_left <= 0:
				img_no_hero = _game_image()
				view.player_sprite.visible = true
				var ms2 := _mon_sprite()
				if ms2 != null:
					ms2.visible = false
				phase = "hide_mon"
				frames_left = 2
		"hide_mon":
			frames_left -= 1
			if frames_left <= 0:
				img_no_mon = _game_image()
				var ms3 := _mon_sprite()
				if ms3 != null:
					ms3.visible = true
				var h: Dictionary = _sprite_lum(img_normal, img_no_hero, hero_rect)
				var m: Dictionary = _sprite_lum(img_normal, img_no_mon, mon_rect)
				var fl: float = _patch_lum(img_no_hero, Rect2i(feet.x + 40, feet.y - 8, 32, 16))
				var hl: float = h["mean"]
				var ml: float = m["mean"]
				print("[CAPTURE] brightness hero=%.4f monster=%.4f floor=%.4f ratio_hero_monster=%.3f hero_px=%d monster_px=%d hero_rect=%s monster_rect=%s" % [
					hl, ml, fl, hl / ml if ml > 0.0 else -1.0, int(h["n"]), int(m["n"]), str(hero_rect), str(mon_rect)])
				if int(h["n"]) == 0 or int(m["n"]) == 0:
					print("[CAPTURE] WARN: a sprite changed no pixel when hidden (rect off screen or the view re-showed it)")
				phase = "attack"
				walk_left = 9.0
				walk_tick = 0.0
				shot_attack = false
		"attack":
			# Melee/ranged attack on the monster; the view's [TRACE] lines (REMAKE_HERO_TRACE=1) carry the action key.
			# Every distinct action the engine reports (attack, block, hit, spell) is logged once.
			walk_left -= delta
			walk_tick -= delta
			var pa: Dictionary = bridge.get_player_continuous_pos()
			var act := str(pa.get("action", ""))
			if not seen_actions.has(act):
				seen_actions[act] = true
				print("[CAPTURE] action seen: %s (frame %s of %s, action_frame %s)" % [act, str(pa.get("anim_frame", "?")), str(pa.get("num_frames", "?")), str(pa.get("action_frame", "?"))])
			if not shot_attack and act.to_lower().contains("attack"):
				shot_attack = true
				_shot("attack")
			if walk_tick <= 0.0:
				walk_tick = 0.5
				bridge.interact_with_monster(mon_id)
			if walk_left <= 0.0:
				print("[CAPTURE] attack phase end, actions seen: %s" % str(seen_actions.keys()))
				_finish(0)
	return false
