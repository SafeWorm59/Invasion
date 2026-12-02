extends SceneTree

class TestVirus extends Node2D:
	var health: int = 10000
	var defeated: bool = false

	func take_damage(amount: int) -> void:
		health = maxi(health - amount, 0)
		defeated = health == 0


var _failures: PackedStringArray = PackedStringArray()
var _test_scene: Node2D
var _owner: TestVirus


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game_manager := get_root().get_node_or_null("GameManager")
	var session := get_root().get_node_or_null("MultiplayerSession")
	if not is_instance_valid(game_manager) or not is_instance_valid(session):
		push_error("Performance load test requires gameplay autoloads.")
		quit(1)
		return
	game_manager.set("gameplay_logging_enabled", false)
	session.set("is_session_active", false)

	_test_scene = Node2D.new()
	_test_scene.name = "PerformanceLoadTest"
	get_root().add_child(_test_scene)
	current_scene = _test_scene
	_owner = TestVirus.new()
	_owner.name = "PerformanceLoadVirus"
	_owner.add_to_group("player")
	_owner.add_to_group("virus_players")
	_test_scene.add_child(_owner)

	var level_scene := load("res://scenes/level5.tscn") as PackedScene
	var minion_scene := load("res://scenes/minion.tscn") as PackedScene
	if level_scene == null or minion_scene == null:
		push_error("Performance load test could not load Level 5 or minion scenes.")
		quit(1)
		return
	var level_five := level_scene.instantiate()
	_test_scene.add_child(level_five)
	await process_frame
	await process_frame

	for target_count in [1, 5, 10, 20]:
		while get_nodes_in_group("minions").size() < target_count:
			var minion := minion_scene.instantiate() as Node2D
			minion.position = Vector2(
				float(get_nodes_in_group("minions").size()) * 30.0,
				180.0
			)
			_test_scene.add_child(minion)
			minion.set("player", _owner)
		for _warmup in range(3):
			await physics_frame
		var frame_time_start_usec := Time.get_ticks_usec()
		var physics_time_start := Performance.get_monitor(
			Performance.TIME_PHYSICS_PROCESS
		)
		for _frame in range(30):
			await physics_frame
		var actual_count := get_nodes_in_group("minions").size()
		var average_step_ms := (
			float(Time.get_ticks_usec() - frame_time_start_usec)
			/ 30.0 / 1000.0
		)
		var average_physics_ms := maxf(
			(
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
				- physics_time_start
			) * 1000.0 / 30.0,
			0.0
		)
		var memory_mib := (
			Performance.get_monitor(Performance.MEMORY_STATIC)
			/ (1024.0 * 1024.0)
		)
		_expect(
			actual_count == target_count,
			"Expected %d active minions; observed %d." % [
				target_count,
				actual_count,
			]
		)
		print(
			"HEADLESS_LOAD minions=%d average_step_ms=%.3f average_physics_ms=%.3f memory_mib=%.1f"
			% [
				actual_count,
				average_step_ms,
				average_physics_ms,
				memory_mib,
			]
		)

	var cell_scene := load("res://scenes/cell.tscn") as PackedScene
	var cell := cell_scene.instantiate() as Node2D
	cell.global_position = Vector2(5000.0, 5000.0)
	_test_scene.add_child(cell)
	for _event in range(4):
		cell.call("release_chemical_alert")
	await process_frame
	for _warmup in range(3):
		await physics_frame
	var signal_frame_time_start_usec := Time.get_ticks_usec()
	var signal_physics_time_start := Performance.get_monitor(
		Performance.TIME_PHYSICS_PROCESS
	)
	for _frame in range(30):
		await physics_frame
	var particle_count := get_nodes_in_group("cytokine_particles").size()
	var signal_average_step_ms := (
		float(Time.get_ticks_usec() - signal_frame_time_start_usec)
		/ 30.0 / 1000.0
	)
	var signal_average_physics_ms := maxf(
		(
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			- signal_physics_time_start
		) * 1000.0 / 30.0,
		0.0
	)
	_expect(
		particle_count == 96,
		"Four distinct chemical events did not retain all 24 particles per event."
	)
	print(
		"HEADLESS_SIGNAL_LOAD events=4 particles=%d average_step_ms=%.3f average_physics_ms=%.3f"
		% [
			particle_count,
			signal_average_step_ms,
			signal_average_physics_ms,
		]
	)
	print(
		"HEADLESS_LEVEL5_LOAD immune=%d host_cells=%d minions=%d particles=%d"
		% [
			get_nodes_in_group("immune_cells").size()
				+ get_nodes_in_group("nkt_cells").size(),
			get_nodes_in_group("host_cells").size(),
			get_nodes_in_group("minions").size(),
			particle_count,
		]
	)

	var music_manager := get_root().get_node_or_null("MusicManager")
	if is_instance_valid(music_manager):
		music_manager.call("_release_audio_resources")
		await create_timer(0.2).timeout
	for failure in _failures:
		push_error(failure)
	current_scene = null
	_test_scene.queue_free()
	await process_frame
	if _failures.is_empty():
		print("PERFORMANCE_LOAD_TESTS=PASS")
		quit(0)
	else:
		print("PERFORMANCE_LOAD_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
