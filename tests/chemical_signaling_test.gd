extends SceneTree

class TestImmuneCell extends Node2D:
	var alert_count: int = 0

	func receive_chemical_alert(
		_location: Vector2,
		_spread_recruitment: bool = true,
		shared_alerted_ids: Variant = null
	) -> void:
		if shared_alerted_ids is Dictionary:
			var peer_id := get_instance_id()
			if shared_alerted_ids.has(peer_id):
				return
			shared_alerted_ids[peer_id] = true
		alert_count += 1


var _failures: PackedStringArray = PackedStringArray()
var _test_scene: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game_manager := get_root().get_node_or_null("GameManager")
	if not is_instance_valid(game_manager):
		push_error("Chemical signaling test requires GameManager.")
		quit(1)
		return
	game_manager.set("gameplay_logging_enabled", false)
	_test_scene = Node2D.new()
	_test_scene.name = "ChemicalSignalingTest"
	get_root().add_child(_test_scene)
	current_scene = _test_scene

	var cell_scene := load("res://scenes/cell.tscn") as PackedScene
	if cell_scene == null:
		push_error("Could not load host cell scene for chemical signaling test.")
		quit(1)
		return
	var cell := cell_scene.instantiate() as Node2D
	_test_scene.add_child(cell)
	await process_frame

	var receiver := TestImmuneCell.new()
	receiver.position = Vector2(1000.0, 1000.0)
	receiver.add_to_group("immune_cells")
	_test_scene.add_child(receiver)

	cell.call("release_chemical_alert")
	await process_frame
	var first_event_particles := _get_particles_at(cell.global_position)
	_expect(
		first_event_particles.size() == 24,
		"A host-cell alert did not emit exactly 24 particles."
	)
	_disable_particle_processing(first_event_particles)
	_trigger_alert_once(first_event_particles, receiver)
	_expect(
		receiver.alert_count == 1,
		"Particles from one chemical event notified the same immune cell more than once."
	)

	cell.global_position = Vector2(100.0, 0.0)
	cell.call("release_chemical_alert")
	await process_frame
	var second_event_particles := _get_particles_at(cell.global_position)
	_expect(
		second_event_particles.size() == 24,
		"A new host-cell alert did not emit a fresh set of 24 particles."
	)
	_disable_particle_processing(second_event_particles)
	_trigger_alert_once(second_event_particles, receiver)
	_expect(
		receiver.alert_count == 2,
		"A valid new chemical event was incorrectly suppressed as a duplicate."
	)

	var neutrophil_scene := load("res://scenes/neutrophil.tscn") as PackedScene
	var macrophage_scene := load("res://scenes/macrophage.tscn") as PackedScene
	var neutrophil := neutrophil_scene.instantiate() as Node2D
	var macrophage := macrophage_scene.instantiate() as Node2D
	neutrophil.global_position = Vector2(2000.0, 2000.0)
	macrophage.global_position = Vector2(2010.0, 2000.0)
	_test_scene.add_child(neutrophil)
	_test_scene.add_child(macrophage)
	await process_frame
	var propagated_ids: Dictionary = {}
	neutrophil.call(
		"receive_chemical_alert",
		Vector2(1500.0, 1500.0),
		true,
		propagated_ids
	)
	_expect(
		bool(neutrophil.get("pending_chemical_alert"))
			and bool(macrophage.get("pending_chemical_alert"))
			and propagated_ids.has(neutrophil.get_instance_id())
			and propagated_ids.has(macrophage.get_instance_id()),
		"Neutrophil recruitment did not share alert deduplication with macrophages."
	)
	neutrophil.set("pending_alert_timer", 0.25)
	macrophage.set("pending_alert_timer", 0.25)
	neutrophil.call(
		"receive_chemical_alert",
		Vector2(1500.0, 1500.0),
		true,
		propagated_ids
	)
	_expect(
		is_equal_approx(float(neutrophil.get("pending_alert_timer")), 0.25)
			and is_equal_approx(
				float(macrophage.get("pending_alert_timer")),
				0.25
			),
		"Repeated propagation restarted investigation timers for one event."
	)
	neutrophil.call(
		"receive_chemical_alert",
		Vector2(1490.0, 1500.0),
		true,
		{}
	)
	_expect(
		float(neutrophil.get("pending_alert_timer")) > 0.25
			and float(macrophage.get("pending_alert_timer")) > 0.25,
		"A new alert event did not refresh immune-cell investigation."
	)

	for particle in get_nodes_in_group("cytokine_particles"):
		particle.set("remaining_lifetime", 0.01)
		particle.call("_physics_process", 0.02)
	await process_frame
	_expect(
		get_nodes_in_group("cytokine_particles").is_empty(),
		"Expired chemical particles were not cleaned up."
	)

	for failure in _failures:
		push_error(failure)
	current_scene = null
	_test_scene.queue_free()
	await process_frame
	if _failures.is_empty():
		print("CHEMICAL_SIGNALING_TESTS=PASS")
		quit(0)
	else:
		print("CHEMICAL_SIGNALING_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _get_particles_at(source: Vector2) -> Array[Node]:
	var result: Array[Node] = []
	for particle in get_nodes_in_group("cytokine_particles"):
		if particle.get("source_position") == source:
			result.append(particle)
	return result


func _disable_particle_processing(particles: Array[Node]) -> void:
	for particle in particles:
		particle.set_physics_process(false)


func _trigger_alert_once(particles: Array[Node], receiver: Node2D) -> void:
	for particle in particles:
		particle.global_position = receiver.global_position
		particle.call("check_immune_cell_detection")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
