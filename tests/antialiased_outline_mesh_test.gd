extends SceneTree

const OutlineMesh = preload("res://scripts/antialiased_outline_mesh.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	var color := Color(0.6, 0.3, 0.4, 0.25)

	var open := PackedVector2Array([
		Vector2(0, 0),
		Vector2(100, 0),
		Vector2(100, 100)
	])

	var closed := open.duplicate()
	closed.append(open[0])

	_check_mesh("OPEN_POLYLINE", OutlineMesh.build(open, 2.0, color), 2, true, color)
	_check_mesh("CLOSED_POLYLINE", OutlineMesh.build(closed, 2.0, color), 3, true, color)

	var repeated := PackedVector2Array([
		Vector2.ZERO,
		Vector2.ZERO,
		Vector2(100, 0)
	])

	_check_mesh("DUPLICATE_POINT", OutlineMesh.build(repeated, 2.0, color), 1, true, color)
	_check_mesh("NO_ANTIALIASING", OutlineMesh.build(open, 2.0, color, 0.0), 2, false, color)

	_check(
		OutlineMesh.build(PackedVector2Array(), 2.0, color).get_surface_count() == 0,
		"EMPTY_INPUT"
	)

	_check(
		OutlineMesh.build(open, 0.0, color).get_surface_count() == 0,
		"ZERO_WIDTH"
	)

	_check(
		OutlineMesh.build(PackedVector2Array([Vector2.ZERO, Vector2.ZERO]), 2.0, color).get_surface_count() == 0,
		"DEGENERATE_SEGMENT"
	)

	if _failures.is_empty():
		print("ANTIALIASED_OUTLINE_MESH_TEST=PASS")
		quit(0)
	else:
		for failure in _failures:
			printerr(failure)
		quit(1)


func _check_mesh(
	label: String,
	mesh: ArrayMesh,
	segments: int,
	antialiased: bool,
	expected_color: Color
) -> void:
	if mesh.get_surface_count() != 1:
		_check(false, label + "_SURFACE")
		return

	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]

	var expected_vertices := segments * (12 if antialiased else 4)
	var expected_indices := segments * (18 if antialiased else 6)

	_check(vertices.size() == expected_vertices, label + "_VERTICES")
	_check(indices.size() == expected_indices, label + "_INDICES")
	_check(colors.size() == vertices.size(), label + "_COLORS")

	var valid_indices := true
	for index in indices:
		if index < 0 or index >= vertices.size():
			valid_indices = false

	_check(valid_indices, label + "_INDEX_BOUNDS")

	var transparent_count := 0
	var original_count := 0

	for color in colors:
		if absf(color.a) <= 0.005:
			transparent_count += 1
		elif absf(color.a - expected_color.a) <= 0.005:
			original_count += 1

	_check(
		original_count == segments * (8 if antialiased else 4),
		label + "_ORIGINAL_ALPHA"
	)

	_check(
		transparent_count == segments * (4 if antialiased else 0),
		label + "_TRANSPARENT_EDGES"
	)


func _check(condition: bool, label: String) -> void:
	if condition:
		print(label + "=PASS")
	else:
		_failures.append(label + "=FAIL")
