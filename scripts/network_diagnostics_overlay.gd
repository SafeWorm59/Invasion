extends CanvasLayer

const REFRESH_INTERVAL: float = 0.25
const MOBILE_TOGGLE_SIZE := Vector2(58.0, 32.0)
const MOBILE_TOGGLE_CANDIDATES: Array[Vector2] = [
	Vector2(0.5, 0.24),
	Vector2(0.5, 0.34),
	Vector2(0.5, 0.48),
	Vector2(0.5, 0.90),
]
const UISafeArea := preload("res://scripts/ui_safe_area.gd")

@export var mobile_toggle_enabled: bool = false

var _panel: PanelContainer
var _label: Label
var _mobile_toggle: Button
var _refresh_remaining: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	add_to_group("network_diagnostics_overlay")
	_panel = PanelContainer.new()
	_panel.position = Vector2(12.0, 12.0)
	_panel.custom_minimum_size = Vector2(310.0, 0.0)
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.04, 0.06, 0.9)
	panel_style.set_content_margin_all(10.0)
	_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(_panel)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 14)
	_label.text = "Network diagnostics (%s to close)" % _toggle_hint()
	_panel.add_child(_label)
	if mobile_toggle_enabled:
		_create_mobile_toggle()
	get_viewport().size_changed.connect(_position_mobile_toggle)


func _create_mobile_toggle() -> void:
	_mobile_toggle = Button.new()
	_mobile_toggle.name = "MobileDiagnosticsToggle"
	_mobile_toggle.text = "PERF"
	_mobile_toggle.visible = false
	_mobile_toggle.tooltip_text = "Toggle performance diagnostics"
	_mobile_toggle.custom_minimum_size = MOBILE_TOGGLE_SIZE
	_mobile_toggle.focus_mode = Control.FOCUS_NONE
	_mobile_toggle.mouse_filter = Control.MOUSE_FILTER_STOP
	_mobile_toggle.add_theme_font_size_override("font_size", 12)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.04, 0.06, 0.72)
	style.set_corner_radius_all(7)
	style.set_content_margin_all(4.0)
	_mobile_toggle.add_theme_stylebox_override("normal", style)
	var hover_style := style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color(0.07, 0.10, 0.13, 0.9)
	_mobile_toggle.add_theme_stylebox_override("hover", hover_style)
	_mobile_toggle.add_theme_stylebox_override("pressed", hover_style)
	_mobile_toggle.pressed.connect(toggle_overlay)
	add_child(_mobile_toggle)
	_position_mobile_toggle()


func _position_mobile_toggle() -> void:
	if not is_instance_valid(_mobile_toggle):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var safe_rect := UISafeArea.get_safe_rect(viewport_size)
	for normalized_position in MOBILE_TOGGLE_CANDIDATES:
		var center := (
			safe_rect.position + safe_rect.size * normalized_position
		)
		var candidate_rect := Rect2(
			center - MOBILE_TOGGLE_SIZE * 0.5,
			MOBILE_TOGGLE_SIZE
		)
		if not safe_rect.encloses(candidate_rect):
			continue
		if _overlaps_mobile_controls(candidate_rect.grow(8.0)):
			continue
		_mobile_toggle.position = candidate_rect.position
		_mobile_toggle.size = MOBILE_TOGGLE_SIZE
		_mobile_toggle.visible = true
		return
	_mobile_toggle.visible = false


func _overlaps_mobile_controls(rect: Rect2) -> bool:
	var controls := get_tree().get_first_node_in_group("mobile_controls")
	if (
		not is_instance_valid(controls)
		or controls.get("enabled_for_preview") != true
		or controls.get("edit_mode") == true
	):
		return false
	for control_name in ["joystick", "infect", "follow", "capture", "defend"]:
		var control_rect: Rect2 = controls.call(
			"get_control_rect",
			control_name
		)
		if control_rect.has_area() and rect.intersects(control_rect):
			return true
	return false


func _process(delta: float) -> void:
	if not _panel.visible:
		return
	_refresh_remaining -= delta
	if _refresh_remaining > 0.0:
		return
	_refresh_remaining = REFRESH_INTERVAL
	_update_diagnostics(delta)


func _unhandled_input(event: InputEvent) -> void:
	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and event.keycode == KEY_F3
	):
		toggle_overlay()
		get_viewport().set_input_as_handled()


func toggle_overlay() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		_refresh_remaining = 0.0


func _toggle_hint() -> String:
	if is_instance_valid(_mobile_toggle) and _mobile_toggle.visible:
		return "PERF / F3"
	return "F3"


func _update_diagnostics(frame_delta: float) -> void:
	var diagnostics: Dictionary = (
		MultiplayerSession.get_performance_diagnostics()
	)
	var minion_count := get_tree().get_nodes_in_group("minions").size()
	var immune_cell_count := (
		get_tree().get_nodes_in_group("immune_cells").size()
		+ get_tree().get_nodes_in_group("nkt_cells").size()
	)
	var cytokine_count := (
		get_tree().get_nodes_in_group("cytokine_particles").size()
	)
	var latency_ms := float(diagnostics.get("latency_ms", -1.0))
	var movement_age_msec := int(
		diagnostics.get("movement_state_age_msec", -1)
	)
	var latency_text := (
		"%.0f ms" % latency_ms if latency_ms >= 0.0 else "n/a"
	)
	var movement_age_text := (
		"%d ms" % movement_age_msec if movement_age_msec >= 0 else "n/a"
	)
	var frame_time_ms := frame_delta * 1000.0
	var physics_time_ms := float(
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	) * 1000.0
	var memory_mib := float(
		Performance.get_monitor(Performance.MEMORY_STATIC)
	) / (1024.0 * 1024.0)
	_label.text = (
		"%s network diagnostics\n"
		+ "FPS: %d | Frame: %.1f ms | Physics: %.1f ms\n"
		+ "Memory: %.1f MiB | RTT: %s\n"
		+ "Tracked packets/s: in %.1f / out %.1f\n"
		+ "Tracked traffic: in %.1f / out %.1f KiB/s\n"
		+ "Entities: %d | Immune: %d | Minions: %d | Chemical: %d\n"
		+ "Movement age: %s"
	) % [
		_toggle_hint(),
		Engine.get_frames_per_second(),
		frame_time_ms,
		physics_time_ms,
		memory_mib,
		latency_text,
		float(diagnostics.get("incoming_packets_per_second", 0.0)),
		float(diagnostics.get("outgoing_packets_per_second", 0.0)),
		float(diagnostics.get("incoming_kib_per_second", 0.0)),
		float(diagnostics.get("outgoing_kib_per_second", 0.0)),
		int(diagnostics.get("active_entity_count", 0)),
		immune_cell_count,
		minion_count,
		cytokine_count,
		movement_age_text,
	]
