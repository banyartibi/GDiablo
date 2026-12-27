extends RefCounted
# Frame-time statistics: median, tail percentiles, worst frame, and how many frames missed a budget.
# Used by the D1DE_PERF=1 report in native_25d_view.gd.
# Load it with preload(), not a class_name (the global class cache only learns new names after an
# editor scan).

var _ms := PackedFloat32Array()

func add(ms: float) -> void:
	_ms.append(ms)

func clear() -> void:
	_ms.clear()

func count() -> int:
	return _ms.size()

func total() -> float:
	var s := 0.0
	for v in _ms:
		s += v
	return s

# Nearest-rank percentile, p in 0..100. 0 frames -> 0.0.
func percentile(p: float) -> float:
	if _ms.is_empty():
		return 0.0
	var sorted := _ms.duplicate()
	sorted.sort()
	var rank := int(ceil(clampf(p, 0.0, 100.0) / 100.0 * float(sorted.size()))) - 1
	return sorted[clampi(rank, 0, sorted.size() - 1)]

func max_value() -> float:
	var m := 0.0
	for v in _ms:
		m = maxf(m, v)
	return m

func over(threshold_ms: float) -> int:
	var n := 0
	for v in _ms:
		if v > threshold_ms:
			n += 1
	return n

# "p50=6.9 p95=7.1 p99=12.4 max=48.0" style line, in milliseconds.
func summary() -> String:
	return "p50=%.2f p95=%.2f p99=%.2f max=%.2f" % [percentile(50.0), percentile(95.0), percentile(99.0), max_value()]
