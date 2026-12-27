extends SceneTree

# Plan item 104: GLSL leaves smoothstep() undefined when its first edge is not the smaller one, and the graphics driver of a
# Mali-G57 (Doogee V20) ended the app while it translated the shingles' smoothstep(1.0, 0.94, x). The other way round is
# 1.0 - smoothstep(0.94, 1.0, x), the same picture. Engine-free.

# drawn by that phone as they are (its picture tests, 2026-12-24): not touched without need
const DRAWN := ["remake_figure.gdshader"]

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _reversed(code: String) -> PackedStringArray:
	var out := PackedStringArray()
	for m in RegEx.create_from_string("smoothstep\\(\\s*(-?[0-9.]+)\\s*,\\s*(-?[0-9.]+)\\s*,").search_all(RegEx.create_from_string("//.*").sub(code, "", true)):
		if float(m.get_string(1)) >= float(m.get_string(2)):
			out.append(m.get_string())
	return out


func _init() -> void:
	_check(_reversed("a = smoothstep(1.0, 0.94, x); // smoothstep(1.0, 0.0, y)\nb = smoothstep(-0.35, -0.75, z);").size() == 2, "the search finds them")
	var seen := 0
	for file in DirAccess.get_files_at("res://shaders/remake"):
		if (file.ends_with(".gdshader") or file.ends_with(".gdshaderinc")) and file not in DRAWN:
			seen += 1
			var bad := _reversed(FileAccess.get_file_as_string("res://shaders/remake/" + file))
			_check(bad.is_empty(), "%s: %s" % [file, bad])
	_check(seen > 25, "%d programs looked at" % seen)
	# the straw's relief is what that phone cannot translate; it drew the straw without it
	var straw := FileAccess.get_file_as_string("res://shaders/remake/remake_thatch.gdshader")
	var phone := straw.find("#if CURRENT_RENDERER != RENDERER_MOBILE")
	_check(phone > 0 and straw.count("NORMAL_MAP") == 1 and straw.find("NORMAL_MAP") > phone and straw.find("#endif", phone) > straw.find("NORMAL_MAP"), "no relief on the straw on a phone")
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails else 0)
