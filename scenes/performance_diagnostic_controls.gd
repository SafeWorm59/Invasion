extends Control
## Temporary, reversible Android rendering comparisons. The controller is
## attached only to debug mobile builds and always restores its changes.

const MODE_NAMES := [
	"BASE",
	"LOW RES",
	"LINING OFF",
	"SHADERS OFF",
	"IMMUNE OFF",
	"HUD OFF",
	"PARTICLES OFF",
	"PERF UI OFF",
	"ORIGINAL LINING",
	"PERF BASELINE",
	"TISSUE OFF",
	"DENDRITIC OFF",
	"MACROPHAGE OFF",
	"NEUTROPHIL OFF",
]

var _mode: int = 0
var _saved_visibility: Dictionary = {}
var _saved_renderer_states: Dictionary = {}
var _original_content_size: Vector2i
var _original_scale_mode: int
var _original_scale_factor: float
var _button: OptionButton
var _hud: Node
var _menu_button: Button
var _menu_expanded: bool = false


func _ready() -> void:
	_hud = get_parent()
	_original_content_size = get_window().content_scale_size
	_original_scale_mode = get_window().content_scale_mode
	_original_scale_factor = get_window().content_scale_factor
	name = "PerformanceDiagnosticControls"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(0.0, 0.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button = OptionButton.new()
	_button.name = "DiagnosticModeButton"
	for i in range(MODE_NAMES.size()):
		_button.add_item(MODE_NAMES[i], i)
	_button.select(0)
	_button.custom_minimum_size = Vector2(142.0, 38.0)
	_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_button.item_selected.connect(set_diagnostic_mode)
	add_child(_button)

	_menu_button = Button.new()
	_menu_button.name = "DiagnosticsMenuButton"
	_menu_button.text = "Diagnostics +"
	_menu_button.custom_minimum_size = Vector2(150.0, 38.0)
	_menu_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_button.pressed.connect(_toggle_menu)
	add_child(_menu_button)

	_position_button()
	_update_menu_visibility()
	get_viewport().size_changed.connect(_position_button)


func _exit_tree() -> void:
	_restore_mode()
	if is_instance_valid(get_viewport()) and get_viewport().size_changed.is_connected(_position_button):
		get_viewport().size_changed.disconnect(_position_button)


func _process(_delta: float) -> void:
	if _mode == 6:
		_hide_particles_in_scene(get_tree().current_scene)


func set_diagnostic_mode(mode: int) -> void:
	_mode = clampi(mode, 0, MODE_NAMES.size() - 1)
	print("ANDROID_DIAG_MODE index=%d name=%s" % [_mode, MODE_NAMES[_mode]])
	_restore_mode()
	if _mode != 0:
		_apply_mode(_mode)
	if is_instance_valid(_button):
		_button.select(_mode)
	_update_menu_visibility()


func get_diagnostic_mode() -> int:
	return _mode


func _cycle_mode() -> void:
	set_diagnostic_mode((_mode + 1) % MODE_NAMES.size())


func _position_button() -> void:
	if not is_instance_valid(_button):
		return

	var health := _hud.get_node_or_null("HealthPanel") as Control
	if not is_instance_valid(health):
		return

	var base := health.position + Vector2(0.0, health.size.y + 8.0)

	if is_instance_valid(_menu_button):
		_menu_button.position = base

	_button.position = base + Vector2(82.0, 44.0)

	var perf := _hud.get_node_or_null("PerformanceDiagnosticsToggle") as Button
	if is_instance_valid(perf):
		perf.position = base + Vector2(0.0, 44.0)


func _toggle_menu() -> void:
	_menu_expanded = not _menu_expanded
	_update_menu_visibility()


func _update_menu_visibility() -> void:
	if is_instance_valid(_menu_button):
		_menu_button.text = "Diagnostics -" if _menu_expanded else "Diagnostics +"

	if is_instance_valid(_button):
		_button.visible = _menu_expanded

	var perf := _hud.get_node_or_null("PerformanceDiagnosticsToggle") as Button
	if is_instance_valid(perf):
		perf.visible = _menu_expanded and _mode != 7



func _apply_mode(mode: int) -> void:
	if mode == 1:
		var window := get_window()
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		window.content_scale_size = _original_content_size
		window.content_scale_factor = _original_scale_factor
		return

	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return
	match mode:
		2:
			_set_matching_visibility(scene, func(node: Node) -> bool:
				var key := node.name.to_lower()
				return key.contains("lining") or key == "musclelining"
			)
		3:
			_set_matching_visibility(scene, func(node: Node) -> bool:
				if node == _hud or _hud.is_ancestor_of(node):
					return false
				var item := node as CanvasItem
				return item != null and item.material is ShaderMaterial
			)
		4:
			_set_group_visibility("immune_cells", false)
			_set_group_visibility("nkt_cells", false)
		5:
			_set_hud_visibility(false)
		6:
			_hide_particles_in_scene(scene)
		7:
			if _hud.has_method("set_performance_diagnostics_ui_visible"):
				_hud.call("set_performance_diagnostics_ui_visible", false)
			else:
				for node in _hud.get_children():
					if node.name in ["PerformanceDiagnostics", "PerformanceDiagnosticsToggle"]:
						_set_item_visible(node, false)
		8:
			for node in scene.find_children("*", "Node2D", true, false):
				if node.name == "MuscleLining" and node.has_method("set_batched_renderer_enabled"):
					_saved_renderer_states[node.get_instance_id()] = [weakref(node), bool(node.get("batched_renderer_enabled"))]
					node.call("set_batched_renderer_enabled", false)
					break
		9:
			_open_performance_baseline(scene)
		10:
			var tissue := scene.get_node_or_null("Environment/Tissue") as CanvasItem
			if is_instance_valid(tissue):
				_set_item_visible(tissue, false)
				print("ANDROID_TISSUE_ISOLATION matched=1")
			else:
				print("ANDROID_TISSUE_ISOLATION matched=0")


		11:
			_set_group_visibility("dendritic_cells", false)
		12:
			_set_group_visibility("macrophages", false)
		13:
			_set_group_visibility("neutrophils", false)

func _hide_particles_in_scene(scene: Node) -> void:
	if not is_instance_valid(scene):
		return
	_set_matching_visibility(scene, func(node: Node) -> bool:
		return (
			node.name.to_lower().contains("particle")
			or node is GPUParticles2D
			or node is CPUParticles2D
		)
	)
	_set_group_visibility("cytokine_particles", false)


func _open_performance_baseline(scene: Node) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var start_position := player.global_position if is_instance_valid(player) else Vector2.ZERO
	var baseline := preload("res://scenes/android_perf_baseline.tscn").instantiate()
	baseline.name = "AndroidPerformanceBaseline"
	baseline.set("reference_position", start_position)
	get_tree().root.add_child(baseline)
	get_tree().current_scene = baseline
	scene.queue_free()


func _set_matching_visibility(scene: Node, predicate: Callable) -> void:
	for node in scene.find_children("*", "CanvasItem", true, false):
		if predicate.call(node):
			_set_item_visible(node, false)


func _set_group_visibility(group_name: StringName, visible: bool) -> void:
	for node in get_tree().get_nodes_in_group(group_name):
		_set_item_visible(node, visible)


func _set_hud_visibility(visible: bool) -> void:
	if not is_instance_valid(_hud):
		return
	for node in _hud.find_children("*", "CanvasItem", true, false):
		if (
			node == self
			or self.is_ancestor_of(node)
			or node == _button
			or node.name == "PerformanceDiagnostics"
			or node.name == "PerformanceDiagnosticsToggle"
			or _is_performance_readout(node)
		):
			continue
		_set_item_visible(node, visible)


func _is_performance_readout(node: Node) -> bool:
	var panel := _hud.get_node_or_null("PerformanceDiagnostics")
	return is_instance_valid(panel) and (node == panel or panel.is_ancestor_of(node))


func _set_item_visible(node: Node, visible: bool) -> void:
	var item := node as CanvasItem
	if item == null:
		return
	if not _saved_visibility.has(item.get_instance_id()):
		_saved_visibility[item.get_instance_id()] = [weakref(item), item.visible]
	item.visible = visible


func _restore_mode() -> void:
	for entry: Array in _saved_renderer_states.values():
		var reference: WeakRef = entry[0]
		var node := reference.get_ref() as Node
		if is_instance_valid(node) and node.has_method("set_batched_renderer_enabled"):
			node.call("set_batched_renderer_enabled", bool(entry[1]))
	_saved_renderer_states.clear()
	for entry: Array in _saved_visibility.values():
		var reference: WeakRef = entry[0]
		var item := reference.get_ref() as CanvasItem
		if is_instance_valid(item):
			item.visible = bool(entry[1])
	_saved_visibility.clear()
	if is_instance_valid(get_window()):
		get_window().content_scale_size = _original_content_size
		get_window().content_scale_mode = _original_scale_mode
		get_window().content_scale_factor = _original_scale_factor
	if is_instance_valid(_hud) and _hud.has_method("set_performance_diagnostics_ui_visible"):
		_hud.call(
			"set_performance_diagnostics_ui_visible",
			true
		)
