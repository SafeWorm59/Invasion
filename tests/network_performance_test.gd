extends SceneTree

class TestVirus extends Node2D:
	var health: int = 100
	var is_dead: bool = false


class TestThreat extends Node2D:
	var health: int = 100
	var defeated: bool = false
	var restrained: bool = true

	func take_damage(amount: int) -> void:
		health = maxi(health - amount, 0)
		defeated = health == 0

	func is_restrained() -> bool:
		return restrained and not defeated


var _failures: PackedStringArray = PackedStringArray()
var _test_root: Node2D
var _session: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_session = get_root().get_node_or_null("MultiplayerSession")
	if not is_instance_valid(_session):
		push_error("Network performance test requires MultiplayerSession.")
		quit(1)
		return

	_test_root = Node2D.new()
	_test_root.name = "NetworkPerformanceTest"
	get_root().add_child(_test_root)
	current_scene = _test_root

	_test_remote_player_interpolation()
	_test_compact_movement_packet_budget()
	_test_movement_loss_and_reordering()
	_test_snapshot_lifecycle_and_stale_state()
	_test_optional_diagnostics_overlay()
	await _test_ai_scan_cadence()
	await _test_defend_formation_scan_cadence()

	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print(
			"NETWORK_PERFORMANCE_TESTS=PASS "
			+ "player_updates=20Hz compact_movement=MTU_safe "
			+ "movement_loss_reordering=PASS interpolation=enabled "
			+ "AI_and_defend_squad_scans<=4Hz"
		)
		quit(0)
	else:
		print("NETWORK_PERFORMANCE_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _test_remote_player_interpolation() -> void:
	_session.set("is_session_active", false)
	_session.set("is_host", false)
	_session.set("_match_started", false)
	_session.set("_remote_position_targets", {})
	_session.set("_latest_player_position_sequences", {})
	var remote_player := Node2D.new()
	remote_player.name = "InterpolationProxy"
	_test_root.add_child(remote_player)
	_session.set("_player_nodes", {2: remote_player})

	_session.call(
		"_broadcast_player_position",
		2,
		1,
		Vector2.ZERO,
		true,
		{}
	)
	_session.call(
		"_broadcast_player_position",
		2,
		2,
		Vector2(100.0, 0.0),
		true,
		{}
	)
	_session.call(
		"_broadcast_player_position",
		2,
		2,
		Vector2(50.0, 0.0),
		true,
		{}
	)
	_expect(
		is_zero_approx(remote_player.global_position.x),
		"Remote position RPC teleported its proxy instead of setting an interpolation target."
	)
	_session.call("_process", 1.0 / 60.0)
	_expect(
		remote_player.global_position.x > 0.0
			and remote_player.global_position.x < 100.0,
		"Remote proxy did not move smoothly toward its authoritative position."
	)
	for _frame in range(120):
		_session.call("_process", 1.0 / 60.0)
	_expect(
		remote_player.global_position.distance_to(Vector2(100.0, 0.0)) < 0.01,
		"Remote proxy failed to converge on its latest authoritative position."
	)

	var local_player := Node2D.new()
	local_player.name = "LocalPlayerCorrection"
	_test_root.add_child(local_player)
	_session.set("_player_nodes", {1: local_player, 2: remote_player})
	_session.call(
		"_broadcast_player_position",
		1,
		1,
		Vector2(25.0, 15.0),
		true,
		{}
	)
	_expect(
		local_player.global_position == Vector2(25.0, 15.0),
		"Local predicted player did not retain immediate authoritative correction."
	)
	_session.call("_forget_player", 2)
	_expect(
		not _session.get("_remote_position_targets").has(2),
		"Removed peer retained an interpolation target."
	)
	remote_player.queue_free()
	local_player.queue_free()


func _test_compact_movement_packet_budget() -> void:
	var sync_ids := PackedInt32Array()
	var positions := PackedVector2Array()
	for index in range(33):
		sync_ids.append(index + 1)
		positions.append(Vector2(float(index * 17), float(index * -11)))
	var batches: Array = _session.call(
		"build_arena_movement_batches",
		sync_ids,
		positions,
		17
	)
	_expect(
		not batches.is_empty(),
		"Maximum arena movement data did not produce any packets."
	)
	var total_entities := 0
	var maximum_payload_bytes := 0
	var total_payload_bytes := 0
	for batch in batches:
		total_entities += (batch["ids"] as PackedInt32Array).size()
		var payload_bytes := int(batch.get("payload_bytes", 0))
		maximum_payload_bytes = maxi(maximum_payload_bytes, payload_bytes)
		total_payload_bytes += payload_bytes
		_expect(
			payload_bytes + 256 < 1392,
			"Movement payload plus protocol reserve exceeds the MTU."
		)
	_expect(
		total_entities == 33,
		"Maximum arena packet builder did not include all 33 entities."
	)
	_expect(
		maximum_payload_bytes <= 1000,
		"Compact movement payload exceeds its configured packet budget."
	)
	print(
		(
			"MOVEMENT_PAYLOAD entities=%d batches=%d max_args=%d "
		+ "estimated_wire_per_packet=%d interval_ms=50 "
			+ "estimated_worst_case_kib_per_second=%.2f"
		) % [
			total_entities,
			batches.size(),
			maximum_payload_bytes,
			maximum_payload_bytes + 256,
			float(
				(total_payload_bytes + batches.size() * 256) * 20
			) / 1024.0,
		]
	)
	var diagnostics: Dictionary = _session.call("get_performance_diagnostics")
	_expect(
		is_equal_approx(
			float(diagnostics.get("movement_interval_seconds", 0.0)),
			0.05
		),
		"Movement synchronization interval is not 50 ms."
	)


func _test_movement_loss_and_reordering() -> void:
	_session.set("_arena_nodes_by_sync_id", {})
	_session.set("_arena_entity_movement_sequences", {})
	_session.set("_arena_movement_targets", {})
	_session.set("_last_movement_received_msec", -1)
	var proxy := Node2D.new()
	proxy.name = "MovementLossProxy"
	_test_root.add_child(proxy)
	_session.set("_arena_nodes_by_sync_id", {44: proxy})

	_session.call(
		"_broadcast_arena_movement",
		PackedInt32Array([44]),
		PackedVector2Array([Vector2(100.0, 0.0)]),
		5,
		0,
		1
	)
	_session.call(
		"_broadcast_arena_movement",
		PackedInt32Array([44]),
		PackedVector2Array([Vector2(40.0, 0.0)]),
		4,
		0,
		1
	)
	_session.call(
		"_broadcast_arena_movement",
		PackedInt32Array([44]),
		PackedVector2Array([Vector2(50.0, 0.0)]),
		5,
		0,
		1
	)
	_expect(
		int(_session.get("_arena_entity_movement_sequences").get(44, 0)) == 5,
		"Duplicate or out-of-order movement rolled back the accepted sequence."
	)
	_expect(
		_session.get("_arena_movement_targets").get(44) == Vector2(100.0, 0.0),
		"Duplicate or out-of-order movement replaced the newest target."
	)
	_session.call("_update_arena_movement_positions", 0.1)
	_expect(
		proxy.global_position.x > 0.0 and proxy.global_position.x < 100.0,
		"Accepted movement target was not interpolated."
	)
	_session.call(
		"_broadcast_arena_movement",
		PackedInt32Array([44]),
		PackedVector2Array([Vector2(140.0, 0.0)]),
		7,
		0,
		1
	)
	_expect(
		int(_session.get("_arena_entity_movement_sequences").get(44, 0)) == 7
			and _session.get("_arena_nodes_by_sync_id").has(44),
		"Skipping a movement sequence removed the still-living entity."
	)
	_session.set("_arena_movement_targets", {})
	_session.set("_arena_nodes_by_sync_id", {})
	proxy.queue_free()


func _test_snapshot_lifecycle_and_stale_state() -> void:
	_session.set("_latest_applied_snapshot_generation", 0)
	_session.set("_latest_received_snapshot_generation", 0)
	_session.set("_arena_snapshot_staging", {})
	_session.set("_known_arena_snapshot_paths", {})
	_session.set("_known_arena_snapshot_ids_by_path", {})
	_session.set("_arena_nodes_by_sync_id", {})
	_session.set("_arena_entity_paths", {})
	_session.set("_arena_entity_lifecycle_sequences", {44: 2})
	var entity := Node2D.new()
	entity.name = "LifecycleProtectedEntity"
	_test_root.add_child(entity)
	_session.set("_arena_nodes_by_sync_id", {44: entity})
	_session.set("_arena_entity_paths", {44: "LifecycleProtectedEntity"})
	_session.set("_arena_sync_id_by_instance", {entity.get_instance_id(): 44})
	_session.set("_known_arena_snapshot_paths", {
		"LifecycleProtectedEntity": true
	})
	_session.set("_known_arena_snapshot_ids_by_path", {
		"LifecycleProtectedEntity": 44
	})

	var empty_snapshot: Array[Dictionary] = []
	_session.call(
		"_broadcast_arena_snapshot",
		empty_snapshot,
		200,
		0,
		1,
		1
	)
	_expect(
		is_instance_valid(entity) and not entity.is_queued_for_deletion(),
		"Snapshot captured before a reliable create removed the newer living entity."
	)

	_session.call("_broadcast_arena_entity_removed", 44, 3)
	await process_frame
	var stale_entry := {
		"sync_id": 44,
		"state_sequence": 0,
		"movement_sequence": 0,
		"path": "LifecycleProtectedEntity",
		"scene": "res://scenes/minion.tscn",
		"name": "LifecycleProtectedEntity",
		"position": Vector2(500.0, 0.0),
		"visible": true,
		"properties": {"owner_peer_id": 1},
	}
	var stale_snapshot: Array[Dictionary] = [stale_entry]
	_session.call(
		"_broadcast_arena_snapshot",
		stale_snapshot,
		201,
		0,
		1,
		1
	)
	await process_frame
	_expect(
		not is_instance_valid(
			_test_root.get_node_or_null("LifecycleProtectedEntity")
		),
		"Snapshot captured before a reliable remove recreated a deleted entity."
	)

	var fresh_entity := Node2D.new()
	fresh_entity.name = "StaleRecoveryProxy"
	fresh_entity.position = Vector2(85.0, 0.0)
	fresh_entity.visible = false
	_test_root.add_child(fresh_entity)
	_session.set("_arena_nodes_by_sync_id", {55: fresh_entity})
	_session.set("_arena_sync_id_by_instance", {
		fresh_entity.get_instance_id(): 55
	})
	_session.set("_arena_entity_movement_sequences", {55: 7})
	_session.set("_arena_entity_state_sequences", {55: 5})
	_session.set("_arena_snapshot_staging", {})
	_session.set("_latest_applied_snapshot_generation", 0)
	_session.set("_latest_received_snapshot_generation", 0)
	var stale_state_snapshot: Array[Dictionary] = [{
		"sync_id": 55,
		"state_sequence": 4,
		"movement_sequence": 6,
		"path": "StaleRecoveryProxy",
		"scene": "",
		"name": "StaleRecoveryProxy",
		"position": Vector2.ZERO,
		"visible": true,
		"properties": {},
	}]
	_session.call(
		"_broadcast_arena_snapshot",
		stale_state_snapshot,
		1,
		0,
		1,
		0
	)
	_expect(
		fresh_entity.position == Vector2(85.0, 0.0)
			and not fresh_entity.visible,
		"Older recovery state overwrote newer movement or critical state."
	)
	_session.set("_arena_nodes_by_sync_id", {})
	_session.set("_arena_sync_id_by_instance", {})
	_session.set("_arena_movement_targets", {})
	fresh_entity.queue_free()


func _test_optional_diagnostics_overlay() -> void:
	var overlay_script := load(
		"res://scripts/network_diagnostics_overlay.gd"
	) as Script
	var mobile_controls_script := load(
		"res://scenes/mobile_controls.gd"
	) as Script
	_expect(
		overlay_script != null,
		"Could not load optional network diagnostics overlay."
	)
	_expect(
		mobile_controls_script != null,
		"Could not load mobile controls for toggle collision testing."
	)
	if overlay_script == null or mobile_controls_script == null:
		return

	var mobile_controls := mobile_controls_script.new() as Control
	_test_root.add_child(mobile_controls)
	await process_frame
	mobile_controls.set("enabled_for_preview", true)
	var overlay := overlay_script.new() as CanvasLayer
	overlay.set("mobile_toggle_enabled", true)
	_test_root.add_child(overlay)
	await process_frame
	var panel := overlay.get_child(0) as PanelContainer
	_expect(
		is_instance_valid(panel) and not panel.visible,
		"Performance diagnostics overlay is not disabled by default."
	)
	var mobile_toggle := overlay.get_node_or_null(
		"MobileDiagnosticsToggle"
	) as Button
	_expect(
		is_instance_valid(mobile_toggle) and mobile_toggle.visible,
		"Mobile-compatible diagnostics toggle was not created."
	)
	if is_instance_valid(mobile_toggle):
		var toggle_rect := Rect2(
			mobile_toggle.position,
			mobile_toggle.size
		).grow(8.0)
		for control_name in [
			"joystick",
			"infect",
			"follow",
			"capture",
			"defend",
		]:
			var control_rect: Rect2 = mobile_controls.call(
				"get_control_rect",
				control_name
			)
			_expect(
				not toggle_rect.intersects(control_rect),
				"Mobile diagnostics toggle overlaps the %s touch control."
				% control_name
			)
		mobile_toggle.pressed.emit()
		_expect(
			panel.visible,
			"Tapping the mobile diagnostics toggle did not open the overlay."
		)
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_F3
	toggle.pressed = true
	overlay.call("_unhandled_input", toggle)
	_expect(
		not panel.visible,
		"Desktop F3 did not close the diagnostics panel."
	)
	overlay.call("_unhandled_input", toggle)
	overlay.call("_process", 0.25)
	var label := panel.get_child(0) as Label
	_expect(
		panel.visible
			and label.text.contains("Physics:")
			and label.text.contains("Movement age:")
			and label.text.contains("Immune:")
			and label.text.contains("Minions:")
			and label.text.contains("Chemical:"),
		"F3 did not open diagnostics with required measurements."
	)
	overlay.queue_free()
	await process_frame


func _test_ai_scan_cadence() -> void:
	_session.set("is_session_active", false)
	var virus := TestVirus.new()
	virus.name = "ScanCadenceVirus"
	virus.position = Vector2(1000.0, 0.0)
	virus.add_to_group("player")
	virus.add_to_group("virus_players")
	_test_root.add_child(virus)

	var minion_scene := load("res://scenes/minion.tscn") as PackedScene
	var neutrophil_scene := load("res://scenes/neutrophil.tscn") as PackedScene
	_expect(
		minion_scene != null and neutrophil_scene != null,
		"Could not load minion and Neutrophil scenes for scan-cadence test."
	)
	if minion_scene == null or neutrophil_scene == null:
		return

	var minion := minion_scene.instantiate() as Node2D
	minion.name = "ScanCadenceMinion"
	minion.set("owner_peer_id", 1)
	minion.global_position = Vector2(80.0, 0.0)
	_test_root.add_child(minion)
	var neutrophil := neutrophil_scene.instantiate() as Node2D
	neutrophil.name = "ScanCadenceNeutrophil"
	neutrophil.global_position = Vector2.ZERO
	_test_root.add_child(neutrophil)
	await process_frame

	neutrophil.set("_minion_scan_timer", 0.0)
	neutrophil.set("_cached_minion_target", null)
	_expect(
		neutrophil.call("find_nearest_target") == minion,
		"Neutrophil did not acquire the nearby minion."
	)
	var scan_timer := float(neutrophil.get("_minion_scan_timer"))
	_expect(
		is_equal_approx(scan_timer, 0.25),
		"Neutrophil scan cache did not schedule its next scan at 0.25 seconds."
	)
	neutrophil.call("_physics_process", 0.05)
	_expect(
		is_equal_approx(float(neutrophil.get("_minion_scan_timer")), 0.20),
		"Neutrophil rescanned the minion group on consecutive physics frames."
	)
	_expect(
		neutrophil.call("find_nearest_target") == minion,
		"Neutrophil lost its still-valid cached minion target."
	)
	neutrophil.queue_free()
	minion.queue_free()
	virus.queue_free()
	await process_frame


func _test_defend_formation_scan_cadence() -> void:
	var minion_scene := load("res://scenes/minion.tscn") as PackedScene
	if minion_scene == null:
		return
	var virus := TestVirus.new()
	virus.name = "SlotCadenceVirus"
	virus.add_to_group("player")
	virus.add_to_group("virus_players")
	_test_root.add_child(virus)
	var first_minion := minion_scene.instantiate() as Node2D
	var second_minion := minion_scene.instantiate() as Node2D
	first_minion.name = "SlotCadenceMinionA"
	second_minion.name = "SlotCadenceMinionB"
	first_minion.set("owner_peer_id", 1)
	second_minion.set("owner_peer_id", 1)
	_test_root.add_child(first_minion)
	_test_root.add_child(second_minion)

	var threat := TestThreat.new()
	threat.name = "SlotCadenceThreat"
	threat.position = Vector2(200.0, 0.0)
	threat.add_to_group("immune_cells")
	_test_root.add_child(threat)
	await process_frame

	for minion in [first_minion, second_minion]:
		minion.call("set_command", 2, Vector2.ZERO)
		minion.set("_cached_defend_target", threat)
	first_minion.call("defend_position_behavior", 0.01)
	_expect(
		is_equal_approx(
			float(first_minion.get("_defend_slot_refresh_timer")),
			0.25
		),
		"Defend formation did not schedule its next squad refresh at 0.25 seconds."
	)
	first_minion.call("defend_position_behavior", 0.01)
	_expect(
		is_equal_approx(
			float(first_minion.get("_defend_slot_refresh_timer")),
			0.24
		),
		"Defend formation rebuilt its squad on consecutive physics frames."
	)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
