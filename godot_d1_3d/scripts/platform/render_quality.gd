extends RefCounted

## How finely the Definitive look's 3D picture is drawn, as a part of the screen's own resolution (plan item 88). The
## interface, the labels and the 2D sprites always have the full one. A phone has as many pixels as a PC and a tenth of its
## power. It starts at 0.7, half of the pixels, which on a hand-sized screen is hard to tell from 1.0, and then follows the
## time its graphics chip needs, so a weaker or a warm phone keeps its 60 frames. On the PC the player chooses (upscaler_3d.gd).

const STEPS: Array[float] = [0.5, 0.6, 0.7, 0.85, 1.0]
const PHONE_SCALE := 0.7
const TOO_SLOW_MS := 14.5    # of the 16.7 ms a frame has at 60
const ROOM_MS := 11.0        # a finer step must be expected to stay under it
const WINDOW_S := 1.0
const SLOW_WINDOWS := 2      # so many in a row, then a step down
const FAR_TOO_SLOW_MS := 18.0   # at once: a fight is over before one has waited (plan item 99)
const FAST_WINDOWS := 8      # and up
const SETTLE_S := 120.0      # after a step down, no step up for so long
# For a phone that does not tell its graphics chip's time (plan item 88, stage 5: a Doogee V20 at 10 frames a second stayed
# at 0.7 for good). A frame's length and the processor's part of it are known everywhere.
const MISSED_MS := 20.0      # a frame longer than this has missed the screen's 60
const FAR_MISSED_MS := 36.0  # not even 30
const PROCESSOR_PART := 0.8  # so much of the frame the processor's own: fewer pixels would not make it shorter

const BOTTOM_WINDOWS := 3    # not even 30 at the coarsest picture, so many in a row: a lower quality level

const FrameClock = preload("res://scripts/platform/frame_clock.gd")
const QualityLevel = preload("res://scripts/platform/quality_level.gd")
const Upscaler3D = preload("res://scripts/platform/upscaler_3d.gd")

## The one the layers share, so that the next level starts where this one was.
static var _shared: RefCounted = null

var scale := 1.0
var finest := 1.0            # the quality level's limit
var still_too_slow := Callable()
var last_ms := 0.0           # what the graphics chip needed for a frame in the last window
var _mobile := false
var _held := false
var _clock := 0.0
var _long: Array[float] = []
var _slow := 0
var _fast := 0
var _rest := 0.0
var _bottom := 0
var _patience := SETTLE_S
var _before_held := 1.0
var _frames: Array[float] = []
var _own: Array[float] = []


static func is_mobile() -> bool:
	return RenderingServer.get_current_rendering_method() == "mobile"


static func picture_scale(mobile: bool) -> float:
	return PHONE_SCALE if mobile else 1.0


static func shared() -> RefCounted:
	if _shared == null:
		_shared = new(is_mobile())
		_shared.still_too_slow = QualityLevel.too_slow
	return _shared


func _init(mobile: bool) -> void:
	_mobile = mobile
	scale = picture_scale(mobile)


## Every frame of play, by the layer that owns the 3D picture: measures, and gives it the resolution it should have.
static func follow(viewport: SubViewport, delta: float) -> void:
	var q := shared()
	if not is_mobile() or q._held or not viewport.is_inside_tree():
		return
	var views: Array[Viewport] = [viewport, viewport.get_parent().get_viewport(), viewport.get_tree().root]
	var clock := FrameClock.shared()
	clock.watch(views)
	q.set_finest(QualityLevel.value(&"finest"))
	q.note(delta, clock.gpu_ms(), clock.script_ms + clock.render_ms())
	fit(viewport)


## The size of the 3D picture for a screen of `view_px`; the display enlarges it. A picture that is drawn at half of the
## screen's lines gains nothing from being tone-mapped and smoothed at all of them, and a phone's memory pays for each.
static func picture_px(view_px: Vector2i) -> Vector2i:
	return Vector2i((Vector2(view_px) * float(QualityLevel.value(&"picture"))).ceil())


