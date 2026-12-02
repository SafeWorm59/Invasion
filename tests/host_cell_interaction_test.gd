extends SceneTree

var _failures: PackedStringArray = PackedStringArray()
var _test_scene: Node2D
var _session: Node
var _player: Node2D
var _hud: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_session = get_root().get_node_or_null("MultiplayerSession")
	var player_scene := load("res://scenes/player.tscn") as PackedScene
	var cell_scene := load("res://scenes/cell.tscn") as PackedScene
	var hud_scene := load("res://scenes/hud.tscn") as PackedScene
	if (
		not is_instance_valid(_session)
		or player_scene == null
		or cell_scene == null
		or hud_scene == null
	):
		push_error("Host-cell interaction test dependencies could not be loaded.")
		quit(1)
		return

	_session.set("is_session_active", false)
	_test_scene = Node2D.new()
	_test_scene.name = "HostCellInteractionTest"
	get_root().add_child(_test_scene)
	current_scene = _test_scene
	_player = player_scene.instantiate() as Node2D
	_player.add_to_group("virus_players")
	_player.global_position = Vector2.ZERO
	_test_scene.add_child(_player)
	_hud = hud_scene.instantiate()
	_test_scene.add_child(_hud)
	await process_frame

	var first_cell := _create_cell(cell_scene, Vector2.ZERO)
	first_cell.set("player_nearby", false)
	first_cell.set("nearby_player", null)
	for _settle_frame in range(10):
		await physics_frame
	_expect(
		bool(first_cell.get("player_nearby"))
			and first_cell.get("nearby_player") == _player,
		"Host-cell interaction area did not detect the Virus physics body."
	)
	_expect(
		String(_hud.call("_get_interaction_label", _player)) == "INFECT",
		"Mobile interaction did not show INFECT near an available host cell."
	)
	_player.call("perform_context_interaction")
	_expect(
		bool(_player.get("inside_cell"))
			and _player.get("host_cell") == first_cell
			and bool(first_cell.get("replication_started"))
			and bool(_player.get("is_transitioning"))
			and bool(_player.visible),
		"Player did not enter and start replication in an available host cell."
	)
	_expect(
		String(_hud.call("_get_interaction_label", _player)).is_empty(),
		"Mobile interaction offered an action during the entry transition."
	)
	_player.call("perform_context_interaction")
	_expect(
		_player.get("host_cell") == first_cell
			and bool(first_cell.get("infected"))
			and bool(first_cell.get("replication_started")),
		"Repeated interaction during entry changed the active host cell."
	)
	_player.call("finish_cell_transition")
	_expect(
		not bool(_player.visible)
			and String(_hud.call("_get_interaction_label", _player)) == "EXIT",
		"Single-player host-cell interaction did not offer manual EXIT."
	)
	var replication_remaining := float(first_cell.get("replication_remaining"))
	_player.call("perform_context_interaction")
	_expect(
		bool(_player.get("is_transitioning"))
			and String(_player.get("transition_type")) == "exit"
			and bool(first_cell.get("replication_started"))
			and is_equal_approx(
				float(first_cell.get("replication_remaining")),
				replication_remaining
			),
		"Manual exit interrupted the ongoing single-player replication."
	)
	_player.call("perform_context_interaction")
	_player.call("finish_cell_transition")
	_expect(
		not bool(_player.get("inside_cell"))
			and bool(_player.visible)
			and bool(first_cell.get("replication_started")),
		"Manual emergence did not restore the player while replication continued."
	)
	first_cell.call("_process", 8.1)
	_expect(
		bool(first_cell.get("bursting"))
			and _count_minions_owned_by(first_cell) >= 1
			and _count_minions_owned_by(first_cell) <= 2,
		"Replication after manual emergence did not complete and spawn one to two minions."
	)

	var second_cell := _create_cell(cell_scene, Vector2(400.0, 0.0))
	_player.global_position = second_cell.global_position
	second_cell.set("player_nearby", true)
	second_cell.set("nearby_player", _player)
	_player.call("perform_context_interaction")
	_player.call("finish_cell_transition")
	second_cell.call("_process", 8.1)
	_expect(
		bool(_player.get("inside_cell"))
			and bool(_player.get("is_transitioning"))
			and String(_player.get("transition_type")) == "exit",
		"Completed replication did not automatically start emergence."
	)
	_player.call("finish_cell_transition")
	_expect(
		not bool(_player.get("inside_cell"))
			and bool(_player.visible)
			and _player.get("host_cell") == null,
		"Automatic emergence did not restore the player to a usable state."
	)

	_test_interaction_gates()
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
		print("HOST_CELL_INTERACTION_TESTS=PASS")
		quit(0)
	else:
		print("HOST_CELL_INTERACTION_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _create_cell(cell_scene: PackedScene, position: Vector2) -> Node2D:
	var cell := cell_scene.instantiate() as Node2D
	cell.set_physics_process(false)
	_test_scene.add_child(cell)
	cell.global_position = position
	cell.set("player_nearby", true)
	cell.set("nearby_player", _player)
	return cell


func _count_minions_owned_by(cell: Node2D) -> int:
	var count := 0
	for minion in get_nodes_in_group("minions"):
		if minion.get("source_cell") == cell:
			count += 1
	return count


func _test_interaction_gates() -> void:
	var cell_scene := load("res://scenes/cell.tscn") as PackedScene
	var gated_cell := _create_cell(cell_scene, Vector2(800.0, 0.0))
	_player.global_position = gated_cell.global_position
	_session.set("is_session_active", true)
	_session.set("is_host", true)
	_session.set("_match_started", true)
	_session.set("_match_ready", false)
	_session.set("_global_paused", false)
	_session.set("_match_result", "")
	_session.set("_player_roles", {1: "virus"})
	_session.set("_player_nodes", {1: _player})
	_player.set_meta("network_peer_id", 1)
	_player.call("perform_context_interaction")
	_expect(
		not bool(_player.get("inside_cell")),
		"Host-cell interaction was accepted before multiplayer readiness."
	)
	_session.set("_match_ready", true)
	_session.set("_match_result", "virus")
	_player.call("perform_context_interaction")
	_expect(
		not bool(_player.get("inside_cell")),
		"Host-cell interaction was accepted after match completion."
	)
	_session.set("_match_result", "")
	_session.set("_match_started", true)
	_session.set("_match_ready", true)
	var multiplayer_exit_cell := _create_cell(cell_scene, Vector2(1200.0, 0.0))
	_player.global_position = multiplayer_exit_cell.global_position
	_expect(
		bool(multiplayer_exit_cell.call("try_enter", _player)),
		"Host Virus could not enter its multiplayer host cell."
	)
	_player.set("inside_cell", true)
	_player.set("host_cell", multiplayer_exit_cell)
	_player.call("start_cell_transition", "enter", _player.global_position, multiplayer_exit_cell.global_position)
	_player.call("finish_cell_transition")
	_expect(
		bool(_player.get("inside_cell"))
			and not bool(_player.visible)
			and bool(multiplayer_exit_cell.get("replication_started")),
		"Host Virus did not enter and begin replication in multiplayer."
	)
	var multiplayer_remaining := float(multiplayer_exit_cell.get("replication_remaining"))
	_player.call("perform_context_interaction")
	_expect(
		bool(_player.get("is_transitioning"))
			and String(_player.get("transition_type")) == "exit"
			and bool(multiplayer_exit_cell.get("replication_started"))
			and is_equal_approx(
				float(multiplayer_exit_cell.get("replication_remaining")),
				multiplayer_remaining
			),
		"Multiplayer manual exit did not preserve replication."
	)
	_player.call("finish_cell_transition")
	_expect(
		not bool(_player.get("inside_cell"))
			and bool(_player.visible)
			and bool(multiplayer_exit_cell.get("replication_started")),
		"Multiplayer manual exit did not restore Virus controls and visibility."
	)
	_session.set("is_session_active", false)
	_player.set_meta("network_peer_id", -1)

	paused = true
	_player.call("perform_context_interaction")
	paused = false
	_expect(
		not bool(_player.get("inside_cell")),
		"Host-cell interaction was accepted while the game was paused."
	)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
