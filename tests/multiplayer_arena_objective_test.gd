extends SceneTree

class TestVirus extends Node2D:
	var health: int = 100
	var max_health: int = 100
	var is_dead: bool = false
	var inside_cell: bool = false
	var is_transitioning: bool = false


var _failures: PackedStringArray = PackedStringArray()
var _arena_scene: PackedScene
var _virus: TestVirus
var _arena: Node2D
var _session: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_session = get_root().get_node_or_null("MultiplayerSession")
	if not is_instance_valid(_session):
		push_error("Multiplayer arena test requires MultiplayerSession.")
		quit(1)
		return
	_virus = TestVirus.new()
	_virus.name = "ArenaObjectiveTestVirus"
	_virus.add_to_group("player")
	_virus.add_to_group("virus_players")
	_virus.set_meta("network_peer_id", 1)
	get_root().add_child(_virus)
	_configure_session()
	_arena_scene = load("res://scenes/multiplayer_arena.tscn") as PackedScene
	if _arena_scene == null:
		push_error("Could not load the multiplayer arena scene.")
		quit(1)
		return
	_arena = _arena_scene.instantiate() as Node2D
	_arena.name = "ArenaObjectiveTest"
	get_root().add_child(_arena)
	current_scene = _arena
	await process_frame
	_session.set("_match_started", true)
	_session.set("_match_ready", true)
	_test_arena_contents_and_minimap()
	await _test_replication_and_emergence_gate()

	for failure in _failures:
		push_error(failure)
	var music_manager := get_root().get_node_or_null("MusicManager")
	if is_instance_valid(music_manager):
		music_manager.call("_release_audio_resources")
		await create_timer(0.5, true).timeout
		await process_frame
		await process_frame
	if _failures.is_empty():
		print("MULTIPLAYER_ARENA_OBJECTIVE_TESTS=PASS")
		quit(0)
	else:
		print("MULTIPLAYER_ARENA_OBJECTIVE_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _configure_session() -> void:
	_session.set("is_session_active", true)
	_session.set("is_host", true)
	_session.set("_match_started", false)
	_session.set("_match_ready", false)
	_session.set("_match_result", "")
	_session.set("_global_paused", false)
	_session.set("_player_roles", {1: "virus"})
	_session.set("_player_nodes", {1: _virus})
	_session.set("_player_health", {
		1: {"health": 100, "max_health": 100, "defeated": false}
	})


func _test_arena_contents_and_minimap() -> void:
	var cells := get_nodes_in_group("host_cells")
	_expect(
		cells.size() == 10,
		"Multiplayer arena did not create ten host-cell objectives."
	)
	for cell in cells:
		_expect(
			is_equal_approx(float(cell.get("replication_time")), 8.0),
			"A multiplayer host cell no longer uses eight-second replication."
		)
	_expect(
		bool(_arena.call("is_spawn_protected"))
			and is_equal_approx(
				float(_arena.get("_spawn_protection_remaining")), 10.0
			),
		"Ten-second multiplayer spawn protection was not preserved."
	)
	var minimap := get_first_node_in_group("minimap")
	_expect(
		is_instance_valid(minimap),
		"Multiplayer arena did not create its minimap."
	)
	if is_instance_valid(minimap):
		minimap.call("_resolve_provider")
		minimap.call("_check_entity_changes")
		_expect(
			minimap.call("_arena_host_marker_color", cells[0]) == Color(0.35, 0.90, 0.42, 1.0),
			"Available multiplayer objectives are not shown on the minimap."
		)
		_expect(
			int(minimap.get("_last_host_count")) == 10,
			"Minimap did not include all ten multiplayer host cells."
		)
	_arena.call("_process", 0.25)
	var hud := get_first_node_in_group("hud")
	_expect(
		is_instance_valid(hud)
			and String(hud.get("objective_label").text).contains("0 / 10"),
		"Multiplayer HUD did not report the 0/10 objective total."
	)
	var minion_scene := load("res://scenes/minion.tscn") as PackedScene
	var maximum_minions: Array[Node2D] = []
	for index in range(cells.size() * 2):
		var minion := minion_scene.instantiate() as Node2D
		minion.name = "MaximumArenaMinion%d" % index
		minion.set("owner_peer_id", 1)
		minion.set("network_entity_id", index + 1)
		_arena.add_child(minion)
		maximum_minions.append(minion)
	var full_snapshot: Array[Dictionary] = _session.call("_collect_arena_snapshot")
	var payload: Dictionary = _session.call(
		"measure_arena_snapshot_payloads", full_snapshot
	)
	print(
		"ARENA_SNAPSHOT_PAYLOAD entities=%d full=%d batches=%d max_args=%d reserve=%d estimated_wire=%d"
		% [
			int(payload.get("entity_count", 0)),
			int(payload.get("full_payload_bytes", 0)),
			int(payload.get("batch_count", 0)),
			int(payload.get("maximum_batch_payload_bytes", 0)),
			int(payload.get("protocol_overhead_reserve_bytes", 0)),
			int(payload.get("maximum_estimated_wire_bytes", 0)),
		]
	)
	_expect(
		int(payload.get("entity_count", 0)) >= cells.size() * 3 + 3
			and bool(payload.get("all_entities_batched", false)),
		"Maximum arena snapshot did not include ten cells, immune cells, and 20 minions."
	)
	_expect(
		int(payload.get("maximum_estimated_wire_bytes", 999999))
			< int(payload.get("mtu_bytes", 1392)),
		"Maximum realistic snapshot batch plus protocol reserve exceeds the MTU."
	)
	for minion in maximum_minions:
		minion.queue_free()
	await process_frame


func _test_replication_and_emergence_gate() -> void:
	var completed_ids: Dictionary = {}
	for index in range(9):
		completed_ids[-index - 1] = true
	_arena.set("_completed_objective_ids", completed_ids)
	_arena.call("_process", 0.25)
	_expect(
		String(_arena.get("_match_result")).is_empty(),
		"Virus victory triggered before all ten objectives were completed."
	)

	var last_cell := _arena.get_node("ArenaHostCell_10") as Node2D
	_virus.global_position = last_cell.global_position
	last_cell.set("replication_time", 0.1)
	_expect(
		bool(last_cell.call("try_enter", _virus)),
		"Virus could not enter an available multiplayer host cell."
	)
	_virus.inside_cell = true
	_virus.is_transitioning = true
	await _advance_physics(30)
	_expect(
		not bool(last_cell.get("replication_started"))
			and bool(last_cell.get("bursting"))
			and int(_arena.get("_completed_objective_ids").size()) == 9
			and String(_arena.get("_match_result")).is_empty(),
		"Replication completion counted before the Virus emerged."
	)
	_expect(
		last_cell.get("arena_objective_complete") == false,
		"Minimap/objective marked the host complete before emergence."
	)
	var minion_count := 0
	for minion in get_nodes_in_group("minions"):
		if minion.get("source_cell") == last_cell:
			minion_count += 1
	_expect(
		minion_count >= 1 and minion_count <= 2,
		"Completed replication did not spawn one to two minions."
	)

	var minimap := get_first_node_in_group("minimap")
	if is_instance_valid(minimap):
		_expect(
			minimap.call("_arena_host_marker_color", last_cell) == Color("#ffc66d"),
			"Replicating host cell did not change its minimap marker."
		)

	_virus.inside_cell = false
	_virus.is_transitioning = false
	_virus.visible = true
	await _advance_physics(30)
	_expect(
		int(_arena.get("_completed_objective_ids").size()) == 10
			and String(_arena.get("_match_result")) == "virus"
			and last_cell.get("arena_objective_complete") == true,
		"Final Virus victory did not wait for replication and emergence."
	)
	if is_instance_valid(minimap):
		_expect(
			minimap.call("_arena_host_marker_color", last_cell) == Color("#75d7ff"),
			"Completed host cell did not change to the completed minimap marker."
		)
	var hud := get_first_node_in_group("hud")
	_expect(
		is_instance_valid(hud)
			and String(hud.get("objective_label").text).contains("10 / 10"),
		"Multiplayer HUD did not update to 10/10 after emergence."
	)
	var completed_snapshot := false
	var snapshot: Array = _session.call("_collect_arena_snapshot")
	for entry in snapshot:
		if String(entry.get("name", "")) != String(last_cell.name):
			continue
		var properties: Dictionary = entry.get("properties", {})
		completed_snapshot = properties.get("arena_objective_complete") == true
		break
	_expect(
		completed_snapshot,
		"Completed objective state was missing from authoritative arena synchronization."
	)
	await _test_snapshot_generation_safety(last_cell)


func _test_snapshot_generation_safety(cell: Node2D) -> void:
	var original_remaining := float(cell.get("replication_remaining"))
	var path := String(_arena.get_path_to(cell))
	var cell_record := {
		"path": path,
		"scene": String(cell.scene_file_path),
		"name": String(cell.name),
		"position": cell.global_position,
		"visible": cell.visible,
		"properties": {
			"replication_remaining": 7.0,
			"replication_started": true,
		},
	}
	var cell_batch: Array[Dictionary] = [cell_record]
	var empty_batch: Array[Dictionary] = []
	_session.set("is_host", false)
	_session.call("_broadcast_arena_snapshot", cell_batch, 100, 1, 2)
	_expect(
		is_equal_approx(float(cell.get("replication_remaining")), original_remaining),
		"Client applied a snapshot before every generation batch arrived."
	)
	_session.call("_broadcast_arena_snapshot", empty_batch, 100, 0, 2)
	_expect(
		is_equal_approx(float(cell.get("replication_remaining")), 7.0),
		"Client did not apply a complete out-of-order snapshot generation."
	)

	var stale_record := cell_record.duplicate(true)
	stale_record["properties"]["replication_remaining"] = 2.0
	var stale_batch: Array[Dictionary] = [stale_record]
	_session.call("_broadcast_arena_snapshot", stale_batch, 99, 0, 1)
	_expect(
		is_equal_approx(float(cell.get("replication_remaining")), 7.0),
		"A delayed older generation restored stale replication state."
	)

	var newer_record := cell_record.duplicate(true)
	newer_record["properties"]["replication_remaining"] = 5.0
	var newer_batch: Array[Dictionary] = [newer_record]
	_session.call("_broadcast_arena_snapshot", newer_batch, 101, 0, 2)
	_session.call("_broadcast_arena_snapshot", newer_batch, 101, 0, 2)
	_expect(
		is_equal_approx(float(cell.get("replication_remaining")), 7.0),
		"Missing or duplicate batch applied an incomplete snapshot."
	)
	_session.call("_broadcast_arena_snapshot", empty_batch, 101, 1, 2)
	_expect(
		is_equal_approx(float(cell.get("replication_remaining")), 5.0),
		"Client failed to apply the next complete snapshot generation."
	)

	var minion_scene := load("res://scenes/minion.tscn") as PackedScene
	var replica := minion_scene.instantiate() as Node2D
	replica.name = "SnapshotRemovalMinion"
	replica.set("owner_peer_id", 1)
	replica.set("network_entity_id", 99001)
	_arena.add_child(replica)
	await process_frame
	var live_snapshot: Array[Dictionary] = _session.call("_collect_arena_snapshot")
	var live_batches: Array[Dictionary] = _session.call(
		"build_arena_snapshot_batches", live_snapshot, 102
	)
	for batch in live_batches:
		_session.call(
			"_broadcast_arena_snapshot",
			batch["entities"],
			batch["generation"],
			batch["batch_index"],
			batch["batch_count"]
		)
	_expect(
		_session.get("_known_arena_snapshot_paths").has(String(_arena.get_path_to(replica))),
		"Completed snapshot did not register the live minion entity."
	)
	var without_replica: Array[Dictionary] = []
	for entry in live_snapshot:
		if String(entry.get("name", "")) != "SnapshotRemovalMinion":
			without_replica.append(entry)
	var removal_batches: Array[Dictionary] = _session.call(
		"build_arena_snapshot_batches", without_replica, 103
	)
	if removal_batches.size() > 1:
		var incomplete_batch: Dictionary = removal_batches[0]
		_session.call(
			"_broadcast_arena_snapshot",
			incomplete_batch["entities"],
			incomplete_batch["generation"],
			incomplete_batch["batch_index"],
			incomplete_batch["batch_count"]
		)
		_expect(
			is_instance_valid(replica) and not replica.is_queued_for_deletion(),
			"An incomplete snapshot removed an entity prematurely."
		)
	for batch in removal_batches:
		_session.call(
			"_broadcast_arena_snapshot",
			batch["entities"],
			batch["generation"],
			batch["batch_index"],
			batch["batch_count"]
		)
	_expect(
		replica.is_queued_for_deletion(),
		"A complete authoritative snapshot did not remove a missing minion."
	)
	_session.set("is_host", true)


func _advance_physics(frame_count: int) -> void:
	for _frame in range(frame_count):
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
