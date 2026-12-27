extends SceneTree

# The ground disc under the atlas hero is sized like a raster hero's, not from the ~190 world px slot.

const View = preload("res://scripts/native_25d_view.gd")

func _initialize() -> void:
	var failed := false
	var raster: float = View.ground_shadow_scale(120.0, false)   # a raster hero, 96..128 px tall
	var atlas: float = View.ground_shadow_scale(190.0, true)     # the atlas slot, however tall
	if atlas > View.ground_shadow_scale(128.0, false) + 0.001 or atlas < View.ground_shadow_scale(96.0, false) - 0.001:
		print("FAIL: atlas disc scale %f outside the raster hero range" % atlas)
		failed = true
	if not is_equal_approx(atlas, View.ground_shadow_scale(500.0, true)):
		print("FAIL: atlas disc scale must not depend on the slot height")
		failed = true
	if not is_equal_approx(View.ground_shadow_scale(190.0, false), 190.0 / View.GROUND_SHADOW_REF_H):
		print("FAIL: a raster sprite keeps the height-based scale")
		failed = true
	if raster <= 0.0:
		failed = true
	print("test_remake_ground_disc: %s" % ("FAIL" if failed else "OK"))
	quit(1 if failed else 0)