## The part of the screen's resolution the 3D picture has now.
static func part_now() -> float:
	return float(shared().scale) if is_mobile() or shared()._held else Upscaler3D.part()


## Draws the picture at `part` of the screen's resolution, by itself the one that is kept here.
static func fit(viewport: SubViewport, part := -1.0) -> void:
	if not is_mobile():
		Upscaler3D.dress(viewport, part if part > 0.0 else float(shared().scale) if shared()._held else -1.0)
		return
	var s := minf((part if part > 0.0 else float(shared().scale)) / float(QualityLevel.value(&"picture")), 1.0)
	if viewport.scaling_3d_scale != s:
		viewport.scaling_3d_scale = s


## The quality level's limit. With a wider one the picture starts again where a phone starts.
func set_finest(f: float) -> void:
	if not _mobile or f == finest:
		return
	scale = minf(PHONE_SCALE if f > finest else scale, f)
	finest = f
	_rest = 0.0
	_bottom = 0


## A measurement chooses the resolution itself.
func hold(s: float) -> void:
	if not _held:
		_before_held = scale
	_held = true
	scale = clampf(s, 0.25, 1.0)


## And gives it back.
func release() -> void:
	if _held:
		_held = false
		scale = _before_held


## Every frame of play: how long the graphics chip needed for all of it, 0 if the phone does not tell, and what the
## processor needed itself (the scripts and the renderer's work).
func note(delta: float, gpu_ms: float, own_ms := 0.0) -> void:
	if not _mobile or _held:
		return
	_clock += delta
	_rest = maxf(_rest - delta, 0.0)
	_long.append(gpu_ms)
	_frames.append(delta * 1000.0)
	_own.append(own_ms)
	if _clock < WINDOW_S:
		return
	var ms := _middle(_long)
	var frame := _middle(_frames)
	var own := _middle(_own)
	_clock = 0.0
	last_ms = ms
	var at := STEPS.find(scale)
	_bottom = _bottom + 1 if at == 0 and frame > FAR_MISSED_MS and own < frame * PROCESSOR_PART else 0
	if _bottom >= BOTTOM_WINDOWS:
		_bottom = 0
		if still_too_slow.is_valid():
			still_too_slow.call()
	if ms <= 0.0:
		_without_its_time(at, frame, own)
		return
	var finer := STEPS[at + 1] if at + 1 < STEPS.size() and STEPS[at + 1] <= finest else 0.0
	_slow = SLOW_WINDOWS if ms > FAR_TOO_SLOW_MS else _slow + 1 if ms > TOO_SLOW_MS else 0
	_fast = _fast + 1 if finer > 0.0 and _rest <= 0.0 and ms * finer * finer / (scale * scale) < ROOM_MS else 0
	if _slow >= SLOW_WINDOWS and at > 0:
		_step(STEPS[at - 1])
		_rest = SETTLE_S
	elif _fast >= FAST_WINDOWS:
		_step(finer)


func _middle(of: Array[float]) -> float:   # a single long frame says nothing
	of.sort()
	var m: float = of[of.size() / 2]
	of.clear()
	return m


# How much room there is cannot be known without the chip's time: up again only after a long good while, longer each time.
func _without_its_time(at: int, frame: float, own: float) -> void:
	var missed := frame > MISSED_MS and own < frame * PROCESSOR_PART
	_slow = SLOW_WINDOWS if missed and frame > FAR_MISSED_MS else _slow + 1 if missed else 0
	if _slow >= SLOW_WINDOWS and at > 0:
		_step(STEPS[at - 1])
		_rest = _patience
		_patience *= 2.0
	elif not missed and _rest <= 0.0 and frame <= MISSED_MS and scale < minf(PHONE_SCALE, finest):
		_step(STEPS[at + 1])


func _step(to: float) -> void:
	print("[quality] 3D picture %.2f -> %.2f of the screen" % [scale, to])
	scale = to
	_slow = 0
	_fast = 0
