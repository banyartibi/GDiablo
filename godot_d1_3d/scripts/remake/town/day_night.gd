class_name RemakeDayNight
extends RefCounted

# Remake Town's day/night cycle (dark fantasy, roadmap + Town spec section 5). t01: 0 midnight, 0.25 dawn,
# 0.5 noon, 0.75 dusk, 1 = 0. Noon and dusk are the owner-approved style frames; night is cold moonlight
# that never goes black, with the windows at full glow. Values interpolate linearly between keyframes.

const DAY_SECONDS := 1200.0   # a full day in 20 minutes (spec default)

const KEYS := [
	{"t": 0.0, "dir": Vector3(0.45, 1.0, -0.35), "color": Color(0.55, 0.62, 0.85), "energy": 0.3,
		"ambient_color": Color(0.20, 0.24, 0.40), "ambient_energy": 0.42, "fog_color": Color(0.07, 0.08, 0.13),
		"window_glow": 4.5, "sky_top": Color(0.02, 0.03, 0.06), "sky_horizon": Color(0.06, 0.07, 0.12)},
	{"t": 0.25, "dir": Vector3(0.9, 0.24, -0.4), "color": Color(1.0, 0.62, 0.42), "energy": 1.2,
		"ambient_color": Color(0.45, 0.42, 0.50), "ambient_energy": 0.48, "fog_color": Color(0.30, 0.27, 0.30),
		"window_glow": 1.5, "sky_top": Color(0.20, 0.22, 0.32), "sky_horizon": Color(0.65, 0.42, 0.35)},
	{"t": 0.5, "dir": Vector3(-0.55, 1.6, 0.35), "color": Color(0.90, 0.92, 0.95), "energy": 0.8,
		"ambient_color": Color(0.62, 0.66, 0.68), "ambient_energy": 0.6, "fog_color": Color(0.40, 0.43, 0.42),
		"window_glow": 0.3, "sky_top": Color(0.20, 0.23, 0.27), "sky_horizon": Color(0.36, 0.37, 0.37)},
	{"t": 0.75, "dir": Vector3(-1.0, 0.24, 0.3), "color": Color(0.95, 0.38, 0.20), "energy": 1.7,
		"ambient_color": Color(0.30, 0.33, 0.50), "ambient_energy": 0.55, "fog_color": Color(0.20, 0.19, 0.28),
		"window_glow": 4.5, "sky_top": Color(0.05, 0.06, 0.11), "sky_horizon": Color(0.48, 0.16, 0.10)},
]

static func sun_at(t01: float) -> Dictionary:
	var t := fposmod(t01, 1.0)
	var n := KEYS.size()
	var i := n - 1
	for k in n:
		if float(KEYS[k]["t"]) <= t:
			i = k
	var a: Dictionary = KEYS[i]
	var b: Dictionary = KEYS[(i + 1) % n]
	var ta := float(a["t"])
	var tb := float(b["t"]) if i + 1 < n else 1.0
	var f := clampf((t - ta) / maxf(tb - ta, 1e-5), 0.0, 1.0)
	var out := {}
	for key in a:
		if key == "t":
			continue
		var va = a[key]
		var vb = b[key]
		if va is Vector3:
			out[key] = (va as Vector3).lerp(vb, f).normalized()
		elif va is Color:
			out[key] = (va as Color).lerp(vb, f)
		else:
			out[key] = lerpf(float(va), float(vb), f)
	return out

# "noon" / "dusk" / "night" / "midnight" / "dawn" / "morning" or a number 0..1; anything else: default.
static func parse_time(s: String, default_t: float) -> float:
	match s.strip_edges().to_lower():
		"midnight", "night":
			return 0.0
		"dawn":
			return 0.25
		"morning":
			return 0.32
		"noon", "day":
			return 0.5
		"evening":
			return 0.68
		"dusk":
			return 0.75
		"":
			return default_t
	if s.is_valid_float():
		return fposmod(s.to_float(), 1.0)
	return default_t

# REMAKE_TIME_OF_DAY fixes the time for dev captures (an environment variable, not a key: Rule #7).
static func fixed_time_from_env() -> float:
	var s := OS.get_environment("REMAKE_TIME_OF_DAY")
	return -1.0 if s == "" else parse_time(s, -1.0)
