
@tool
extends Node2D

@onready var _perf_probe: Node = get_node_or_null("/root/PerformanceProbe")

@export var floor_path: NodePath = NodePath("../Floor")
@export var pocket_path: NodePath = NodePath("../Pocket1")

# Cell spacing and dimensions
@export var cell_spacing: float = 54.0
@export var min_cell_length: float = 42.0
@export var max_cell_length: float = 66.0
@export var cell_width: float = 24.0
@export var wall_offset: float = 5.0

# Appearance
@export var muscle_color: Color = Color("#F4A6C1")
@export var outline_color: Color = Color("#AD5478")
@export var nucleus_color: Color = Color("#AD5478")
@export_range(1.0, 20.0, 1.0) var outline_width: float = 4.0

@export_range(1.0, 20.0, 1.0) var corner_radius: float = 7.0
@export_range(4, 12, 1) var corner_segments: int = 6
@export_range(0.0, 0.4, 0.01) var nucleus_offset_amount: float = 0.18
@export var batched_renderer_enabled: bool = true

const DEBUG_FILL := 1
const DEBUG_OUTLINE := 2
const DEBUG_NUCLEI := 4
const DEBUG_ALL_COMPONENTS := DEBUG_FILL | DEBUG_OUTLINE | DEBUG_NUCLEI

var _debug_render_component_mask: int = DEBUG_ALL_COMPONENTS

var _cell_data: Array[Dictionary] = []
var _last_signature: String = ""
var _batched_fill_mesh := ArrayMesh.new()
var _batched_outline_mesh := ArrayMesh.new()
var _batched_nucleus_mesh := ArrayMesh.new()
var _batched_outline_points := PackedVector2Array()
var _batched_stats: Dictionary = {}


func _ready() -> void:
	set_process(Engine.is_editor_hint())
	_rebuild_cells()


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return

	var signature := _get_geometry_signature()
	if signature != _last_signature:
		_rebuild_cells()


func _get_geometry_signature() -> String:
	var floor_node := get_node_or_null(floor_path) as Polygon2D
	var pocket_node := get_node_or_null(pocket_path) as Polygon2D

	if floor_node == null or pocket_node == null:
		return ""

	return str(
		floor_node.polygon, floor_node.global_transform,
		pocket_node.polygon, pocket_node.global_transform,
		global_transform,
		cell_spacing, min_cell_length, max_cell_length,
		cell_width, wall_offset, outline_width,
		muscle_color, outline_color, nucleus_color,
		corner_radius, corner_segments, nucleus_offset_amount
	)


func _rebuild_cells() -> void:
	_cell_data.clear()

	var floor_node := get_node_or_null(floor_path) as Polygon2D
	var pocket_node := get_node_or_null(pocket_path) as Polygon2D

	if floor_node == null or pocket_node == null:
		_remember_editor_geometry_signature()
		_build_batched_mesh()
		queue_redraw()
		return

	if floor_node.polygon.size() < 3 or pocket_node.polygon.size() < 3:
		_remember_editor_geometry_signature()
		_build_batched_mesh()
		queue_redraw()
		return

	var floor_points := _get_local_points(floor_node)
	var pocket_points := _get_local_points(pocket_node)

	var merged_polygons := Geometry2D.merge_polygons(
		floor_points, pocket_points
	)

	if merged_polygons.is_empty():
		push_warning(
            "MuscleLining could not merge Floor and Pocket1. "
			+ "Check whether their polygons overlap or touch."
		)
		_remember_editor_geometry_signature()
		_build_batched_mesh()
		queue_redraw()
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 240619

	for outline: PackedVector2Array in merged_polygons:
		_add_cells_along_outline(outline, rng)

	_remember_editor_geometry_signature()
	_build_batched_mesh()
	queue_redraw()


func invalidate_geometry_cache() -> void:
	"""Call after intentionally changing source polygons, transforms, or lining exports at runtime."""
	_rebuild_cells()


func set_batched_renderer_enabled(enabled: bool) -> void:
	if batched_renderer_enabled == enabled:
		return
	batched_renderer_enabled = enabled
	queue_redraw()


func set_debug_render_component_mask(mask: int) -> void:
	if not OS.is_debug_build():
		return
	_debug_render_component_mask = mask & DEBUG_ALL_COMPONENTS
	queue_redraw()


