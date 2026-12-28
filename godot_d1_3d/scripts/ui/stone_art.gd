extends RefCounted

## The pictures of the PC's stone HUD (plan item 145), drawn by tools/hud/. They are kept twice as large as they are shown at
## 1440p; each is brought once to the size this screen needs and then shown as it is, so that its edges are sharp on every screen.
## Static only. `k` is how much larger or smaller than at 1440p.

const RawImage = preload("res://scripts/platform/raw_image.gd")

const DIR := "res://assets/hud/stone/"
const WIDTH := 1660.0            # the bar with both orbs, and a little air
const SMALLEST := 0.62           # a window of 1280 x 720: under it nobody can read the letters
## Of the pictures that are stretched between their corners: how far a corner reaches, and how far it lies outside.
const CORNERS := {"frame": 30.0, "plaque": 24.0, "window": 60.0}
const OUTSIDE := {"frame": 9.0}
const FINER := {"slab": 1.0}     # quiet stone is kept as large as it is shown; all others twice as large

static var _files := {}          # name -> Image
static var _made := {}           # [name, size] -> Texture2D
static var _boxes := {}          # [name, k] -> StyleBoxTexture


static func scale_of(screen: Vector2) -> float:
	return minf(clampf(minf(screen.y / 1440.0, screen.x / WIDTH), SMALLEST, 3.0), maxf(screen.x / WIDTH, 0.3))


static func picture(name: String, k: float) -> Texture2D:
	if not _files.has(name):
		_files[name] = RawImage.load_image(DIR + name + ".png")
	var file: Image = _files[name]
	if file == null:
		return null
	var size := Vector2i((Vector2(file.get_size()) / float(FINER.get(name, 2.0)) * k).round())
	var key := [name, size]
	if not _made.has(key):
		if _made.size() > 40:            # somebody drags the edge of the window
			_made.clear()
			_boxes.clear()
		var img: Image = file.duplicate()
		if img.is_compressed():
			img.decompress()
		if img.get_size() != size:
			img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
		_made[key] = ImageTexture.create_from_image(img)
	return _made[key]


## A frame or a plate of any size: its corners as they are, the rest stretched between them.
static func nine(name: String, k: float) -> StyleBoxTexture:
	var key := [name, k]
	if not _boxes.has(key):
		var box := StyleBoxTexture.new()
		box.texture = picture(name, k)
		box.set_texture_margin_all(CORNERS[name] * k)
		box.set_expand_margin_all(float(OUTSIDE.get(name, 0.0)) * k)
		box.set_content_margin_all(0.0)
		_boxes[key] = box
	return _boxes[key]
