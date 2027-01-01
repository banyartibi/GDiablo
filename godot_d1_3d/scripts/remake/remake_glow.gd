extends RefCounted

# "Engine HDR Glow" (Options, 0..3) for the Definitive 3D layers. Each layer renders with an environment of its own, which the
# main picture's glow (bridge_receiver.gd _apply_environment_glow) never reaches. Every layer names the glow its look was
# approved with; that is step 1. The other steps keep the option's own proportions: 0 none, 2 and 3 stronger.

const QualityLevel = preload("res://scripts/platform/quality_level.gd")

static var level := 1   # the option's step, for the layers built after a change

const INTENSITY_GAIN: Array[float] = [0.0, 1.0, 1.47, 1.93]   # bridge_receiver.gd glow_intensities over their 1x
const BLOOM_GAIN: Array[float] = [0.0, 1.0, 1.7, 2.6]         # and glow_blooms


## The glow of one layer at a step; intensity and bloom are the layer's own values at 1x.
static func apply(env: Environment, step: int, intensity: float, bloom: float) -> void:
	var s := clampi(step, 0, 3) if QualityLevel.value(&"glow") else 0
	env.glow_enabled = s > 0
	env.glow_intensity = intensity * INTENSITY_GAIN[s]
	env.glow_bloom = bloom * BLOOM_GAIN[s]
