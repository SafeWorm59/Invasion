
extends StaticBody2D

@export var wall_thickness: float = 16.0
var _playable_polygons: Array[PackedVector2Array] = []

@onready var floor_polygon: Polygon2D = get_node("../Floor")
@onready var pocket_polygon: Polygon2D = get_node("../Pocket1")


func _ready() -> void:
	var floor_points := _get_global_points(floor_polygon)
	var pocket_points := _get_global_points(pocket_polygon)

	var merged_polygons := Geometry2D.merge_polygons(
		floor_points,
		pocket_points
	)

	if merged_polygons.is_empty():
		push_error("Could not merge Floor and Pocket1.")
		return

	for child in get_children():
		child.queue_free()

	_playable_polygons = merged_polygons
	for outline in merged_polygons:
		_create_boundary(outline)


func _get_global_points(poly: Polygon2D) -> PackedVector2Array:
	var result := PackedVector2Array()

	for point in poly.polygon:
		result.append(to_local(poly.to_global(point)))

	return result


func _create_boundary(points: PackedVector2Array) -> void:
	for i in range(points.size()):
		var start_point := points[i]
		var end_point := points[(i + 1) % points.size()]
		var edge := end_point - start_point

		if edge.length() < 1.0:
			continue

		var wall := CollisionShape2D.new()
		var rectangle := RectangleShape2D.new()

		rectangle.size = Vector2(
			edge.length() + wall_thickness,
			wall_thickness
		)

		wall.shape = rectangle
		wall.position = (start_point + end_point) / 2.0
		wall.rotation = edge.angle()

		add_child(wall)


func is_inside_playable_area(world_position: Vector2) -> bool:
	var local_position := to_local(world_position)

	for polygon in _playable_polygons:
		if Geometry2D.is_point_in_polygon(local_position, polygon):
			return true

	return false
