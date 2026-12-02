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
	await _test_virus_crosses_owned_minions(minion_scene, owner, minion)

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


func _test_virus_crosses_owned_minions(
	minion_scene: PackedScene,
	original_owner: Node2D,
	original_minion: Node2D
) -> void:
	original_owner.remove_from_group("virus_players")
	original_minion.set_physics_process(false)
	var player_scene := load("res://scenes/player.tscn") as PackedScene
	if player_scene == null:
		_failures.append("Could not load the Virus scene for collision tests.")
		return
	var virus := player_scene.instantiate() as CharacterBody2D
	virus.set_physics_process(false)
	virus.global_position = Vector2(0.0, 300.0)
	_test_scene.add_child(virus)

	var corridor_top := StaticBody2D.new()
	corridor_top.position = Vector2(120.0, 258.0)
	var top_shape := CollisionShape2D.new()
	var top_rectangle := RectangleShape2D.new()
	top_rectangle.size = Vector2(320.0, 12.0)
	top_shape.shape = top_rectangle
	corridor_top.add_child(top_shape)
	_test_scene.add_child(corridor_top)

	var corridor_bottom := StaticBody2D.new()
	corridor_bottom.position = Vector2(120.0, 342.0)
	var bottom_shape := CollisionShape2D.new()
	var bottom_rectangle := RectangleShape2D.new()
	bottom_rectangle.size = Vector2(320.0, 12.0)
	bottom_shape.shape = bottom_rectangle
	corridor_bottom.add_child(bottom_shape)
	_test_scene.add_child(corridor_bottom)

	var corridor_end := StaticBody2D.new()
	corridor_end.position = Vector2(240.0, 300.0)
	var end_shape := CollisionShape2D.new()
	var end_rectangle := RectangleShape2D.new()
	end_rectangle.size = Vector2(12.0, 96.0)
	end_shape.shape = end_rectangle
	corridor_end.add_child(end_shape)
	_test_scene.add_child(corridor_end)

	var capture_target := Node2D.new()
	capture_target.position = Vector2(500.0, 300.0)
	capture_target.add_to_group("immune_cells")
	_test_scene.add_child(capture_target)

	for target_count in [1, 5, 10, 20]:
		var minions: Array[Node2D] = []
		for index in range(target_count):
			var allied_minion := minion_scene.instantiate() as CharacterBody2D
			_test_scene.add_child(allied_minion)
			allied_minion.global_position = Vector2(
				40.0 + float(index) * 8.0,
				300.0
			)
			match index % 3:
				0:
					allied_minion.call("set_command", 0)
				1:
					allied_minion.call("set_command", 2, virus.global_position)
				2:
					allied_minion.call("set_capture_target", capture_target)
			minions.append(allied_minion)

		await physics_frame
		for allied_minion in minions:
			allied_minion.set_physics_process(false)
			_expect(
				(int(allied_minion.get("collision_layer")) & 2) != 0
					and (int(virus.collision_mask) & 2) == 0
					and (int(allied_minion.get("collision_mask")) & 1) != 0,
				"Virus/minion collision layers do not isolate allies while preserving walls."
			)
		for index in range(minions.size()):
			minions[index].global_position = Vector2(
				40.0 + float(index) * 8.0,
				300.0
			)
		virus.global_position = Vector2(0.0, 300.0)
		for _frame in range(60):
			virus.velocity = Vector2.RIGHT * 200.0
			virus.move_and_slide()
			await physics_frame
		_expect(
			virus.global_position.x > 150.0
				and virus.global_position.x < 240.0,
			"Virus was blocked by %d allied minions or ignored corridor walls (x=%.1f)."
				% [target_count, virus.global_position.x]
		)
		for allied_minion in minions:
			allied_minion.queue_free()
		await process_frame

	var cell_scene := load("res://scenes/cell.tscn") as PackedScene
	var cell := cell_scene.instantiate() as Node2D
	cell.global_position = Vector2(0.0, 300.0)
	_test_scene.add_child(cell)
	virus.global_position = cell.global_position
	virus.velocity = Vector2.ZERO
	virus.set_physics_process(true)
	for _settle_frame in range(10):
		await physics_frame
	_expect(
		bool(cell.get("player_nearby"))
			and cell.get("nearby_player") == virus,
		"Virus physics configuration broke host-cell area detection."
	)
	virus.call("perform_context_interaction")
	virus.call("finish_cell_transition")
	virus.call("perform_context_interaction")
	virus.call("finish_cell_transition")
	_expect(
		not bool(virus.get("inside_cell"))
			and bool(virus.visible)
			and bool(cell.get("replication_started")),
		"Virus could not enter/exit a host cell while preserving replication."
	)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
