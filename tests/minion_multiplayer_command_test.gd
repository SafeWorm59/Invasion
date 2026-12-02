extends SceneTree

class TestVirus extends Node2D:
	var health: int = 100
	var is_dead: bool = false


class TestEnemy extends Node2D:
	var health: int = 100
	var defeated: bool = false
	var damage_events: int = 0
	var required_minions: int = 3
	var restraint_radius: float = 76.0
	var restrained: bool = false
	var approach_target: Node2D
	var approach_speed: float = 0.0
	var target: Node2D

	func take_damage(amount: int) -> void:
		if not restrained:
			return
		damage_events += 1
		health = maxi(health - amount, 0)
		defeated = health == 0

	func is_restrained() -> bool:
		return restrained and not defeated

	func update_restraint() -> void:
		var count := 0
		for node in get_tree().get_nodes_in_group("minions"):
			if (
				not is_instance_valid(node)
				or not node.has_method("is_contributing_to_restraint")
				or not node.is_contributing_to_restraint(self)
			):
				continue
			if global_position.distance_to(node.global_position) <= restraint_radius:
				count += 1
		restrained = count >= required_minions

	func _physics_process(delta: float) -> void:
		update_restraint()
		if is_instance_valid(approach_target) and approach_speed > 0.0:
			global_position += global_position.direction_to(
				approach_target.global_position
			) * approach_speed * delta


