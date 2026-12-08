extends Node2D
## Temporary debug-only Android workload ladder. The controller overlay is
## present in every mode so its cost remains constant across comparisons.

const WINDOW_SECONDS := 5.0
const LEVEL_SCENE_PATH := "res://scenes/nasal_passage.tscn"
const PLAYER_SCENE_PATH := "res://scenes/player.tscn"
const MODE_NAMES := [
	"EMPTY",
	"STATIC BACKGROUND",
	"PLAYER ONLY",
	"ENVIRONMENT / NO IMMUNE",
	"ENVIRONMENT / IMMUNE VISUALS",
	"ENVIRONMENT / IMMUNE AI",
	"COMPLETE GAMEPLAY",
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
]
const STATIC_NODE_NAMES := [
	"LevelBackground", "Floor", "Pocket1", "BoundaryWalls",
	"Turbinate1", "Turbinate1Body", "Turbinate2", "Turbinate2Body",
	"Turbinate3", "Turbinate3Body", "MuscleLining"
]

var reference_position := Vector2(-744.0, -2905.0)
var _mode: int = 0
var _level: Node2D
var _standalone_player: CharacterBody2D
var _camera: Camera2D
var _label: Label
var _elapsed := 0.0
var _frame_times: Array[float] = []
var _process_times: Array[float] = []
var _physics_times: Array[float] = []
var _draw_calls: Array[float] = []
var _render_primitives: Array[float] = []
var _perf_probe: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_perf_probe = get_node_or_null("/root/PerformanceProbe")
	if is_instance_valid(_perf_probe):
		_perf_probe.call("set_enabled", OS.has_feature("mobile") and OS.is_debug_build())
	_camera = Camera2D.new()
	_camera.name = "BaselineCamera"
	_camera.position = reference_position
	_camera.enabled = true
	add_child(_camera)
	_create_controls()
	_apply_mode()


func _exit_tree() -> void:
	if is_instance_valid(_perf_probe):
		_perf_probe.call("set_enabled", false)


func _process(delta: float) -> void:
	_elapsed += delta
	_frame_times.append(delta * 1000.0)
	_process_times.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_physics_times.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_draw_calls.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_render_primitives.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	if _elapsed >= WINDOW_SECONDS:
		_publish_sample()


func get_mode_names() -> Array:
	return MODE_NAMES.duplicate()


func get_mode_index() -> int:
	return _mode


func set_mode(mode: int) -> void:
	_mode = clampi(mode, 0, MODE_NAMES.size() - 1)
	_reset_sample()
	_apply_mode()


func minimap_bounds() -> Rect2:
	if is_instance_valid(_level) and _level.has_method("minimap_bounds"):
		return _level.call("minimap_bounds")
	return Rect2(reference_position - Vector2(800.0, 1200.0), Vector2(1600.0, 2400.0))


func minimap_outline() -> Array:
	if is_instance_valid(_level) and _level.has_method("minimap_outline"):
		return _level.call("minimap_outline")
	return []


func _create_controls() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BaselineControls"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2((get_viewport().get_visible_rect().size.x - 520.0) * 0.5, 110.0)
	panel.custom_minimum_size = Vector2(520.0, 166.0)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	_label = Label.new()
	_label.clip_text = true
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label.name = "BaselineReadout"
	_label.add_theme_font_size_override("font_size", 14)
	_label.text = "ANDROID PERFORMANCE BASELINE"
	column.add_child(_label)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	var next := Button.new()
	next.text = "NEXT MODE"
	next.pressed.connect(_next_mode)
	buttons.add_child(next)
	var previous := Button.new()
	previous.text = "PREVIOUS"
	previous.pressed.connect(_previous_mode)
	buttons.add_child(previous)
	var back := Button.new()
	back.text = "RETURN TO LEVEL 1"
	back.pressed.connect(_return_to_level)
	buttons.add_child(back)


func _next_mode() -> void:
	set_mode((_mode + 1) % MODE_NAMES.size())


func _previous_mode() -> void:
	set_mode((_mode - 1 + MODE_NAMES.size()) % MODE_NAMES.size())


