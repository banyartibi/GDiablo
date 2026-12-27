extends RefCounted
# Explicit fallback fonts for Cinzel (the project theme font and the HUD's font), installed once.
#
# Cinzel has no ★ ✕ ✓ ⚡ ☠ ⛤ glyphs, and the HUD and menus use all of them. For a missing glyph
# Godot searches the system fonts through fontconfig, and it repeats that search on EVERY layout of
# the label: about 3 ms each on a machine with ~2,700 fonts, against 0.01 ms for plain text. HUD
# re-layouts paid it many times per frame (2026-12-02 probe: fights at ~11 fps). Fonts listed in the
# font's own `fallbacks` are checked before that search and cost nothing after their first use
# (measured: 3 ms -> 0.007 ms per layout).
#
# DejaVu Sans has every symbol above except ⛤ and the emoji (📜); the symbol and emoji fonts after it
# cover those where installed. A family that is not installed resolves to fontconfig's default font,
# which is harmless.

const FONT_PATH := "res://assets/fonts/Cinzel.ttf"
const FALLBACK_FAMILIES := ["DejaVu Sans", "Noto Sans Symbols2", "Symbola", "Noto Color Emoji"]

# Idempotent: the first call wins, later calls return at once.
static func install() -> void:
	var ui: Font = load(FONT_PATH)
	if ui == null or not ui.fallbacks.is_empty():
		return
	var chain: Array[Font] = []
	for family in FALLBACK_FAMILIES:
		var f := SystemFont.new()
		f.font_names = PackedStringArray([family])
		chain.append(f)
	ui.fallbacks = chain
