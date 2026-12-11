extends SceneTree

class VisualProxy extends Node2D:
	var visual_ticks := 0

	func _process(delta: float) -> void:
		process_network_visuals(delta)

	func process_network_visuals(_delta: float) -> void:
		visual_ticks += 1


class GameplayProxy extends Node2D:
	var gameplay_ticks := 0

	func _process(_delta: float) -> void:
		gameplay_ticks += 1


var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var session := root.get_node_or_null("MultiplayerSession")
	_expect(is_instance_valid(session), "MultiplayerSession autoload is missing.")
	if not is_instance_valid(session):
		_finish()
		return

	var visual := VisualProxy.new()
	visual.add_to_group("arena_network_entities")
	var gameplay := GameplayProxy.new()
	gameplay.add_to_group("arena_network_entities")
	root.add_child(visual)
	root.add_child(gameplay)
	await process_frame
	var gameplay_ticks_before := gameplay.gameplay_ticks
	var old_host := bool(session.get("is_host"))
	session.set("is_host", false)
	session.call("configure_arena_simulation")
	_expect(visual.is_processing(), "Remote visual proxy process was disabled.")
	_expect(not visual.is_physics_processing(), "Remote visual proxy physics remained active.")
	_expect(not gameplay.is_processing(), "Client-authoritative gameplay process remained active.")
	_expect(not gameplay.is_physics_processing(), "Client-authoritative gameplay physics remained active.")
	await process_frame
	_expect(visual.visual_ticks > 0, "Remote visual-only update did not advance.")
	_expect(
		gameplay.gameplay_ticks == gameplay_ticks_before,
		"Remote proxy advanced gameplay logic on the client."
	)
	_expect(
		int(session.call("network_cytokine_visual_count", 120, true)) == 12,
		"Mobile network cytokine visuals exceed the established 12-particle cap."
	)
	_expect(
		int(session.call("network_cytokine_visual_count", 120, false)) == 20,
		"Desktop network cytokine visuals exceed the established 20-particle cap."
	)
	session.set("is_host", old_host)
	visual.remove_from_group("arena_network_entities")
	gameplay.remove_from_group("arena_network_entities")
	visual.queue_free()
	gameplay.queue_free()
	await process_frame
	_finish()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("MULTIPLAYER_VISUAL_REPLICATION_TEST=PASS")
		quit(0)
	else:
		print("MULTIPLAYER_VISUAL_REPLICATION_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)