var _failures: PackedStringArray = PackedStringArray()
var _multiplayer_session: Node
var _game_manager: Node
var _minion_scene: PackedScene
var _cell_scene: PackedScene
var _neutrophil_scene: PackedScene
var _macrophage_scene: PackedScene
var _mobile_controls_script: Script
var _test_scene: Node2D
var _virus_one: TestVirus
var _virus_two: TestVirus
var _dendritic: TestVirus
var _minion_one: Node2D
var _minion_two: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_multiplayer_session = get_root().get_node_or_null("MultiplayerSession")
	_game_manager = get_root().get_node_or_null("GameManager")
	_minion_scene = load("res://scenes/minion.tscn") as PackedScene
	_cell_scene = load("res://scenes/cell.tscn") as PackedScene
	_neutrophil_scene = load("res://scenes/neutrophil.tscn") as PackedScene
	_macrophage_scene = load("res://scenes/macrophage.tscn") as PackedScene
	_mobile_controls_script = load("res://scenes/mobile_controls.gd") as Script
	if (
		not is_instance_valid(_multiplayer_session)
		or _minion_scene == null
		or _cell_scene == null
		or _neutrophil_scene == null
		or _macrophage_scene == null
		or _mobile_controls_script == null
	):
		push_error("Minion-command test requires MultiplayerSession and minion.tscn.")
		quit(1)
		return

	_test_scene = Node2D.new()
	_test_scene.name = "MinionCommandTestScene"
	get_root().add_child(_test_scene)
	current_scene = _test_scene
	_create_players()
	_configure_session()
	_minion_one = _create_minion(1, Vector2(-40.0, 0.0))
	_minion_two = _create_minion(2, Vector2(960.0, 0.0))

	await process_frame

	_test_host_virus_defend()
	_test_client_virus_defend()
	_test_minion_ownership()
	await _test_defend_tracks_owner()
	await _test_defend_threat_and_return()
	await _test_follow_command()
	await _test_capture_command()
	await _test_repeated_command_preserves_combat()
	await _test_mobile_touch_emits_command_once()
	_test_spawned_minions_inherit_command()
	await _test_immune_cells_can_engage_minions()
	_test_dendritic_command_rejection()
	_test_match_readiness_and_health_validation()
	_test_pause_and_match_completion_rejection()
	_test_single_player_behavior()
	await _test_disconnect_cleans_owned_minions()

	for failure in _failures:
		push_error(failure)
	current_scene = null
	_test_scene.queue_free()
	await process_frame
	if _failures.is_empty():
		print("MINION_MULTIPLAYER_COMMAND_TESTS=PASS")
		quit(0)
	else:
		print("MINION_MULTIPLAYER_COMMAND_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _configure_session() -> void:
	_multiplayer_session.set("is_session_active", true)
	_multiplayer_session.set("is_host", true)
	_multiplayer_session.set("_match_started", true)
	_multiplayer_session.set("_match_ready", true)
	_multiplayer_session.set("_global_paused", false)
	_multiplayer_session.set("_match_result", "")
	_multiplayer_session.set("_player_roles", {
		1: "virus",
		2: "virus",
		3: "dendritic",
	})
	_multiplayer_session.set("_player_nodes", {
		1: _virus_one,
		2: _virus_two,
		3: _dendritic,
	})
	_multiplayer_session.set("_player_health", {
		1: {"health": 100, "max_health": 100, "defeated": false},
		2: {"health": 100, "max_health": 100, "defeated": false},
		3: {"health": 100, "max_health": 100, "defeated": false},
	})


func _create_players() -> void:
	_virus_one = _create_player("VirusOne", Vector2.ZERO)
	_virus_two = _create_player("VirusTwo", Vector2(1000.0, 0.0))
	_dendritic = _create_player("Dendritic", Vector2(2000.0, 0.0))


func _create_player(player_name: String, position: Vector2) -> TestVirus:
	var player := TestVirus.new()
	player.name = player_name
	player.position = position
	player.add_to_group("player")
	player.add_to_group("virus_players")
	_test_scene.add_child(player)
	return player


func _create_minion(peer_id: int, position: Vector2) -> Node2D:
	var minion := _minion_scene.instantiate() as Node2D
	minion.set("owner_peer_id", peer_id)
	_test_scene.add_child(minion)
	minion.global_position = position
	return minion


func _test_host_virus_defend() -> void:
	_expect(
		_multiplayer_session.call("request_minion_command", "defend"),
		"Host Virus DEFEND request was rejected."
	)
	_expect(
		int(_minion_one.get("command_mode")) == 2
			and _minion_one.get("player") == _virus_one
			and _minion_one.get("defend_position") == _virus_one.global_position,
		"Host Virus DEFEND did not command its correctly owned minion."
	)
	_expect(
		int(_minion_two.get("command_mode")) == 0,
		"Host Virus DEFEND changed another Virus player's minion."
	)


func _test_client_virus_defend() -> void:
	_expect(
		_multiplayer_session.call(
			"_handle_minion_command_request",
			2,
			"defend"
		),
		"Connected Virus DEFEND request was rejected by the host handler."
	)
	_expect(
		int(_minion_two.get("command_mode")) == 2
			and _minion_two.get("defend_position") == _virus_two.global_position,
		"Connected Virus DEFEND did not protect its associated Virus."
	)


func _test_minion_ownership() -> void:
	_expect(
		_minion_one.get("player") == _virus_one
			and _minion_two.get("player") == _virus_two,
		"Minions did not resolve their explicit Virus owner."
	)


func _test_defend_tracks_owner() -> void:
	var original_position := _minion_one.global_position
	_virus_one.global_position = Vector2(75.0, 35.0)
	await _advance_physics(30)
	var formation_position: Vector2 = (
		_virus_one.global_position + _minion_one.get("formation_offset")
	)
	_expect(
		_minion_one.get("defend_position") == _virus_one.global_position
			and _minion_one.global_position.distance_to(formation_position)
				< original_position.distance_to(formation_position),
		"DEFEND did not follow its moving Virus owner."
	)
	_virus_one.global_position = Vector2.ZERO


func _test_defend_threat_and_return() -> void:
	_minion_one.global_position = Vector2(-40.0, 0.0)
	_minion_one.call("set_command", 2, _virus_one.global_position)
	var second_bodyguard := _create_minion(1, Vector2(-65.0, 24.0))
	var third_bodyguard: Node2D = null
	second_bodyguard.call("set_command", 2, _virus_one.global_position)
	var threat := TestEnemy.new()
	threat.name = "DefendThreat"
	threat.health = 10
	threat.global_position = Vector2(160.0, 0.0)
	threat.approach_target = _virus_one
	threat.approach_speed = 20.0
	threat.target = _virus_one
	threat.add_to_group("immune_cells")
	_test_scene.add_child(threat)
	var nearby_decoy := TestEnemy.new()
	nearby_decoy.name = "NearbyDecoy"
	nearby_decoy.global_position = Vector2(20.0, 0.0)
	nearby_decoy.add_to_group("immune_cells")
	_test_scene.add_child(nearby_decoy)
	var initial_distance := _minion_one.global_position.distance_to(
		threat.global_position
	)
	var threat_acquisition_frames := 0
	while (
		_minion_one.get("_cached_defend_target") != threat
		and threat_acquisition_frames < 30
	):
		await physics_frame
		threat_acquisition_frames += 1
	_expect(
		_minion_one.get("_cached_defend_target") == threat,
		"DEFEND did not prioritize the immune cell actively targeting its owner."
	)
	nearby_decoy.set("defeated", true)
	await _advance_physics(30)
	_expect(
		_minion_one.get("_cached_defend_target") == threat
			and int(_minion_one.get("command_mode")) == 2
			and _minion_one.global_position.distance_to(threat.global_position)
				< initial_distance,
		"DEFEND did not detect an approaching threat and move to intercept it."
	)
	await _advance_physics(45)
	_expect(
		int(threat.get("health")) == 10
			and int(threat.get("damage_events")) == 0
			and not bool(threat.get("restrained")),
		"DEFEND bypassed the three-minion collective restraint requirement."
	)
	third_bodyguard = _create_minion(1, Vector2(-90.0, -24.0))
	third_bodyguard.call("set_command", 2, _virus_one.global_position)
	var wait_frames := 0
	while (
		(
			int(threat.get("health")) > 0
			or _minion_one.get("_cached_defend_target") != null
		)
		and wait_frames < 150
	):
		await physics_frame
		wait_frames += 1
	_expect(
		int(threat.get("damage_events")) > 0
			and int(threat.get("health")) == 0
			and bool(threat.get("defeated")),
		"DEFEND did not damage a restrained enemy through authoritative combat."
	)
	_expect(
		_minion_two.get("_cached_defend_target") == null,
		"A defending minion acquired a threat outside its Virus owner's area."
	)
	var distance_from_formation := _minion_one.global_position.distance_to(
		_virus_one.global_position + _minion_one.get("formation_offset")
	)
	await _advance_physics(15)
	_expect(
		int(_minion_one.get("command_mode")) == 2
			and _minion_one.get("_cached_defend_target") == null
			and _minion_one.global_position.distance_to(
				_virus_one.global_position + _minion_one.get("formation_offset")
			) < distance_from_formation,
		"Minion did not return to its owner's defensive formation."
	)
	threat.queue_free()
	nearby_decoy.queue_free()
	second_bodyguard.queue_free()
	third_bodyguard.queue_free()


func _test_follow_command() -> void:
	var previous_position := _minion_two.global_position
	_virus_two.global_position = Vector2(1120.0, 0.0)
	_expect(
		_multiplayer_session.call(
			"_handle_minion_command_request",
			2,
			"follow"
		),
		"Connected Virus FOLLOW request was rejected."
	)
	await _advance_physics(30)
	var follow_target: Vector2 = (
		_virus_two.global_position + _minion_two.get("formation_offset")
	)
	_expect(
		int(_minion_two.get("command_mode")) == 0
			and _minion_two.global_position.distance_to(follow_target)
				< previous_position.distance_to(follow_target),
		"FOLLOW did not move the minion toward its moving owner."
	)


func _test_capture_command() -> void:
	var second_capture_minion := _create_minion(
		2, _minion_two.global_position + Vector2(0.0, 20.0)
	)
	var third_capture_minion := _create_minion(
		2, _minion_two.global_position + Vector2(0.0, -20.0)
	)
	var enemy := TestEnemy.new()
	enemy.name = "CommandTestEnemy"
	enemy.global_position = _minion_two.global_position + Vector2(20.0, 0.0)
	enemy.add_to_group("immune_cells")
	_test_scene.add_child(enemy)

	_expect(
		_multiplayer_session.call(
			"_handle_minion_command_request",
			2,
			"capture"
		),
		"Connected Virus CAPTURE request was rejected by the host handler."
	)
	_expect(
		_minion_two.get("capture_target") == enemy
			and int(_minion_two.get("command_mode")) == 1
			and _minion_one.get("capture_target") == null,
		"CAPTURE target selection was not host-side or crossed Virus ownership."
	)
	await _advance_physics(2)
	_expect(
		int(enemy.get("health")) < 100
			and int(enemy.get("damage_events")) > 0,
		"CAPTURE did not retain host-side damage after meeting its collective threshold."
	)
	var closer_enemy := TestEnemy.new()
	closer_enemy.name = "CloserCommandTestEnemy"
	closer_enemy.global_position = _minion_two.global_position + Vector2(4.0, 0.0)
	closer_enemy.add_to_group("immune_cells")
	_test_scene.add_child(closer_enemy)
	_minion_two.set("capture_attack_timer", 0.55)
	_expect(
		_multiplayer_session.call(
			"_handle_minion_command_request",
			2,
			"capture"
		)
		and _minion_two.get("capture_target") == enemy
		and is_equal_approx(
			float(_minion_two.get("capture_attack_timer")),
			0.55
		),
		"Repeated CAPTURE recalculated the target or reset the attack cooldown."
	)
	enemy.queue_free()
	closer_enemy.queue_free()
	second_capture_minion.queue_free()
	third_capture_minion.queue_free()


func _test_repeated_command_preserves_combat() -> void:
	_minion_one.call("set_command", 2, _virus_one.global_position)
	var cached_threat := TestEnemy.new()
	cached_threat.name = "RepeatedCommandThreat"
	cached_threat.global_position = _virus_one.global_position + Vector2(80.0, 0.0)
	cached_threat.add_to_group("immune_cells")
	_test_scene.add_child(cached_threat)
	_minion_one.set("_cached_defend_target", cached_threat)
	_minion_one.set("_defend_scan_timer", 0.7)
	_minion_one.set("capture_attack_timer", 0.6)
	_minion_one.call("set_command", 2, _virus_one.global_position)
	_expect(
		_minion_one.get("_cached_defend_target") == cached_threat
			and is_equal_approx(float(_minion_one.get("_defend_scan_timer")), 0.7)
			and is_equal_approx(float(_minion_one.get("capture_attack_timer")), 0.6),
		"Repeated DEFEND command reset active threat or combat timers."
	)

	var capture_target := TestEnemy.new()
	capture_target.name = "RepeatedCaptureTarget"
	capture_target.add_to_group("immune_cells")
	_test_scene.add_child(capture_target)
	_minion_two.call("set_capture_target", capture_target)
	_minion_two.set("capture_attack_timer", 0.55)
	_minion_two.call("set_capture_target", capture_target)
	_expect(
		is_equal_approx(float(_minion_two.get("capture_attack_timer")), 0.55),
		"Repeated CAPTURE assignment reset the attack cooldown."
	)
	cached_threat.queue_free()
	capture_target.queue_free()


func _test_mobile_touch_emits_command_once() -> void:
	var mobile_controls := _mobile_controls_script.new() as Control
	_test_scene.add_child(mobile_controls)
	mobile_controls.call(
		"configure_preview",
		_game_manager.call("get_mobile_control_layout")
	)
	var follow_button := Button.new()
	var capture_button := Button.new()
	var defend_button := Button.new()
	_test_scene.add_child(follow_button)
	_test_scene.add_child(capture_button)
	_test_scene.add_child(defend_button)
	var activation_count := [0]
	follow_button.pressed.connect(
		func() -> void:
			activation_count[0] += 1
	)
	mobile_controls.call(
		"bind_command_buttons",
		follow_button,
		capture_button,
		defend_button
	)
	await process_frame
	var control_rect: Rect2 = mobile_controls.call(
		"get_control_rect",
		"follow"
	)
	mobile_controls.call(
		"_begin_control_press",
		17,
		control_rect.get_center()
	)
	mobile_controls.call(
		"_finish_control_press",
		17,
		control_rect.get_center()
	)
	mobile_controls.call(
		"_finish_control_press",
		17,
		control_rect.get_center()
	)
	_expect(
		activation_count[0] == 1,
		"One mobile command tap emitted more than one command activation."
	)
	_expect(
		not bool(_game_manager.get("gameplay_logging_enabled")),
		"Verbose gameplay logging is enabled by default."
	)
	mobile_controls.queue_free()


func _test_spawned_minions_inherit_command() -> void:
	var peer_two_target := TestEnemy.new()
	peer_two_target.add_to_group("immune_cells")
	_test_scene.add_child(peer_two_target)
	_minion_two.call("set_capture_target", peer_two_target)
	var cell := _cell_scene.instantiate() as Node2D
	cell.name = "CommandInheritanceCell"
	cell.set("infected_by_peer_id", 1)
	_test_scene.add_child(cell)
	cell.call("spawn_minions")

	var inherited_count := 0
	for minion in _test_scene.get_children():
		if (
			not minion.is_in_group("minions")
			or int(minion.get("owner_peer_id")) != 1
			or minion.get("source_cell") != cell
		):
			continue
		inherited_count += 1
		_expect(
			int(minion.get("command_mode")) == 2
				and minion.get("player") == _virus_one,
			"A newly spawned minion did not inherit its owner's DEFEND command."
		)
	_expect(
		inherited_count > 0,
		"Cell replication did not create an owned minion for inheritance testing."
	)
	_expect(
		int(_minion_two.get("command_mode")) == 1
			and _minion_two.get("capture_target") == peer_two_target,
		"Peer 1's spawned minion command changed Peer 2's minions."
	)
	cell.queue_free()
	peer_two_target.queue_free()


func _test_immune_cells_can_engage_minions() -> void:
	var minion := _create_minion(1, Vector2(400.0, 0.0))
	var health_before := int(minion.get("health"))
	_multiplayer_session.set("is_host", false)
	minion.call("take_damage", 10)
	_multiplayer_session.set("is_host", true)
	_expect(
		int(minion.get("health")) == health_before,
		"Client-side minion combat damage was not rejected."
	)

	var neutrophil := _neutrophil_scene.instantiate() as Node2D
	neutrophil.global_position = Vector2(350.0, 0.0)
	_test_scene.add_child(neutrophil)
	neutrophil.set("target", neutrophil.call("find_nearest_target"))
	_expect(
		neutrophil.get("target") == minion
			and (int(minion.get("collision_layer")) & 2) != 0
			and (int(minion.get("collision_mask")) & 1) != 0
			and (int(neutrophil.get("collision_mask")) & 2) != 0,
		"Neutrophil could not select or physically collide with a defending minion."
	)
	await _advance_physics(30)
	_expect(
		int(minion.get("health")) == health_before - 10,
		"Neutrophil did not move into range and damage the defending minion."
	)
	neutrophil.queue_free()
	await physics_frame

	var macrophage := _macrophage_scene.instantiate() as Node2D
	macrophage.global_position = Vector2(350.0, 0.0)
	_test_scene.add_child(macrophage)
	macrophage.set("target", macrophage.call("find_nearest_target"))
	_expect(
		macrophage.get("target") == minion,
		"Macrophage did not select a defending minion as a valid target."
	)
	await _advance_physics(30)
	_expect(
		bool(minion.get("being_engulfed")),
		"Macrophage did not engage the selected defending minion."
	)
	macrophage.queue_free()


func _advance_physics(frame_count: int) -> void:
	for _frame in range(frame_count):
		await physics_frame


func _test_dendritic_command_rejection() -> void:
	_expect(
		not _multiplayer_session.call(
			"_handle_minion_command_request",
			3,
			"defend"
		),
		"Dendritic player was allowed to issue a viral minion command."
	)
	_expect(
		int(_minion_one.get("command_mode")) == 2,
		"Rejected Dendritic command changed a Virus minion's state."
	)


func _test_match_readiness_and_health_validation() -> void:
	_expect(
		not _multiplayer_session.call(
			"_handle_minion_command_request",
			99,
			"follow"
		),
		"Command from an unregistered peer was accepted."
	)

	_multiplayer_session.set("_match_ready", false)
	_expect(
		not _multiplayer_session.call("request_minion_command", "defend"),
		"Local minion command request was accepted before match readiness."
	)
	_expect(
		not _multiplayer_session.call(
			"_handle_minion_command_request",
			1,
			"follow"
		),
		"Minion command was accepted before match readiness."
	)
	_multiplayer_session.set("_match_ready", true)

	_virus_one.set("is_dead", true)
	_expect(
		not _multiplayer_session.call(
			"_handle_minion_command_request",
			1,
			"follow"
		),
		"Minion command was accepted from a defeated Virus."
	)
	_virus_one.set("is_dead", false)

	_multiplayer_session.set("_player_health", {
		1: {"health": 0, "max_health": 100, "defeated": true},
		2: {"health": 100, "max_health": 100, "defeated": false},
		3: {"health": 100, "max_health": 100, "defeated": false},
	})
	_expect(
		not _multiplayer_session.call(
			"_handle_minion_command_request",
			1,
			"follow"
		),
		"Minion command was accepted with zero authoritative player health."
	)
	_configure_session()


func _test_pause_and_match_completion_rejection() -> void:
	_multiplayer_session.set("_global_paused", true)
	_expect(
		not _multiplayer_session.call("request_minion_command", "defend"),
		"Local minion command request was accepted while the match was paused."
	)
	_expect(
		not _multiplayer_session.call(
			"_handle_minion_command_request",
			1,
			"follow"
		),
		"Minion command was accepted while the match was paused."
	)
	_multiplayer_session.set("_global_paused", false)

	_multiplayer_session.set("_match_result", "virus")
	_expect(
		not _multiplayer_session.call("request_minion_command", "defend"),
		"Local minion command request was accepted after match completion."
	)
	_expect(
		not _multiplayer_session.call(
			"_handle_minion_command_request",
			1,
			"follow"
		),
		"Minion command was accepted after match completion."
	)
	_multiplayer_session.set("_match_result", "")


func _test_single_player_behavior() -> void:
	_multiplayer_session.set("is_session_active", false)
	var minion := _minion_scene.instantiate() as Node2D
	_test_scene.add_child(minion)
	minion.global_position = Vector2(200.0, 0.0)

	_expect(
		minion.get("player") == _virus_one,
		"Single-player minion no longer resolves its existing player target."
	)
	minion.call("follow_player")
	_expect(
		(minion as CharacterBody2D).velocity.length() > 0.0,
		"Single-player minion FOLLOW behavior did not move toward its player."
	)
	minion.call("set_command", 2, _virus_one.global_position)
	_expect(
		int(minion.get("command_mode")) == 2
			and bool(minion.get("_defend_order_active")),
		"Single-player DEFEND command behavior was not preserved."
	)
	minion.queue_free()


func _test_disconnect_cleans_owned_minions() -> void:
	_configure_session()
	var disconnected_minion := _create_minion(1, Vector2(250.0, 0.0))
	_multiplayer_session.set(
		"_minion_commands_by_peer",
		{1: "defend", 2: "capture"}
	)
	_multiplayer_session.call("_forget_player", 1)
	await process_frame
	var commands: Dictionary = _multiplayer_session.get(
		"_minion_commands_by_peer"
	)
	_expect(
		not is_instance_valid(disconnected_minion)
			and not commands.has(1)
			and commands.get(2) == "capture",
		"Disconnect cleanup left owned minions or removed another Virus player's state."
	)
	_multiplayer_session.call("_clear_session")
	_expect(
		not bool(_multiplayer_session.get("is_session_active"))
			and not bool(_multiplayer_session.get("_match_started"))
			and (_multiplayer_session.get("_player_nodes") as Dictionary).is_empty()
			and (
				_multiplayer_session.get("_minion_commands_by_peer")
				as Dictionary
			).is_empty(),
		"Session teardown retained players or minion commands for a later match."
	)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