func _apply_mode() -> void:
	if is_instance_valid(_standalone_player):
		remove_child(_standalone_player)
		_standalone_player.queue_free()
		_standalone_player = null
	if is_instance_valid(_level):
		remove_child(_level)
		_level.queue_free()
		_level = null
	_camera.enabled = true
	_camera.position = reference_position
	if _mode == 0:
		_label.text = _mode_status("Empty scene; diagnostic overlay remains visible.")
		return
	if _mode == 2:
		var player_scene := load(PLAYER_SCENE_PATH) as PackedScene
		if player_scene == null:
			return
		var player := player_scene.instantiate() as CharacterBody2D
		player.position = reference_position
		add_child(player)
		_standalone_player = player
		var player_camera := player.get_node_or_null("Camera2D") as Camera2D
		if player_camera != null:
			player_camera.enabled = false
		_label.text = _mode_status("Game player with input/physics; no environment.")
		return
	var level_scene := load(LEVEL_SCENE_PATH) as PackedScene
	if level_scene == null:
		return
	_level = level_scene.instantiate() as Node2D
	add_child(_level)
	var player_node := _level.get_node_or_null("Player") as CharacterBody2D
	if player_node != null:
		player_node.global_position = reference_position
		var level_camera := player_node.get_node_or_null("Camera2D") as Camera2D
		if level_camera != null:
			level_camera.enabled = false
	if _mode == 1:
		_apply_static_background()
	elif _mode == 3:
		_set_immune_state(false, false)
	elif _mode == 4:
		_set_immune_state(true, false)
	elif _mode == 5:
		if is_instance_valid(player_node):
			player_node.set_process(false)
			player_node.set_physics_process(false)
	elif _mode == 6:
		pass
	if _mode >= 7:
		_apply_component_isolation(_mode)
		return
	_label.text = _mode_status("Camera held at the captured Level 1 position; 12 immune cells, 0 minions expected.")


func _apply_static_background() -> void:
	_disable_processing_recursive(_level)
	_set_collision_recursive(_level, false)
	_set_canvas_visibility_recursive(_level, false)
	for node_name: StringName in STATIC_NODE_NAMES:
		var node := _level.get_node_or_null(NodePath(node_name))
		if is_instance_valid(node):
			_set_canvas_visibility_recursive(node, true)
	_label.text = _mode_status("Level 1 static anatomy/lining only; all dynamics disabled.")
	_log_render_inventory()


func _apply_component_isolation(mode: int) -> void:
	_disable_processing_recursive(_level)
	_set_collision_recursive(_level, false)
	_set_canvas_visibility_recursive(_level, false)
	var lining := _level.get_node_or_null("MuscleLining")
	if is_instance_valid(lining) and lining.has_method("set_debug_render_component_mask"):
		var component_mask := 0
		if mode == 16 or mode == 17:
			component_mask = 7
		lining.call("set_debug_render_component_mask", component_mask)

	var visible_roots: Array[StringName] = []
	var details := "Level 1 component isolation; all other visuals and collisions disabled."
	match mode:
		7:
			visible_roots = [&"LevelBackground"]
			details = "Generated full-screen background only; collision disabled."
		8:
			visible_roots = [&"Floor", &"Pocket1"]
			details = "Anatomical tissue polygons only; collision disabled."
		9:
			_set_boundary_collision_only()
			details = "BoundaryWalls collision shapes active; no environment CanvasItems."
		10:
			visible_roots = [&"MuscleLining"]
			if is_instance_valid(lining) and lining.has_method("set_debug_render_component_mask"):
				lining.call("set_debug_render_component_mask", 1)
			details = "Batched lining fill mesh only."
		11:
			visible_roots = [&"MuscleLining"]
			if is_instance_valid(lining) and lining.has_method("set_debug_render_component_mask"):
				lining.call("set_debug_render_component_mask", 4)
			details = "Batched lining nucleus mesh only."
		12:
			visible_roots = [&"MuscleLining"]
			if is_instance_valid(lining) and lining.has_method("set_debug_render_component_mask"):
				lining.call("set_debug_render_component_mask", 2)
			details = "Batched lining antialiased outline only."
		13:
			visible_roots = [&"HUD", &"LevelExit"]
			var hud := _level.get_node_or_null("HUD")
			if is_instance_valid(hud):
				_enable_processing_recursive(hud)
			details = "HUD/minimap and exit overlay only; collision disabled."
		14:
			visible_roots = [&"Turbinate1", &"Turbinate2", &"Turbinate3", &"Cilia"]
			details = "Decorative turbinates and cilia only; collision disabled."
		15:
			visible_roots = _get_shader_item_names()
			details = "CanvasItems with their own ShaderMaterial only."
		16:
			visible_roots = _static_visual_names()
			details = "All static environment visuals; collision disabled."
		17:
			visible_roots = _static_visual_names()
			_set_static_environment_collision(true)
			details = "Same static visuals as previous mode; static collision enabled."

	for root_name: StringName in visible_roots:
		var root_node := _level.get_node_or_null(NodePath(root_name))
		if is_instance_valid(root_node):
			_set_canvas_visibility_recursive(root_node, true)
	_label.text = _mode_status(details)
	_log_render_inventory()