func get_debug_render_component_mask() -> int:
	return _debug_render_component_mask


func get_batched_geometry_stats() -> Dictionary:
	return _batched_stats.duplicate()


func _remember_editor_geometry_signature() -> void:
	if Engine.is_editor_hint():
		_last_signature = _get_geometry_signature()


func _get_local_points(poly: Polygon2D) -> PackedVector2Array:
	var result := PackedVector2Array()

	for point: Vector2 in poly.polygon:
		result.append(to_local(poly.to_global(point)))

	return result


func _add_cells_along_outline(
	points: PackedVector2Array,
	rng: RandomNumberGenerator
) -> void:
	if points.size() < 3:
		return

	var signed_area := 0.0

	for i in range(points.size()):
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		signed_area += a.x * b.y - b.x * a.y

	var orientation := 1.0 if signed_area > 0.0 else -1.0

	# Every segment is divided into evenly sized slots.
	# Each cell fills its slot instead of choosing a random
	# length that can create a gap or excessive overlap.
	var spacing := maxf(
		cell_spacing,
		min_cell_length + 2.0
	)

	for i in range(points.size()):
		var start: Vector2 = points[i]
		var finish: Vector2 = points[(i + 1) % points.size()]
		var edge: Vector2 = finish - start
		var edge_length := edge.length()

		if edge_length < 1.0:
			continue

		var tangent := edge / edge_length
		var outward := Vector2(tangent.y, -tangent.x) * orientation

		var count := maxi(1, int(ceil(edge_length / spacing)))
		var slot_length := edge_length / float(count)

		for j in range(count):
			var center := (
				start
				+ tangent * ((float(j) + 0.5) * slot_length)
				+ outward * wall_offset
			)

			# Vary the length, but keep it inside its slot.
			var available_length := maxf(
				8.0,
				slot_length - 2.0
			)
			var upper_length := minf(
				max_cell_length,
				available_length
			)
			var lower_length := minf(
				min_cell_length,
				upper_length
			)

			var actual_length := rng.randf_range(
				lower_length,
				upper_length
			)

			var nucleus_offset := Vector2(
				rng.randf_range(
					-actual_length * nucleus_offset_amount,
					actual_length * nucleus_offset_amount
				),
				rng.randf_range(
					-cell_width * 0.12,
					cell_width * 0.12
				)
			)

			_cell_data.append({
				"center": center,
				"tangent": tangent,
				"length": actual_length,
				"width": cell_width,
				"nucleus_offset": nucleus_offset
			})


func _draw() -> void:
	if is_instance_valid(_perf_probe) and bool(_perf_probe.get("enabled")):
		var started := int(_perf_probe.call("begin_sample", &"muscle_lining_draw"))
		_draw_impl()
		_perf_probe.call("end_sample", &"muscle_lining_draw", started)
		return
	_draw_impl()


func _draw_impl() -> void:
	if batched_renderer_enabled and _batched_fill_mesh.get_surface_count() > 0:
		if (_debug_render_component_mask & DEBUG_FILL) != 0:
			draw_mesh(_batched_fill_mesh, null, Transform2D.IDENTITY, Color.WHITE)
		if (
			(_debug_render_component_mask & DEBUG_OUTLINE) != 0
			and _batched_outline_mesh.get_surface_count() > 0
		):
			draw_mesh(_batched_outline_mesh, null, Transform2D.IDENTITY, Color.WHITE)
		if (_debug_render_component_mask & DEBUG_NUCLEI) != 0:
			draw_mesh(_batched_nucleus_mesh, null, Transform2D.IDENTITY, Color.WHITE)
		return
	for cell: Dictionary in _cell_data:
		_draw_muscle_cell(
			cell["center"] as Vector2,
			cell["tangent"] as Vector2,
			float(cell["length"]),
			float(cell["width"]),
			cell["nucleus_offset"] as Vector2
		)


