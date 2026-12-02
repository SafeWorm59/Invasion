extends SceneTree

const PORTAL_VISUAL_SCRIPT := preload("res://scenes/biological_exit_visual.gd")

const LEVELS := [
	{"id": 1, "path": "res://scenes/nasal_passage.tscn"},
	{"id": 2, "path": "res://scenes/pharynx.tscn"},
	{"id": 3, "path": "res://scenes/level3.tscn"},
	{"id": 4, "path": "res://scenes/level4.tscn"},
	{"id": 5, "path": "res://scenes/level5.tscn"},
]

var _failures: PackedStringArray = PackedStringArray()
var _level_results: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for level in LEVELS:
		await _test_level(level)
	var music_manager := get_root().get_node_or_null("MusicManager")
	if is_instance_valid(music_manager):
		music_manager.call("_release_audio_resources")
		await create_timer(0.2).timeout

	var all_passed := _failures.is_empty()
	for level in LEVELS:
		var level_id := int(level["id"])
		var result := String(_level_results.get(level_id, "FAIL"))
		print("LEVEL_%d=%s" % [level_id, result])
		if result != "PASS":
			all_passed = false

	if all_passed and _level_results.size() == LEVELS.size():
		print("EXIT_NAVIGATION_TESTS=PASS")
		quit(0)
		return

	for failure in _failures:
		push_error(failure)
	print("EXIT_NAVIGATION_TESTS=FAIL (%d failures)" % _failures.size())
	quit(1)


func _test_level(level: Dictionary) -> void:
	var level_id := int(level["id"])
	var failures_before := _failures.size()
	await _run_level_test(level)
	_level_results[level_id] = "PASS" if _failures.size() == failures_before else "FAIL"


func _run_level_test(level: Dictionary) -> void:
	var level_id := int(level["id"])
	var err := change_scene_to_file(String(level["path"]))
	if err != OK:
		_failures.append("Level %d failed to load (error %d)." % [level_id, err])
		return

	await process_frame
	await physics_frame

	var exit_node := get_first_node_in_group("level_exit") as Area2D
	if not is_instance_valid(exit_node):
		_failures.append("Level %d has no level_exit node." % level_id)
		return
	var portal_visual: Sprite2D
	for child in exit_node.get_children():
		if child is Sprite2D and child.get_script() == PORTAL_VISUAL_SCRIPT:
			portal_visual = child
			break
	if portal_visual == null:
		_failures.append("Level %d does not use the shared biological exit visual." % level_id)
		return
	_expect(
		exit_node.is_in_group("level_exit"),
		"Level %d exit is missing the level_exit group." % level_id
	)
	_expect(
		exit_node.has_meta("exit_unlocked")
			and not bool(exit_node.get_meta("exit_unlocked")),
		"Level %d exit must start locked with exit_unlocked=false." % level_id
	)
	_expect(
		not bool(portal_visual.get("is_unlocked"))
			and is_equal_approx(portal_visual.region_rect.position.x, 0.0),
		"Level %d portal should use the closed visual while locked." % level_id
	)

	var dummy := CharacterBody2D.new()
	dummy.name = "ExitOverlapTestPlayer"
	dummy.collision_layer = 1
	dummy.collision_mask = 0
	dummy.add_to_group("player")
	var body_shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 8.0
	body_shape.shape = circle
	dummy.add_child(body_shape)
	dummy.global_position = exit_node.global_position
	current_scene.add_child(dummy)
	await physics_frame
	await physics_frame

	var gameplay: Node = current_scene
	if level_id > 1:
		gameplay = current_scene.get_node_or_null("LevelGameplay")
	if not is_instance_valid(gameplay):
		_failures.append("Level %d gameplay manager is missing." % level_id)
		dummy.queue_free()
		return

	if level_id == 1:
		exit_node.call("set_exit_locked", false)
	else:
		gameplay.call("set_exit_locked", false)

	await process_frame
	await physics_frame
	await physics_frame
	_expect(
		bool(portal_visual.get("is_unlocked"))
			and is_equal_approx(portal_visual.region_rect.position.x, 887.0),
		"Level %d portal did not switch to the open visual." % level_id
	)
	_expect(
		portal_visual.call("is_breathing"),
		"Level %d unlocked portal is not running its breathing animation." % level_id
	)
	var test_shape: CollisionShape2D
	for child in exit_node.get_children():
		if child is CollisionShape2D:
			test_shape = child
			break
	if test_shape == null:
		_failures.append("Level %d exit has no direct CollisionShape2D child." % level_id)
		dummy.queue_free()
		return
	print(
		"Level %d overlap after unlock: %d bodies, completed=%s"
		% [
			level_id,
			exit_node.get_overlapping_bodies().size(),
			exit_node.get("completed") if level_id == 1 else gameplay.get("_level_complete"),
		]
	)
	_expect(
		exit_node.has_meta("exit_unlocked")
			and bool(exit_node.get_meta("exit_unlocked")),
		"Level %d did not publish its unlocked state." % level_id
	)

	var completed := false
	if level_id == 1:
		completed = bool(exit_node.get("completed"))
	else:
		completed = bool(gameplay.get("_level_complete"))
	_expect(
		completed,
		"Level %d exit did not activate for a player already overlapping it." % level_id
	)

	var hud := get_first_node_in_group("hud")
	if is_instance_valid(hud):
		hud.call("_update_exit_direction_indicator")

	dummy.queue_free()
	await process_frame
	await _confirm_completion_transition(level_id)


func _confirm_completion_transition(level_id: int) -> void:
	var game_manager := get_root().get_node_or_null("GameManager")
	if not is_instance_valid(game_manager):
		_failures.append("Level %d has no GameManager for completion transition." % level_id)
		return
	var dialog := game_manager.get("_completion_dialog") as AcceptDialog
	if not is_instance_valid(dialog):
		_failures.append("Level %d did not open its completion dialog." % level_id)
		return

	var expected_level_id := 1 if level_id == LEVELS.size() else level_id + 1
	var expected_path := String(LEVELS[expected_level_id - 1]["path"])
	dialog.confirmed.emit()
	await process_frame
	await process_frame
	_expect(
		is_instance_valid(current_scene)
			and current_scene.scene_file_path == expected_path,
		"Level %d completion did not transition to %s."
		% [level_id, expected_path]
	)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
