extends RefCounted

const Map := preload("res://scenes/lungs_map.gd")
const GRAPH_CLEARANCE := 20.0
const SAMPLE_DISTANCE := 12.0

## [corridor index, chamber at endpoint A, chamber at endpoint B]. This is
## the explicit airway topology from lungs_map.gd; graph construction only
## checks the authored links instead of every possible point pair.
const AIRWAY_LINKS := [
	[0, 0, 1], [1, 1, 2], [2, 2, 3], [3, 2, 4],
	[4, 3, 5], [5, 3, 6], [6, 4, 7], [7, 4, 8],
	[8, 5, 9], [9, 5, 10], [10, 6, 11], [11, 6, 12],
	[12, 7, 13], [13, 7, 14], [14, 8, 15], [15, 8, 16],
]

var _graph := AStar2D.new()
var _initialized: bool = false


func build() -> void:
	if _initialized:
		return

	var points := PackedVector2Array()

	for i in range(Map.chamber_count()):
		points.append(Map.chamber_center(i))

	for i in range(Map.corridor_count()):
		points.append(Map.corridor_a(i))
		points.append(Map.corridor_b(i))

	for i in range(points.size()):
		if Map.walkable(points[i], GRAPH_CLEARANCE):
			_graph.add_point(i, points[i])

	for link in AIRWAY_LINKS:
		var corridor_index: int = int(link[0])
		var chamber_a: int = int(link[1])
		var chamber_b: int = int(link[2])
		var endpoint_a_id := Map.chamber_count() + corridor_index * 2
		var endpoint_b_id := endpoint_a_id + 1

		_connect_if_clear(chamber_a, endpoint_a_id)
		_connect_if_clear(endpoint_a_id, endpoint_b_id)
		_connect_if_clear(endpoint_b_id, chamber_b)

	_initialized = true


func _connect_if_clear(a_id: int, b_id: int) -> void:
	if not _graph.has_point(a_id) or not _graph.has_point(b_id):
		return
	var a := _graph.get_point_position(a_id)
	var b := _graph.get_point_position(b_id)
	if segment_is_clear(a, b, GRAPH_CLEARANCE):
		_graph.connect_points(a_id, b_id, true)


func segment_is_clear(
	a: Vector2,
	b: Vector2,
	clearance: float
) -> bool:
	var steps := maxi(
		1,
		ceili(a.distance_to(b) / SAMPLE_DISTANCE)
	)

	for i in range(steps + 1):
		var point := a.lerp(b, float(i) / float(steps))

		if not Map.walkable(point, clearance):
			return false

	return true


func _find_reachable_anchor(
	position: Vector2,
	clearance: float
) -> int:
	var candidates: Array[int] = []

	for id in _graph.get_point_ids():
		candidates.append(id)

	candidates.sort_custom(
		func(a: int, b: int) -> bool:
			return (
				position.distance_squared_to(_graph.get_point_position(a))
				< position.distance_squared_to(_graph.get_point_position(b))
			)
	)

	for id in candidates:
		if segment_is_clear(
			position,
			_graph.get_point_position(id),
			clearance
		):
			return id

	return -1


func find_route(
	start: Vector2,
	destination: Vector2,
	clearance: float
) -> PackedVector2Array:
	Map.record_navigation_route_request()
	build()

	if clearance > GRAPH_CLEARANCE:
		return PackedVector2Array()

	if not Map.walkable(start, clearance):
		return PackedVector2Array()

	if not Map.walkable(destination, clearance):
		return PackedVector2Array()

	if segment_is_clear(start, destination, clearance):
		return PackedVector2Array([destination])

	var start_id := _find_reachable_anchor(start, clearance)
	var end_id := _find_reachable_anchor(destination, clearance)

	if start_id < 0 or end_id < 0:
		return PackedVector2Array()

	var route := _graph.get_point_path(start_id, end_id)

	if route.is_empty():
		return route

	route.append(destination)

	return route


func node_count() -> int:
	build()
	return _graph.get_point_count()