func _draw_muscle_cell(
	center: Vector2,
	tangent: Vector2,
	actual_length: float,
	actual_width: float,
	nucleus_offset: Vector2
) -> void:
	var geometry := _get_cell_shapes(center, tangent, actual_length, actual_width, nucleus_offset)
	var shape: PackedVector2Array = geometry["shape"]
	var nucleus: PackedVector2Array = geometry["nucleus"]
	draw_colored_polygon(shape, muscle_color)
	if not shape.is_empty():
		var outline_points := shape.duplicate()
		outline_points.append(shape[0])
		draw_polyline(outline_points, outline_color, outline_width, true)
	draw_colored_polygon(nucleus, nucleus_color)


func _get_cell_shapes(
	center: Vector2,
	tangent: Vector2,
	actual_length: float,
	actual_width: float,
	nucleus_offset: Vector2
) -> Dictionary:
	var normal := Vector2(-tangent.y, tangent.x)
	var half_length := actual_length * 0.5
	var half_width := actual_width * 0.5
	var radius := minf(
		corner_radius,
		minf(half_length, half_width)
	)

	var corner_centers: Array[Vector2] = [
		Vector2(half_length - radius, -half_width + radius),
		Vector2(half_length - radius, half_width - radius),
		Vector2(-half_length + radius, half_width - radius),
		Vector2(-half_length + radius, -half_width + radius)
	]

	var start_angles: Array[float] = [-90.0, 0.0, 90.0, 180.0]
	var shape := PackedVector2Array()

	for corner in range(4):
		var corner_center: Vector2 = corner_centers[corner]

		for segment in range(corner_segments + 1):
			var angle := deg_to_rad(
				start_angles[corner]
				+ 90.0 * float(segment) / float(corner_segments)
			)

			var local_point := corner_center + Vector2(
				cos(angle), sin(angle)
			) * radius

			shape.append(
				center
				+ tangent * local_point.x
				+ normal * local_point.y
			)

	# Nucleus
	var nucleus_center := (
		center
		+ tangent * nucleus_offset.x
		+ normal * nucleus_offset.y
	)

	var nucleus := PackedVector2Array()
	var nucleus_length := actual_length * 0.30
	var nucleus_width := actual_width * 0.34

	for i in range(13):
		var angle := TAU * float(i) / 12.0
		nucleus.append(
			nucleus_center
			+ tangent * cos(angle) * nucleus_length * 0.5
			+ normal * sin(angle) * nucleus_width * 0.5
		)

	return {"shape": shape, "nucleus": nucleus}


func _build_batched_mesh() -> void:
	if is_instance_valid(_perf_probe) and bool(_perf_probe.get("enabled")):
		var started := int(_perf_probe.call("begin_sample", &"muscle_lining_build"))
		_build_batched_mesh_impl()
		_perf_probe.call("end_sample", &"muscle_lining_build", started)
		return
	_build_batched_mesh_impl()


func _build_batched_mesh_impl() -> void:
	_batched_fill_mesh = ArrayMesh.new()
	_batched_outline_mesh = ArrayMesh.new()
	_batched_nucleus_mesh = ArrayMesh.new()
	_batched_outline_points = PackedVector2Array()
	var fill_vertices := PackedVector2Array()
	var fill_indices := PackedInt32Array()
	var fill_colors := PackedColorArray()
	var nucleus_vertices := PackedVector2Array()
	var nucleus_indices := PackedInt32Array()
	var nucleus_colors := PackedColorArray()
	var outline_vertices := PackedVector2Array()
	var outline_indices := PackedInt32Array()
	var outline_colors := PackedColorArray()
	var outline_point_count := 0
	var nucleus_point_count := 0

	for cell: Dictionary in _cell_data:
		var geometry := _get_cell_shapes(
			cell["center"] as Vector2,
			cell["tangent"] as Vector2,
			float(cell["length"]),
			float(cell["width"]),
			cell["nucleus_offset"] as Vector2
		)
		var shape: PackedVector2Array = geometry["shape"]
		var nucleus: PackedVector2Array = geometry["nucleus"]
		_append_polygon(fill_vertices, fill_indices, fill_colors, shape, muscle_color)
		_append_polygon(nucleus_vertices, nucleus_indices, nucleus_colors, nucleus, nucleus_color)
		_append_outline(shape, outline_vertices, outline_indices, outline_colors)
		outline_point_count += shape.size()
		nucleus_point_count += nucleus.size() - 1

	_add_mesh_surface(_batched_fill_mesh, fill_vertices, fill_indices, fill_colors)
	_add_mesh_surface(_batched_outline_mesh, outline_vertices, outline_indices, outline_colors)
	_add_mesh_surface(_batched_nucleus_mesh, nucleus_vertices, nucleus_indices, nucleus_colors)
	_batched_stats = {
		"cell_count": _cell_data.size(),
		"fill_vertex_count": fill_vertices.size(),
		"fill_triangle_count": fill_indices.size() / 3,
		"outline_point_count": outline_point_count,
		"outline_segment_count": outline_point_count,
		"outline_vertex_count": _batched_outline_points.size(),
		"outline_mesh_vertex_count": outline_vertices.size(),
		"outline_triangle_count": outline_indices.size() / 3,
		"nucleus_point_count": nucleus_point_count,
		"nucleus_vertex_count": nucleus_vertices.size(),
		"nucleus_triangle_count": nucleus_indices.size() / 3,
		"mesh_valid": (
			_batched_fill_mesh.get_surface_count() == 1
			and _batched_outline_mesh.get_surface_count() == 1
			and _batched_nucleus_mesh.get_surface_count() == 1
			and _batched_outline_points.size() == outline_point_count * 2
			and outline_indices.size() == outline_point_count * 18
		)
	}