func _static_visual_names() -> Array[StringName]:
	return [
		&"LevelBackground", &"Floor", &"Pocket1", &"Turbinate1",
		&"Turbinate2", &"Turbinate3", &"MuscleLining", &"Cilia"
	]


func _set_boundary_collision_only() -> void:
	var boundary := _level.get_node_or_null("BoundaryWalls") as CollisionObject2D
	if is_instance_valid(boundary):
		boundary.collision_layer = 1
		boundary.collision_mask = 1


func _set_static_environment_collision(enabled: bool) -> void:
	for body_name: StringName in [&"BoundaryWalls", &"Turbinate1Body", &"Turbinate2Body", &"Turbinate3Body"]:
		var body := _level.get_node_or_null(NodePath(body_name))
		if is_instance_valid(body):
			_set_collision_subtree(body, enabled)


func _set_collision_subtree(node: Node, enabled: bool) -> void:
	if node is CollisionObject2D:
		var collision := node as CollisionObject2D
		collision.collision_layer = 1 if enabled else 0
		collision.collision_mask = 1 if enabled else 0
	for child in node.get_children():
		_set_collision_subtree(child, enabled)


func _get_shader_item_names() -> Array[StringName]:
	var result: Array[StringName] = []
	for node in _level.find_children("*", "CanvasItem", true, false):
		var item := node as CanvasItem
		if item.material is ShaderMaterial and _is_environment_visual(item):
			result.append(StringName(item.name))
	return result


func _is_environment_visual(item: CanvasItem) -> bool:
	for root_name: StringName in _static_visual_names():
		var root_node := _level.get_node_or_null(NodePath(root_name))
		if is_instance_valid(root_node) and (item == root_node or root_node.is_ancestor_of(item)):
			return true
	return false


