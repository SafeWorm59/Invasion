extends Node
## Debug-only low-overhead wall-time samples for gameplay callbacks.

var enabled: bool = false
var _samples: Dictionary = {}


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		_samples.clear()


func begin_sample(_tag: StringName) -> int:
	if not enabled:
		return -1
	return Time.get_ticks_usec()


func end_sample(tag: StringName, started_usec: int) -> void:
	if not enabled or started_usec < 0:
		return
	var values: Array = _samples.get(tag, [])
	values.append(float(maxi(0, Time.get_ticks_usec() - started_usec)))
	_samples[tag] = values


func consume_window() -> Dictionary:
	var result: Dictionary = {}
	for tag: StringName in _samples:
		var values: Array = _samples[tag]
		if values.is_empty():
			continue
		var sorted_values: Array = values.duplicate()
		sorted_values.sort()
		var total_usec := 0.0
		for sample: float in values:
			total_usec += sample
		var p95_index := clampi(ceili(float(sorted_values.size()) * 0.95) - 1, 0, sorted_values.size() - 1)
		result[String(tag)] = {
			"calls": values.size(),
			"total_ms": total_usec / 1000.0,
			"mean_us": total_usec / float(values.size()),
			"p95_us": float(sorted_values[p95_index])
		}
	_samples.clear()
	return result
