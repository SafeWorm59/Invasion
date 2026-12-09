extends SceneTree

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node2D.new()
	world.name = "MacrophageOffscreenRenderTestWorld"
	root.add_child(world)
	current_scene = world
	var scene := load("res://scenes/macrophage.tscn") as PackedScene
	var macrophage := scene.instantiate() as Node2D
	world.add_child(macrophage)
	await process_frame

	macrophage.global_position = Vector2.ZERO
	_expect(
		bool(macrophage.call("_is_membrane_visible_on_screen")),
		"On-screen macrophage was classified as off-screen."
	)
	macrophage.global_position = Vector2(100000.0, 100000.0)
	_expect(
		not bool(macrophage.call("_is_membrane_visible_on_screen")),
		"Off-screen macrophage was classified as visible."
	)
	_expect(
		is_equal_approx(float(macrophage.call("_membrane_refresh_interval", true)), 0.033),
		"On-screen macrophage membrane cadence changed from 30 Hz."
	)
	_expect(
		is_equal_approx(float(macrophage.call("_membrane_refresh_interval", false)), 0.2),
		"Off-screen macrophage membrane cadence is not reduced to 5 Hz."
	)

	macrophage.queue_free()
	world.queue_free()
	await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("MACROPHAGE_OFFSCREEN_RENDER_TEST=PASS")
		quit(0)
	else:
		print("MACROPHAGE_OFFSCREEN_RENDER_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
