extends SceneTree

const Map := preload("res://scenes/lungs_map.gd")

var _failures: PackedStringArray = PackedStringArray()
var _game_manager: Node
var _original_tutorial_progress: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var session := root.get_node_or_null("MultiplayerSession")
	if is_instance_valid(session):
		session.set("is_session_active", false)
	_game_manager = root.get_node_or_null("GameManager")
	if is_instance_valid(_game_manager):
		_original_tutorial_progress = _game_manager.get("completed_tutorial_levels").duplicate(true)
		var completed_tutorials: Dictionary = _original_tutorial_progress.duplicate(true)
		for level_id in range(1, 6):
			completed_tutorials[str(level_id)] = true
		_game_manager.set("completed_tutorial_levels", completed_tutorials)
	paused = false
	var level_scene := load("res://scenes/level5.tscn") as PackedScene
	var minion_scene := load("res://scenes/minion.tscn") as PackedScene
	var lungs := level_scene.instantiate() as Node2D
	lungs.name = "LungsMinionRoutingTest"
	root.add_child(lungs)
	current_scene = lungs
	await process_frame
	await process_frame

	var owner := Node2D.new()
	owner.add_to_group("virus_players")
	owner.global_position = Map.chamber_center(16)
	lungs.add_child(owner)
	var minion := minion_scene.instantiate() as CharacterBody2D
	minion.global_position = Map.chamber_center(9)
	lungs.add_child(minion)
	minion.set("player", owner)
	minion.call("set_command", 0)
	for _settle_frame in range(3):
		await physics_frame

	var route: PackedVector2Array = minion.get("_lungs_navigation_route")
	_expect(
		route.size() > 1,
		"A Level 5 minion did not cache a shared graph route around the lungs chambers."
	)
	var starting_distance := minion.global_position.distance_to(
		owner.global_position + minion.get("formation_offset")
	)
	for _frame in range(180):
		await physics_frame
	var final_distance := minion.global_position.distance_to(
		owner.global_position + minion.get("formation_offset")
	)
	_expect(
		final_distance < starting_distance - 100.0,
		"The graph-routed minion did not make sustained progress around chambers."
	)
	_expect(
		Map.walkable(minion.global_position, float(minion.get("minion_radius")) + 2.0),
		"A graph-routed minion ended outside the anatomically walkable area."
	)
	minion.global_position = Vector2(6000.0, 6000.0)
	minion.set("velocity", Vector2.RIGHT * float(minion.get("follow_speed")))
	await physics_frame
	_expect(
		minion.global_position == Vector2(6000.0, 6000.0)
			and (minion.get("velocity") as Vector2) == Vector2.ZERO,
		"An out-of-bounds minion moved or was teleported across anatomical walls."
	)
	await _test_host_cell_spawn()

	current_scene = null
	lungs.queue_free()
	await process_frame
	if is_instance_valid(_game_manager):
		_game_manager.set("completed_tutorial_levels", _original_tutorial_progress)
	var music_manager := root.get_node_or_null("MusicManager")
	if is_instance_valid(music_manager):
		music_manager.call("_release_audio_resources")
		await create_timer(0.5, true).timeout
		await process_frame
		await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("LUNGS_MINION_ROUTING_TESTS=PASS")
		quit(0)
	else:
		print("LUNGS_MINION_ROUTING_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _test_host_cell_spawn() -> void:
	var cell_scene := load("res://scenes/cell.tscn") as PackedScene
	var minion_scene := load("res://scenes/minion.tscn") as PackedScene
	var gameplay := get_first_node_in_group("lungs_gameplay")
	var boundary := current_scene.get_node_or_null("BoundaryWalls") as StaticBody2D
	_expect(
		is_instance_valid(boundary)
			and (boundary.collision_layer & 1) != 0
			and boundary.get_node_or_null("OutlineShape") is CollisionShape2D
			and (boundary.get_node("OutlineShape") as CollisionShape2D).shape
			is ConcavePolygonShape2D,
		"Level 5 did not create its physical anatomical boundary wall collider."
	)
	var probe := minion_scene.instantiate() as CharacterBody2D
	probe.global_position = Map.chamber_center(10)
	probe.set_physics_process(false)
	gameplay.add_child(probe)
	await physics_frame
	var physical_wall_probe := Map.chamber_center(10) + Vector2(462.0, 0.0)
	_expect(
		Map.walkable(physical_wall_probe, 0.0)
			and not Map.walkable(
				physical_wall_probe,
				float(probe.get("minion_radius")) + 2.0
			),
		"The wall-collision probe did not land inside the Level 5 edge-clearance band."
	)
	_expect(
		_has_physical_blocker(probe, physical_wall_probe),
		"The Level 5 physical wall collider did not block a minion-sized boundary overlap."
	)
	probe.queue_free()
	await process_frame

	var edge_cell := cell_scene.instantiate() as Node2D
	edge_cell.global_position = Map.chamber_center(10) + Vector2(430.0, 0.0)
	gameplay.add_child(edge_cell)
	var outward_preferred_spawn := edge_cell.global_position + Vector2(
		float(edge_cell.get("cell_radius")) + 25.0,
		0.0
	)
	_expect(
		not Map.walkable(
			outward_preferred_spawn,
			12.0
		),
		"The host-cell spawn fixture did not place its first preferred spawn across the alveolar wall."
	)
	edge_cell.call("spawn_minions")
	await process_frame

	var owned_minions: Array[Node2D] = []
	for node in get_nodes_in_group("minions"):
		if is_instance_valid(node) and node.get("source_cell") == edge_cell:
			owned_minions.append(node as Node2D)
	_expect(
		not owned_minions.is_empty(),
		"A host cell near the alveolar wall could not spawn into nearby walkable space."
	)
	for spawned in owned_minions:
		_expect(
			bool(spawned.call("_is_position_clear", spawned.global_position))
				and Map.walkable(
					spawned.global_position,
					float(spawned.get("minion_radius")) + 2.0
				),
			"A host cell activated a minion inside a wall or without clearance."
		)

	var invalid_cell := cell_scene.instantiate() as Node2D
	invalid_cell.global_position = Vector2(6000.0, 6000.0)
	gameplay.add_child(invalid_cell)
	invalid_cell.call("spawn_minions")
	await process_frame
	for node in get_nodes_in_group("minions"):
		if is_instance_valid(node) and node.get("source_cell") == invalid_cell:
			_failures.append("An invalid host cell activated an unsafe fallback spawn.")
	invalid_cell.queue_free()
	edge_cell.queue_free()
	await process_frame


func _has_physical_blocker(minion: CharacterBody2D, candidate: Vector2) -> bool:
	var collision_shape := minion.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null or collision_shape.shape == null:
		return false
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collision_shape.shape
	query.transform = Transform2D(0.0, candidate)
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = [minion.get_rid()]
	return not minion.get_world_2d().direct_space_state.intersect_shape(query, 8).is_empty()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
