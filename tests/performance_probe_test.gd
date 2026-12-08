extends SceneTree

const ProbeScript := preload("res://scripts/performance_probe.gd")

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var probe := ProbeScript.new()
	root.add_child(probe)
	probe.call("set_enabled", true)
	var first := int(probe.call("begin_sample", &"player"))
	await process_frame
	probe.call("end_sample", &"player", first)
	var second := int(probe.call("begin_sample", &"immune"))
	probe.call("end_sample", &"immune", second)
	var window: Dictionary = probe.call("consume_window")
	_expect(window.has("player"), "Player samples were not collected.")
	_expect(window.has("immune"), "Immune samples were not collected.")
	if window.has("player"):
		_expect(int(window["player"]["calls"]) == 1, "Player sample count is incorrect.")
		_expect(float(window["player"]["total_ms"]) >= 0.0, "Player duration is invalid.")
	_expect((probe.call("consume_window") as Dictionary).is_empty(), "Consumed samples were not reset.")
	probe.call("set_enabled", false)
	var disabled_start := int(probe.call("begin_sample", &"disabled"))
	probe.call("end_sample", &"disabled", disabled_start)
	_expect((probe.call("consume_window") as Dictionary).is_empty(), "Disabled probe collected samples.")
	probe.queue_free()
	await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("PERFORMANCE_PROBE_TEST=PASS")
		quit(0)
	else:
		print("PERFORMANCE_PROBE_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
