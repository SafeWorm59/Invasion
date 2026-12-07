extends SceneTree

const Map := preload("res://scenes/lungs_map.gd")

class LungsTestWorld extends Node2D:
	const LungsMap := preload("res://scenes/lungs_map.gd")

	func minimap_bounds() -> Rect2:
		return LungsMap.bounds()

	func is_valid_navigation_position(point: Vector2, clearance: float = 0.0) -> bool:
		return LungsMap.walkable(point, clearance)

var _failures: PackedStringArray = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var session := root.get_node_or_null("MultiplayerSession")
	if is_instance_valid(session):
		session.set("is_session_active", false)

	var world := LungsTestWorld.new()
	root.add_child(world)
	current_scene = world

	var packed := load("res://scenes/minion.tscn") as PackedScene
	var minion := packed.instantiate() as CharacterBody2D
	minion.position = Map.chamber_center(0)
	world.add_child(minion)
	minion.set_physics_process(false)

	await physics_frame

	for i in range(Map.chamber_count()):
		var center := Map.chamber_center(i)
		_expect(bool(minion.call("_is_inside_navigation_area", center)), "Rejected chamber center %d" % i)

	for i in range(Map.corridor_count()):
		var midpoint := (Map.corridor_a(i) + Map.corridor_b(i)) * 0.5
		_expect(bool(minion.call("_is_inside_navigation_area", midpoint)), "Rejected corridor midpoint %d" % i)

	var outside := Map.bounds().position - Vector2(500.0, 500.0)
	_expect(not bool(minion.call("_is_inside_navigation_area", outside)), "Accepted an outside-map position")

	var resolved: Vector2 = minion.call("find_clear_position", outside, 90.0, 10.0)
	_expect(Map.walkable(resolved, 12.0), "Clear-position search returned an invalid point")

	var center := Map.chamber_center(0)
	var found_boundary := false
	for offset in range(1, 2000):
		var point := center + Vector2(float(offset), 0.0)
		if Map.walkable(point, 12.0) and not Map.walkable(point + Vector2(2.0, 0.0), 12.0):
			minion.global_position = point
			minion.velocity = Vector2(120.0, 0.0)
			minion.call("_validate_anatomical_movement", world, 1.0 / 60.0)
			_expect(Map.walkable(point + minion.velocity / 60.0, 12.0), "Movement guard accepted invalid trajectory endpoint")
			found_boundary = true
			break

	_expect(found_boundary, "Could not locate a boundary test position")

	current_scene = null
	world.queue_free()
	await process_frame

	for failure in _failures:
		push_error(failure)

	if _failures.is_empty():
		print("LUNGS_NAVIGATION_TESTS=PASS")
		quit(0)
	else:
		print("LUNGS_NAVIGATION_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
