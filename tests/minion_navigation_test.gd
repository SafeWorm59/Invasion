extends SceneTree

class TestOwner extends Node2D:
	pass


class BoundedTestWorld extends Node2D:
	func minimap_bounds() -> Rect2:
		return Rect2(-100.0, -100.0, 200.0, 200.0)


var _failures: PackedStringArray = PackedStringArray()
var _test_scene: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var multiplayer_session := get_root().get_node_or_null("MultiplayerSession")
	if not is_instance_valid(multiplayer_session):
		push_error("Minion navigation test requires MultiplayerSession.")
		quit(1)
		return
	multiplayer_session.set("is_session_active", false)
	var minion_scene := load("res://scenes/minion.tscn") as PackedScene
	if minion_scene == null:
		push_error("Could not load minion scene for navigation test.")
		quit(1)
		return

	_test_scene = BoundedTestWorld.new()
	_test_scene.name = "MinionNavigationTest"
	get_root().add_child(_test_scene)
	current_scene = _test_scene

	var wall := StaticBody2D.new()
	wall.position = Vector2.ZERO
	var wall_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(80.0, 12.0)
	wall_shape.shape = rectangle
	wall.add_child(wall_shape)
	_test_scene.add_child(wall)

	var owner := TestOwner.new()
	owner.position = Vector2(0.0, -80.0)
	owner.add_to_group("virus_players")
	_test_scene.add_child(owner)

	var minion := minion_scene.instantiate() as CharacterBody2D
	_test_scene.add_child(minion)
	minion.global_position = Vector2(0.0, 80.0)
	minion.set("player", owner)
	minion.call("set_command", 0)
	await physics_frame

	var blocked_position := Vector2.ZERO
	var resolved_position: Vector2 = minion.call(
		"find_clear_position",
		blocked_position,
		60.0,
		15.0
	)
	_expect(
		resolved_position != blocked_position
			and bool(minion.call("_is_position_clear", resolved_position)),
		"Minion navigation did not resolve an obstructed target to a clear position."
	)
	var bounded_position: Vector2 = minion.call(
		"find_clear_position",
		Vector2(300.0, 80.0),
		60.0,
		15.0
	)
	_expect(
		bounded_position.is_equal_approx(Vector2(90.0, 80.0)),
		"Minion navigation did not keep its target inside playable bounds."
	)

	var formation_target: Vector2 = (
		owner.global_position + minion.get("formation_offset")
	)
	var initial_distance := minion.global_position.distance_to(formation_target)
	for _frame in range(300):
		await physics_frame
	var final_distance := minion.global_position.distance_to(formation_target)
	_expect(
		final_distance < initial_distance - 50.0,
		"Minion did not make sustained movement progress around a wall."
	)
	_expect(
		bool(minion.call("_is_position_clear", minion.global_position)),
		"Minion ended its navigation at obstructed position %s."
			% minion.global_position
	)

	current_scene = null
	_test_scene.queue_free()
	await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("MINION_NAVIGATION_TESTS=PASS")
		quit(0)
	else:
		print("MINION_NAVIGATION_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
