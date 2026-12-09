extends SceneTree

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var probe := root.get_node_or_null("PerformanceProbe")
	if not is_instance_valid(probe):
		push_error("Macrophage profiler test requires PerformanceProbe.")
		quit(1)
		return
	probe.call("set_enabled", true)

	var world := Node2D.new()
	world.name = "MacrophageProfilerTestWorld"
	root.add_child(world)
	current_scene = world
	var macrophage_scene := load("res://scenes/macrophage.tscn") as PackedScene
	var macrophage := macrophage_scene.instantiate() as CharacterBody2D
	world.add_child(macrophage)
	for _frame in range(8):
		await physics_frame

	var samples: Dictionary = probe.call("consume_window")
	for tag in [
		"macrophage_physics",
		"macrophage_membrane_update",
		"macrophage_restraint_scan",
		"macrophage_target_acquisition",
		"macrophage_move_and_slide",
	]:
		_expect(
			samples.has(tag) and int(samples[tag].get("calls", 0)) > 0,
			"Enabled profiler did not collect %s." % tag
		)

	probe.call("set_enabled", false)
	world.queue_free()
	await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("MACROPHAGE_PROFILER_TEST=PASS")
		quit(0)
	else:
		print("MACROPHAGE_PROFILER_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
