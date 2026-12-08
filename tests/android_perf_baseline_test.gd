extends SceneTree

const BASELINE_SCENE := preload("res://scenes/android_perf_baseline.tscn")

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var baseline := BASELINE_SCENE.instantiate()
	root.add_child(baseline)
	current_scene = baseline
	await process_frame
	var mode_names: Array = baseline.call("get_mode_names")
	_expect(mode_names.size() >= 18, "Baseline ladder must expose the original seven states and the static environment isolation states.")
	_expect(int(baseline.call("get_mode_index")) == 0, "Baseline must start empty.")
	_expect(str(mode_names[0]) == "EMPTY", "Empty scene must be the first baseline state.")
	_expect(mode_names.has("COMPLETE GAMEPLAY"), "Complete gameplay must remain available.")
	for required_mode in [
		"BACKGROUND ONLY",
		"TISSUE ONLY",
		"BOUNDARY COLLISION ONLY",
		"LINING FILL ONLY",
		"LINING NUCLEI ONLY",
		"LINING OUTLINE ONLY",
		"TRANSPARENT OVERLAYS ONLY",
		"DECORATIVE ONLY",
		"SHADERS ONLY",
		"STATIC VISUALS / COLLISION OFF",
		"STATIC VISUALS / COLLISION ON",
	]:
		_expect(mode_names.has(required_mode), "Baseline isolation state missing: %s" % required_mode)
	await _check_static_background_visibility(baseline, mode_names)

	await _check_environment_visibility(baseline, mode_names, "BACKGROUND ONLY", {
		"LevelBackground": true, "Floor": false, "Pocket1": false,
		"MuscleLining": false, "BoundaryWalls": false,
	})
	await _check_environment_visibility(baseline, mode_names, "TISSUE ONLY", {
		"LevelBackground": false, "Floor": true, "Pocket1": true,
		"MuscleLining": false,
	})
	await _check_environment_visibility(baseline, mode_names, "BOUNDARY COLLISION ONLY", {
		"LevelBackground": false, "Floor": false, "Pocket1": false,
		"MuscleLining": false,
	})
	var boundary_scene := baseline.get("_level") as Node2D
	var boundary := boundary_scene.get_node("BoundaryWalls") as CollisionObject2D
	_expect(boundary.collision_layer != 0, "Boundary-only mode must preserve collision geometry.")
	_expect(boundary.get_child_count() > 0, "Level 1 boundary collision shapes must be present.")

	var lining_mode_index := mode_names.find("LINING FILL ONLY")
	baseline.call("set_mode", lining_mode_index)
	await process_frame
	var lining := (baseline.get("_level") as Node2D).get_node("MuscleLining")
	_expect(lining.has_method("get_debug_render_component_mask"), "Lining must expose its temporary component mask.")
	if lining.has_method("get_debug_render_component_mask"):
		_expect(int(lining.call("get_debug_render_component_mask")) == 1, "Fill-only mode must enable only the fill mesh.")
	for lining_state in [
		["LINING NUCLEI ONLY", 4],
		["LINING OUTLINE ONLY", 2],
	]:
		baseline.call("set_mode", mode_names.find(lining_state[0]))
		await process_frame
		lining = (baseline.get("_level") as Node2D).get_node("MuscleLining")
		_expect(int(lining.call("get_debug_render_component_mask")) == int(lining_state[1]), "%s mask mismatch." % lining_state[0])

	await _check_static_collision_mode(baseline, mode_names, "STATIC VISUALS / COLLISION OFF", false)
	await _check_static_collision_mode(baseline, mode_names, "STATIC VISUALS / COLLISION ON", true)
	current_scene = null
	baseline.queue_free()
	await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("ANDROID_PERF_BASELINE_TEST=PASS")
		quit(0)
	else:
		print("ANDROID_PERF_BASELINE_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _check_environment_visibility(
	baseline: Node,
	mode_names: Array,
	mode_name: String,
	expected: Dictionary
) -> void:
	var mode_index := mode_names.find(mode_name)
	_expect(mode_index >= 0, "Cannot check missing mode: %s" % mode_name)
	if mode_index < 0:
		return
	baseline.call("set_mode", mode_index)
	await process_frame
	var level := baseline.get("_level") as Node2D
	_expect(is_instance_valid(level), "%s must instantiate Level 1." % mode_name)
	if not is_instance_valid(level):
		return
	for node_name: String in expected:
		var node := level.get_node_or_null(NodePath(node_name))
		_expect(is_instance_valid(node), "%s must exist in Level 1." % node_name)
		if node is CanvasItem:
			_expect((node as CanvasItem).visible == bool(expected[node_name]), "%s visibility mismatch in %s." % [node_name, mode_name])
		elif node is CollisionObject2D:
			_expect((node as CollisionObject2D).collision_layer == 0, "%s collision must be off in visual-only mode." % node_name)


func _check_static_collision_mode(
	baseline: Node,
	mode_names: Array,
	mode_name: String,
	collision_enabled: bool
) -> void:
	var mode_index := mode_names.find(mode_name)
	_expect(mode_index >= 0, "Cannot check missing mode: %s" % mode_name)
	if mode_index < 0:
		return
	baseline.call("set_mode", mode_index)
	await process_frame
	var level := baseline.get("_level") as Node2D
	var background := level.get_node("LevelBackground") as CanvasItem
	var floor := level.get_node("Floor") as CanvasItem
	var lining := level.get_node("MuscleLining") as CanvasItem
	var boundary := level.get_node("BoundaryWalls") as CollisionObject2D
	_expect(background.visible and floor.visible and lining.visible, "%s must preserve static visual visibility." % mode_name)
	var lining_mask := int(lining.call("get_debug_render_component_mask"))
	_expect(lining_mask == 7, "%s must restore fill, outline, and nuclei after isolated lining modes." % mode_name)
	_expect((boundary.collision_layer != 0) == collision_enabled, "%s collision state mismatch." % mode_name)


func _check_static_background_visibility(baseline: Node, mode_names: Array) -> void:
	var mode_index := mode_names.find("STATIC BACKGROUND")
	_expect(mode_index >= 0, "Original static environment mode must remain available.")
	if mode_index < 0:
		return
	baseline.call("set_mode", mode_index)
	await process_frame
	var level := baseline.get("_level") as Node2D
	_expect(level.get_node("LevelBackground").is_visible_in_tree(), "Static background mode must show the background.")
	_expect(level.get_node("Floor").is_visible_in_tree(), "Static background mode must show tissue.")
	_expect(not bool(level.get_node("HUD").get("visible")), "Static background mode must hide the HUD CanvasLayer.")
	for dynamic_root in [level.get_node("Player"), level.get_node("Neutrophil")]:
		for item in dynamic_root.find_children("*", "CanvasItem", true, false):
			_expect(not (item as CanvasItem).is_visible_in_tree(), "Static background mode must hide dynamic sprites.")
