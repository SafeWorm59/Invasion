extends SceneTree

const LEVELS := [
	{"id": 1, "path": "res://scenes/nasal_passage.tscn"},
	{"id": 2, "path": "res://scenes/pharynx.tscn"},
	{"id": 3, "path": "res://scenes/level3.tscn"},
	{"id": 4, "path": "res://scenes/level4.tscn"},
	{"id": 5, "path": "res://scenes/level5.tscn"},
]
const PAUSE_TUTORIAL_TEXT := "Tap the pause button to pause the game. From here, you can resume playing, restart the level, or return to the main menu. On PC, you can also press ESC."


class ProcessProbe extends Node:
	var process_frames: int = 0

	func _process(_delta: float) -> void:
		process_frames += 1


var _failures: PackedStringArray = PackedStringArray()
var _original_tutorial_progress: Dictionary = {}
var _game_manager: Node
var _tutorial_manager: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_manager = get_root().get_node_or_null("GameManager")
	_tutorial_manager = get_root().get_node_or_null("TutorialManager")
	if not is_instance_valid(_game_manager) or not is_instance_valid(_tutorial_manager):
		push_error("Pause-menu test requires the GameManager and TutorialManager autoloads.")
		quit(1)
		return

	_original_tutorial_progress = _game_manager.get("completed_tutorial_levels").duplicate(true)
	_game_manager.set("completed_tutorial_levels", {
		"1": true,
		"2": true,
		"3": true,
		"4": true,
		"5": true,
	})

	for level in LEVELS:
		await _test_level(level)

	await _test_pause_tutorial()
	await _test_restart_and_menu_actions()

	_game_manager.set("completed_tutorial_levels", _original_tutorial_progress)
	var music_manager := get_root().get_node_or_null("MusicManager")
	if is_instance_valid(music_manager):
		music_manager.call("_release_audio_resources")
		await create_timer(0.2, true).timeout
	await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("PAUSE_MENU_TESTS=PASS")
		quit(0)
	else:
		print("PAUSE_MENU_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _test_level(level: Dictionary) -> void:
	var level_id := int(level["id"])
	var path := String(level["path"])
	if change_scene_to_file(path) != OK:
		_failures.append("Level %d could not be loaded." % level_id)
		return
	if not await _wait_for_scene(path):
		_failures.append("Level %d did not become the current scene." % level_id)
		return

	var hud := current_scene.get_node_or_null("HUD")
	if not is_instance_valid(hud):
		_failures.append("Level %d is missing the shared HUD." % level_id)
		return

	var pause_button := hud.get_node_or_null(
		"HealthPanel/HealthLayout/HealthHeader/PauseButton"
	) as Button
	_expect(
		is_instance_valid(pause_button),
		"Level %d is missing the pause button beside the health label." % level_id
	)
	if not is_instance_valid(pause_button):
		return
	_expect(
		pause_button.custom_minimum_size == Vector2(50.0, 50.0),
		"Level %d pause button is not a 50px touch target." % level_id
	)
	var pause_icon := pause_button.get_node_or_null("PauseIcon") as TextureRect
	var pause_style := pause_button.get_theme_stylebox("normal") as StyleBoxFlat
	_expect(
		is_instance_valid(pause_icon)
			and is_instance_valid(pause_icon.texture)
			and pause_icon.texture.resource_path.ends_with("assets/ui/pause.svg")
			and pause_button.text.is_empty(),
		"Level %d pause icon is missing its vector asset." % level_id
	)
	_expect(
		is_instance_valid(pause_style)
			and pause_style.bg_color.is_equal_approx(Color("#35131F"))
			and pause_style.border_color.is_equal_approx(Color("#F06489")),
		"Level %d pause button does not use the requested biological colors." % level_id
	)
	var health_bar := hud.get_node("HealthPanel/HealthLayout/HealthBar") as ProgressBar
	_expect(
		health_bar.get_global_rect().position.y
			>= pause_button.get_global_rect().end.y - 1.0,
		"Level %d pause icon overlaps the health bar." % level_id
	)
	_expect(
		hud.get_node_or_null("ExitButton") == null,
		"Level %d still has a redundant gameplay EXIT button." % level_id
	)
	_expect(
		hud.call("get_tutorial_control_rect", "pause") == pause_button.get_global_rect(),
		"Level %d HUD does not expose the real pause button bounds for tutorials."
		% level_id
	)

	var probe: ProcessProbe
	if level_id == 1:
		probe = ProcessProbe.new()
		current_scene.add_child(probe)
		await process_frame

	pause_button.pressed.emit()
	await process_frame
	_expect(paused, "Level %d pause-button activation did not pause gameplay." % level_id)
	var pause_overlay := hud.get_node_or_null("PauseOverlay")
	_expect(
		is_instance_valid(pause_overlay),
		"Level %d did not open the unified pause menu." % level_id
	)
	if not is_instance_valid(pause_overlay):
		return

	hud.call("_open_pause_menu")
	var overlay_count := 0
	for child in hud.get_children():
		if child.name == "PauseOverlay":
			overlay_count += 1
	_expect(overlay_count == 1, "Level %d opened multiple pause menus." % level_id)

	var action_buttons := _primary_pause_buttons(pause_overlay)
	_expect(
		action_buttons.size() == 3,
		"Level %d pause menu should contain exactly three primary actions." % level_id
	)
	for expected_action in ["RESUME", "RESTART LEVEL", "MAIN MENU"]:
		_expect(
			action_buttons.has(expected_action),
			"Level %d pause menu is missing %s." % [level_id, expected_action]
		)

	var paused_frames := -1
	if is_instance_valid(probe):
		paused_frames = probe.process_frames
		await process_frame
		await process_frame
		_expect(
			probe.process_frames == paused_frames,
			"Level %d gameplay continued processing while paused." % level_id
		)

	var resume_button := _find_button(pause_overlay, "RESUME")
	if is_instance_valid(resume_button):
		resume_button.pressed.emit()
	await process_frame
	_expect(not paused, "Level %d did not resume gameplay." % level_id)
	if is_instance_valid(probe):
		await process_frame
		_expect(
			probe.process_frames > paused_frames,
			"Level %d gameplay probe did not resume processing." % level_id
		)

	hud.call("_unhandled_input", _escape_event())
	_expect(paused, "Level %d ESC did not open the pause menu." % level_id)
	await create_timer(0.25, true).timeout
	hud.call("_unhandled_input", _escape_event())
	await process_frame
	_expect(not paused, "Level %d ESC did not close the pause menu." % level_id)

	pause_button.pressed.emit()
	await process_frame
	_expect(paused, "Level %d pause-button activation did not open the menu." % level_id)
	pause_overlay = hud.get_node_or_null("PauseOverlay")
	resume_button = _find_button(pause_overlay, "RESUME")
	if is_instance_valid(resume_button):
		resume_button.pressed.emit()
	await process_frame
	_expect(not paused, "Level %d touch-opened menu did not resume." % level_id)
	print("PAUSE_LEVEL_%d=PASS" % level_id)


func _test_pause_tutorial() -> void:
	var path := String(LEVELS[0]["path"])
	if not is_instance_valid(current_scene) or current_scene.scene_file_path != path:
		if change_scene_to_file(path) != OK or not await _wait_for_scene(path):
			_failures.append("Could not load Level 1 to test its pause tutorial.")
			return

	var hud := current_scene.get_node_or_null("HUD")
	if not is_instance_valid(hud):
		_failures.append("Level 1 HUD is missing for the pause tutorial test.")
		return

	var tutorial_progress: Dictionary = _game_manager.get("completed_tutorial_levels")
	tutorial_progress.erase("1")
	_game_manager.set("completed_tutorial_levels", tutorial_progress)
	_tutorial_manager.call("start_for_current_level", hud)
	await process_frame
	_tutorial_manager.call("report_player_moved")
	await process_frame

	var steps: Array = _tutorial_manager.get("_steps")
	_expect(
		steps.size() > 1
			and String(steps[1].get("title", "")) == "PAUSE MENU"
			and String(steps[1].get("body", "")) == PAUSE_TUTORIAL_TEXT,
		"Level 1 tutorial does not contain the requested pause-menu step after movement."
	)
	var overlay := _tutorial_manager.get("_overlay") as Control
	var pause_button := hud.get_node_or_null(
		"HealthPanel/HealthLayout/HealthHeader/PauseButton"
	) as Button
	_expect(
		is_instance_valid(overlay)
			and overlay.get("_highlight_control") == "pause"
			and hud.call("get_tutorial_control_rect", "pause") == pause_button.get_global_rect()
			and overlay.get("_dim").mouse_filter == Control.MOUSE_FILTER_STOP,
		"Level 1 pause tutorial does not highlight the real HUD pause icon."
	)
	_expect(
		is_instance_valid(overlay)
			and Signal(overlay, &"back_requested").is_connected(
				Callable(_tutorial_manager, "_on_back_requested")
			)
			and Signal(overlay, &"skip_requested").is_connected(
				Callable(_tutorial_manager, "skip_tutorial")
			),
		"Level 1 tutorial Back or Skip action is not connected."
	)

	_expect(
		hud.get_node_or_null("PauseOverlay") == null,
		"Tutorial overlay unexpectedly opened a pause menu."
	)
	var next_button := overlay.get("_continue_button") as Button
	next_button.pressed.emit()
	await process_frame
	_expect(
		int(_tutorial_manager.get("_step_index")) == 2,
		"Tutorial Next did not advance from the pause-menu step."
	)
	var back_button := overlay.get("_back_button") as Button
	back_button.pressed.emit()
	await process_frame
	_expect(
		int(_tutorial_manager.get("_step_index")) == 1,
		"Tutorial Back did not return to the pause-menu step."
	)
	back_button.pressed.emit()
	await process_frame
	_expect(
		int(_tutorial_manager.get("_step_index")) == 0,
		"Tutorial Back did not return to the movement step."
	)
	print("PAUSE_TUTORIAL=PASS")


func _test_restart_and_menu_actions() -> void:
	var first_level_path := String(LEVELS[0]["path"])
	if change_scene_to_file(first_level_path) != OK or not await _wait_for_scene(first_level_path):
		_failures.append("Could not load Level 1 to test restart.")
		return

	var old_scene_id := current_scene.get_instance_id()
	var hud := current_scene.get_node_or_null("HUD")
	hud.call("_open_pause_menu")
	var restart_button := _find_button(hud.get_node("PauseOverlay"), "RESTART LEVEL")
	if is_instance_valid(restart_button):
		restart_button.pressed.emit()
	if not await _wait_for_new_scene(first_level_path, old_scene_id):
		_failures.append("Restart did not reload Level 1.")
		return
	_expect(
		current_scene.get_instance_id() != old_scene_id and not paused,
		"Restart did not replace the scene or left the SceneTree paused."
	)

	var final_path := String(LEVELS[4]["path"])
	if change_scene_to_file(final_path) != OK or not await _wait_for_scene(final_path):
		_failures.append("Could not load Level 5 to test the conditional leave warning.")
		return
	hud = current_scene.get_node_or_null("HUD")
	hud.call("_open_pause_menu")
	var main_menu_button := _find_button(hud.get_node("PauseOverlay"), "MAIN MENU")
	if is_instance_valid(main_menu_button):
		main_menu_button.pressed.emit()
	if not await _wait_for_scene("res://scenes/main_menu.tscn"):
		_failures.append("Main Menu action without progress did not return directly.")
		return
	_expect(not paused, "Main Menu transition left the SceneTree paused.")

	if change_scene_to_file(final_path) != OK or not await _wait_for_scene(final_path):
		_failures.append("Could not reload Level 5 for conditional leave testing.")
		return
	hud = current_scene.get_node_or_null("HUD")
	hud.call("set_objective", "TEST OBJECTIVE", "Progress made.", 1, 2)
	hud.call("_open_pause_menu")
	main_menu_button = _find_button(hud.get_node("PauseOverlay"), "MAIN MENU")
	if is_instance_valid(main_menu_button):
		main_menu_button.pressed.emit()
	var confirmation := hud.get_node_or_null("PauseOverlay/LeaveConfirmation")
	_expect(
		is_instance_valid(confirmation) and paused,
		"Main Menu did not ask before discarding actual objective progress."
	)
	if not is_instance_valid(confirmation):
		return

	var cancel_button := _find_button(confirmation, "CANCEL")
	if is_instance_valid(cancel_button):
		cancel_button.pressed.emit()
	await process_frame
	_expect(
		not is_instance_valid(hud.get_node_or_null("PauseOverlay/LeaveConfirmation"))
			and is_instance_valid(hud.get_node_or_null("PauseOverlay"))
			and paused,
		"Cancel did not return to the still-paused menu."
	)

	main_menu_button = _find_button(hud.get_node("PauseOverlay"), "MAIN MENU")
	if is_instance_valid(main_menu_button):
		main_menu_button.pressed.emit()
	confirmation = hud.get_node_or_null("PauseOverlay/LeaveConfirmation")
	var leave_button := _find_button(confirmation, "LEAVE LEVEL")
	if is_instance_valid(leave_button):
		leave_button.pressed.emit()
	if not await _wait_for_scene("res://scenes/main_menu.tscn"):
		_failures.append("Confirmed Main Menu action did not change scenes.")
		return
	_expect(not paused, "Confirmed Main Menu transition left the SceneTree paused.")
	print("RESTART_AND_MENU=PASS")


func _primary_pause_buttons(root: Node) -> Array[String]:
	var actions: Array[String] = []
	for child in root.get_children():
		if child is Button:
			var label := (child as Button).text
			if label in ["RESUME", "RESTART LEVEL", "MAIN MENU"]:
				actions.append(label)
		actions.append_array(_primary_pause_buttons(child))
	return actions


func _find_button(root: Node, label: String) -> Button:
	if not is_instance_valid(root):
		return null
	if root is Button and (root as Button).text == label:
		return root as Button
	for child in root.get_children():
		var found := _find_button(child, label)
		if is_instance_valid(found):
			return found
	return null


func _escape_event() -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	return event


func _wait_for_scene(path: String) -> bool:
	for _attempt in range(120):
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path:
			await physics_frame
			return true
	return false


func _wait_for_new_scene(path: String, previous_instance_id: int) -> bool:
	for _attempt in range(120):
		await process_frame
		if (
			is_instance_valid(current_scene)
			and current_scene.scene_file_path == path
			and current_scene.get_instance_id() != previous_instance_id
		):
			await physics_frame
			return true
	return false


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