func _append_polygon(
	vertices: PackedVector2Array,
	indices: PackedInt32Array,
	colors: PackedColorArray,
	polygon: PackedVector2Array,
	color: Color
) -> void:
	var base := vertices.size()
	vertices.append_array(polygon)
	for _point in polygon:
		colors.append(color)
	var local_indices := Geometry2D.triangulate_polygon(polygon)
	for index in local_indices:
		indices.append(base + index)


func _append_outline(
	shape: PackedVector2Array,
	vertices: PackedVector2Array,
	indices: PackedInt32Array,
	colors: PackedColorArray
) -> void:
	for i in range(shape.size()):
		var start: Vector2 = shape[i]
		var finish: Vector2 = shape[(i + 1) % shape.size()]
		_batched_outline_points.append(start)
		_batched_outline_points.append(finish)
		var edge := finish - start
		var edge_length := edge.length()
		if edge_length <= 0.001:
			continue
		var side := Vector2(-edge.y, edge.x) / edge_length
		var half_width := outline_width * 0.5
		var antialias_width := 1.0
		var start_positive := start + side * half_width
		var finish_positive := finish + side * half_width
		var start_negative := start - side * half_width
		var finish_negative := finish - side * half_width
		var transparent_outline := Color(outline_color.r, outline_color.g, outline_color.b, 0.0)
		_append_outline_quad(
			vertices, indices, colors,
			start_positive, finish_positive, finish_negative, start_negative,
			outline_color, outline_color, outline_color, outline_color
		)
		_append_outline_quad(
			vertices, indices, colors,
			start_positive, finish_positive,
			finish + side * (half_width + antialias_width),
			start + side * (half_width + antialias_width),
			outline_color, outline_color, transparent_outline, transparent_outline
		)
		_append_outline_quad(
			vertices, indices, colors,
			start_negative, finish_negative,
			finish - side * (half_width + antialias_width),
			start - side * (half_width + antialias_width),
			outline_color, outline_color, transparent_outline, transparent_outline
		)


func _append_outline_quad(
	vertices: PackedVector2Array,
	indices: PackedInt32Array,
	colors: PackedColorArray,
	a: Vector2,
	b: Vector2,
	c: Vector2,
	d: Vector2,
	color_a: Color,
	color_b: Color,
	color_c: Color,
	color_d: Color
) -> void:
	var base := vertices.size()
	vertices.append_array(PackedVector2Array([a, b, c, d]))
	colors.append_array(PackedColorArray([color_a, color_b, color_c, color_d]))
	indices.append_array(PackedInt32Array([
		base, base + 1, base + 2,
		base, base + 2, base + 3,
	]))


func _add_mesh_surface(
	mesh: ArrayMesh,
	vertices: PackedVector2Array,
	indices: PackedInt32Array,
	colors: PackedColorArray
) -> void:
	if vertices.is_empty() or indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var mesh_vertices := PackedVector3Array()
	for point in vertices:
		mesh_vertices.append(Vector3(point.x, point.y, 0.0))
	arrays[Mesh.ARRAY_VERTEX] = mesh_vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
