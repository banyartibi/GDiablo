extends RefCounted

## The engine makes 20 steps a second. All that a step brings used to be worked out in the frame that saw it, one of three at 60
## frames a second, and in a rough fight that one came late while the two after it had nothing to do (plan item 88). What nobody
## sees a sixtieth of a second later is a job here: one in each of the following frames.

var _jobs: Array[StringName] = []
var _due: Array[StringName] = []
var _stepped := false


func _init(jobs: Array[StringName]) -> void:
	_jobs = jobs


## The jobs of this frame. `now`: nothing may wait, as with another level or look.
func frame(step: bool, now: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	if now or (step and _stepped):       # frames as long as the steps: no frame to share with
		out.assign(_jobs)
		_due.clear()
	elif step:
		out.assign(_due)                 # late
		_due.assign(_jobs)
	elif not _due.is_empty():
		out.append(_due.pop_front())
	_stepped = step
	return out
