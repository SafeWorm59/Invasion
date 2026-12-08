extends SceneTree

const MuscleLining := preload("res://scenes/muscle_lining.gd")

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node2D.new()
	world.name = "World"

	var floor := Polygon2D.new()
	floor.name = "Floor"
	floor.polygon = _rectangle(0.0, 0.0, 180.0, 180.0)
	world.add_child(floor)

	var pocket := Polygon2D.new()
	pocket.name = "Pocket1"
	pocket.polygon = _rectangle(120.0, 120.0, 180.0, 180.0)
	world.add_child(pocket)

	var lining := Node2D.new()
	lining.name = "MuscleLining"
	lining.set_script(MuscleLining)
	world.add_child(lining)
	root.add_child(world)

	var initial_cells: Array = lining.get("_cell_data")
	var initial_cell_count := initial_cells.size()
	var editor_mode := Engine.is_editor_hint()
	_expect(initial_cell_count > 0, "Lining did not build its initial static geometry.")
	_expect(
		lining.is_processing() == editor_mode,
		"Lining process scheduling does not match editor/runtime mode."
	)
	_expect(
		str(lining.get("_last_signature")).is_empty() != editor_mode,
		"Geometry signature state does not match editor/runtime mode."
	)
	_expect(
		lining.has_method("set_batched_renderer_enabled"),
		"Lining must expose selectable original and batched renderers."
	)
	_expect(
		lining.has_method("get_batched_geometry_stats"),
		"Batched geometry needs inspectable parity statistics."
	)
	if lining.has_method("get_batched_geometry_stats"):
		var stats: Dictionary = lining.call("get_batched_geometry_stats")
		_expect(
			int(stats.get("cell_count", 0)) == initial_cell_count,
			"Batched geometry cell count differs from original cell data."
		)
		_expect(
			int(stats.get("outline_point_count", 0)) == initial_cell_count * 28,
			"Batched outlines do not retain every original rounded-cell vertex."
		)
		_expect(
			int(stats.get("outline_triangle_count", 0)) == initial_cell_count * 28 * 6,
			"Batched outline strokes must retain every segment with a bounded six-triangle antialias mesh."
		)
		_expect(
			int(stats.get("nucleus_point_count", 0)) == initial_cell_count * 12,
			"Batched nuclei do not retain the original twelve-segment shapes."
		)
		_expect(
			bool(stats.get("mesh_valid", false)),
			"Batched mesh failed to build."
		)
		_expect(
			int(stats.get("fill_vertex_count", 0)) == initial_cell_count * 28,
			"Batched fills do not retain the original 28-point cell shapes."
		)
	if lining.has_method("set_batched_renderer_enabled"):
		lining.call("set_batched_renderer_enabled", false)
		_expect(
			not bool(lining.get("batched_renderer_enabled")),
			"Original per-cell renderer cannot be selected for comparison."
		)
		lining.call("set_batched_renderer_enabled", true)
		_expect(
			bool(lining.get("batched_renderer_enabled")),
			"Batched renderer cannot be restored after comparison."
		)

	floor.polygon = _rectangle(0.0, 0.0, 600.0, 600.0)
	lining.call("_process", 1.0 / 60.0)
	if editor_mode:
		_expect(
			(lining.get("_cell_data") as Array).size() > initial_cell_count,
			"Editor geometry change did not rebuild the lining."
		)
		_expect(
			not str(lining.get("_last_signature")).is_empty(),
			"Editor process did not retain its geometry signature."
		)
	else:
		_expect(
			(lining.get("_cell_data") as Array).size() == initial_cell_count,
			"Runtime lining rebuilt implicitly after a geometry change without explicit invalidation."
		)
		_expect(
			str(lining.get("_last_signature")).is_empty(),
			"Runtime process constructed a geometry signature."
		)

	if lining.has_method("invalidate_geometry_cache"):
		lining.call("invalidate_geometry_cache")
		_expect(
			(lining.get("_cell_data") as Array).size() > initial_cell_count,
			"Explicit cache invalidation did not rebuild the lining after geometry changed."
		)
	else:
		_expect(false, "Runtime geometry changes need an explicit cache invalidation API.")

	var started_usec := Time.get_ticks_usec()
	for _iteration in range(10000):
		lining.call("_process", 1.0 / 60.0)
	var elapsed_usec := Time.get_ticks_usec() - started_usec
	print(
		"MUSCLE_LINING_RUNTIME_PROCESS_AVG_US=%.3f" % (float(elapsed_usec) / 10000.0)
	)

	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("MUSCLE_LINING_CACHE_TEST=PASS")
		quit(0)
	else:
		print("MUSCLE_LINING_CACHE_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)


func _rectangle(x: float, y: float, width: float, height: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(x, y),
		Vector2(x + width, y),
		Vector2(x + width, y + height),
		Vector2(x, y + height)
	])


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