func _disable_processing_recursive(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	for child in node.get_children():
		_disable_processing_recursive(child)


func _enable_processing_recursive(node: Node) -> void:
	node.set_process(true)
	node.set_physics_process(true)
	for child in node.get_children():
		_enable_processing_recursive(child)


func _set_canvas_visibility_recursive(node: Node, visible: bool) -> void:
	if node != _level:
		if node is CanvasLayer:
			(node as CanvasLayer).visible = visible
		if node is CanvasItem:
			(node as CanvasItem).visible = visible
	for child in node.get_children():
		_set_canvas_visibility_recursive(child, visible)


func _log_render_inventory() -> void:
	if not is_instance_valid(_level):
		return
	var polygon_count := 0
	var polygon_vertices := 0
	var shader_items := 0
	var canvas_items := 0
	var collision_shapes := 0
	var alpha_items := 0
	var canvas_groups := 0
	var sub_viewports := 0
	var shader_paths: Array[String] = []
	for node in _level.find_children("*", "Node", true, false):
		if node is Polygon2D:
			polygon_count += 1
			polygon_vertices += (node as Polygon2D).polygon.size()
		if node is CanvasItem:
			canvas_items += 1
			var item := node as CanvasItem
			if item.material is ShaderMaterial:
				shader_items += 1
				shader_paths.append(String(item.get_path()))
			if item.modulate.a < 0.999 or item.self_modulate.a < 0.999:
				alpha_items += 1
		if node is CollisionShape2D or node is CollisionPolygon2D:
			collision_shapes += 1
		if node is CanvasGroup:
			canvas_groups += 1
		if node is SubViewport:
			sub_viewports += 1
	var lining := _level.get_node_or_null("MuscleLining")
	var lining_stats: Dictionary = lining.call("get_batched_geometry_stats") if is_instance_valid(lining) and lining.has_method("get_batched_geometry_stats") else {}
	print((
		"ANDROID_RENDER_INVENTORY mode=%s canvas_items=%d polygons=%d polygon_vertices=%d "
		+ "shader_items=%d shader_paths=%s alpha_items=%d collision_shapes=%d "
		+ "canvas_groups=%d sub_viewports=%d lining=%s"
	) % [
			MODE_NAMES[_mode], canvas_items, polygon_count, polygon_vertices,
			shader_items, shader_paths, alpha_items, collision_shapes,
			canvas_groups, sub_viewports, lining_stats
	])


func _set_immune_state(visible: bool, simulate: bool) -> void:
	for group_name in [&"immune_cells", &"nkt_cells"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if node is CanvasItem:
				(node as CanvasItem).visible = visible
			_set_processing_recursive(node, simulate)
			if not simulate:
				_set_collision_recursive(node, false)


func _set_processing_recursive(node: Node, enabled: bool) -> void:
	node.set_process(enabled)
	node.set_physics_process(enabled)
	for child in node.get_children():
		_set_processing_recursive(child, enabled)


func _set_collision_recursive(node: Node, enabled: bool) -> void:
	if node is CollisionObject2D:
		var collision := node as CollisionObject2D
		collision.collision_layer = 1 if enabled else 0
		collision.collision_mask = 1 if enabled else 0
	for child in node.get_children():
		_set_collision_recursive(child, enabled)


func _return_to_level() -> void:
	var level_scene := load(LEVEL_SCENE_PATH) as PackedScene
	if level_scene == null:
		return
	var level := level_scene.instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	queue_free()


func _mode_status(details: String) -> String:
	return "MODE %d / %d: %s\n%s\nWaiting for a %d-second sample window." % [
		_mode + 1, MODE_NAMES.size(), MODE_NAMES[_mode], details, int(WINDOW_SECONDS)
	]


func _publish_sample() -> void:
	if _frame_times.is_empty():
		_reset_sample()
		return
	var sorted_frames := _frame_times.duplicate()
	sorted_frames.sort()
	var average_fps := float(_frame_times.size()) / _elapsed
	var process_ms := _mean(_process_times)
	var physics_ms := _mean(_physics_times)
	var calls_avg := _mean(_draw_calls)
	var calls_peak := _max(_draw_calls)
	var primitives_avg := _mean(_render_primitives)
	var primitives_peak := _max(_render_primitives)
	var system_data: Dictionary = _perf_probe.call("consume_window") if is_instance_valid(_perf_probe) else {}
	var immune_count := get_tree().get_nodes_in_group("immune_cells").size()
	var minion_count := get_tree().get_nodes_in_group("minions").size()
	var line := (
		"ANDROID_BASELINE_SAMPLE mode=%s window_s=%.2f frames=%d fps=%.2f "
		+ "p50=%.2f p90=%.2f p99=%.2f process_ms=%.2f physics_ms=%.2f "
		+ "draw_avg=%.0f draw_peak=%.0f primitives_avg=%.0f primitives_peak=%.0f "
		+ "nodes=%d bodies=%d immune=%d minions=%d systems=%s"
	) % [
		MODE_NAMES[_mode], _elapsed, _frame_times.size(), average_fps,
		_percentile(sorted_frames, 0.50), _percentile(sorted_frames, 0.90),
		_percentile(sorted_frames, 0.99), process_ms, physics_ms, calls_avg,
		calls_peak, primitives_avg, primitives_peak,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS), immune_count,
		minion_count, system_data
	]
	print(line)
	_label.text = _mode_status(
		"FPS %.2f, p50/p90/p99 %.1f/%.1f/%.1f ms; process/physics %.2f/%.2f ms; calls %.0f/%.0f; immune/minions %d/%d\nScript samples: %s" % [
			average_fps, _percentile(sorted_frames, 0.50), _percentile(sorted_frames, 0.90),
			_percentile(sorted_frames, 0.99), process_ms, physics_ms, calls_avg,
			calls_peak, immune_count, minion_count, system_data
		]
	)
	_reset_sample()


func _reset_sample() -> void:
	_elapsed = 0.0
	_frame_times.clear()
	_process_times.clear()
	_physics_times.clear()
	_draw_calls.clear()
	_render_primitives.clear()
	if is_instance_valid(_perf_probe):
		_perf_probe.call("consume_window")


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())


func _max(values: Array[float]) -> float:
	var maximum := 0.0
	for value in values:
		maximum = maxf(maximum, value)
	return maximum


func _percentile(sorted_values: Array[float], percentile: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var index := clampi(
		ceili(float(sorted_values.size()) * percentile) - 1,
		0,
		sorted_values.size() - 1
	)
	return sorted_values[index]
