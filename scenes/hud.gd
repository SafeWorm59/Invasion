
extends CanvasLayer

@onready var _perf_probe: Node = get_node_or_null("/root/PerformanceProbe")

const Minimap := preload("res://scenes/minimap.gd")
const LungsMap := preload("res://scenes/lungs_map.gd")
const MobileControls := preload("res://scenes/mobile_controls.gd")
const UISafeArea := preload("res://scripts/ui_safe_area.gd")
const FOLLOW_ICON: Texture2D = preload("res://assets/ui/follow.svg")
const CAPTURE_ICON: Texture2D = preload("res://assets/ui/capture.svg")
const DEFEND_ICON: Texture2D = preload("res://assets/ui/defend.svg")
const JOIN_ATTACK_ICON: Texture2D = preload("res://assets/ui/join_attack.svg")
const ENEMY_GROUPS: Array[String] = ["immune_cells", "nkt_cells"]
const CONTEXT_SCAN_INTERVAL: float = 0.1
const DIAGNOSTICS_UPDATE_INTERVAL: float = 5.0
const PERFORMANCE_SAMPLE_WINDOW_SECONDS: float = 5.0

@export var performance_diagnostics_enabled: bool = false

@onready var follow_button: Button = $CommandButtons/VBoxContainer/FollowButton
@onready var capture_button: Button = $CommandButtons/VBoxContainer/CaptureButton
@onready var defend_button: Button = $CommandButtons/VBoxContainer/DefendButton
@onready var health_label: Label = $HealthPanel/HealthLayout/HealthHeader/HealthLabel
@onready var health_bar: ProgressBar = $HealthPanel/HealthLayout/HealthBar
@onready var health_panel: PanelContainer = $HealthPanel
@onready var pause_button: Button = $HealthPanel/HealthLayout/HealthHeader/PauseButton

var objective_panel: PanelContainer
var objective_label: Label
var objective_bar: ProgressBar
var objective_status: Label

var context_action_button: Button
var _context_button_icon: TextureRect
var _context_button_label: Label
var nearby_target: Node2D = null
var _context_is_join_attack: bool = false
var _context_button_opacity: float = 0.85
var _join_target_lost_time: float = 0.0

var objective_name: String = "HOST CELLS"

var notification_box: VBoxContainer
var _notification_cooldowns: Dictionary = {}
var _pause_overlay: Control
var _paused_by_hud: bool = false
var _tree_was_paused_before_menu: bool = false
var _last_pause_input_msec: int = -1000
var _mobile_controls: MobileControls
var _minimap: Minimap
var _exit_direction_overlay: Control
var _exit_direction_arrow: Polygon2D
var _exit_direction_label: Label
var _active_command: String = "follow"
var _context_scan_timer: float = 0.0
var _exit_direction_update_timer: float = 0.0
var _performance_panel: PanelContainer
var _performance_label: Label
var _diagnostics_update_timer: float = 0.0
var _diagnostic_elapsed: float = 0.0
var _diagnostic_frame_times: Array[float] = []
var _diagnostic_process_times: Array[float] = []
var _diagnostic_physics_times: Array[float] = []
var _diagnostic_draw_calls: Array[float] = []
var _performance_toggle_button: Button
var _performance_ui_visible: bool = true
var _teammate_panel: PanelContainer
var _teammate_rows: VBoxContainer
var _low_health_vignette: Node
var _readiness_overlay: Control
var _local_multiplayer_role: String = "virus"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("hud")

	follow_button.pressed.connect(_on_follow_button_pressed)
	capture_button.pressed.connect(_on_capture_button_pressed)
	defend_button.pressed.connect(_on_defend_button_pressed)
	pause_button.pressed.connect(_on_pause_button_pressed)
	_setup_command_button(follow_button, FOLLOW_ICON, "FOLLOW")
	_setup_command_button(capture_button, CAPTURE_ICON, "CAPTURE")
	_setup_command_button(defend_button, DEFEND_ICON, "DEFEND")
	_refresh_command_button_styles()
	_style_pause_button()

	update_player_health(100, 100)
	create_objective_display()
	create_notification_display()
	_create_teammate_health_panel()
	var vignette_script := preload("res://scenes/low_health_vignette.gd") as GDScript
	_low_health_vignette = vignette_script.new() as Node
	add_child(_low_health_vignette)
	MultiplayerSession.status_changed.connect(_on_multiplayer_status_changed)
	MultiplayerSession.match_finished.connect(_show_multiplayer_match_result)

	# Reusable level minimap, pinned to the top-right corner.
	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	add_child(_minimap)

	_create_exit_direction_indicator()

	_mobile_controls = MobileControls.new()
	_mobile_controls.name = "MobileControls"
	add_child(_mobile_controls)
	_mobile_controls.bind_command_buttons(follow_button, capture_button, defend_button)
	var use_mobile_controls := OS.has_feature("mobile") or GameManager.mobile_controls_preview_on_desktop
	$CommandButtons.visible = not use_mobile_controls
	_mobile_controls.enabled_for_preview = use_mobile_controls
	_mobile_controls.visible = use_mobile_controls
	_mobile_controls.set_active_command(_active_command)
	_mobile_controls.set_context_action(false)
	if not use_mobile_controls:
		_create_context_action_button()
	_create_performance_diagnostics()
	if OS.has_feature("mobile") and OS.is_debug_build():
		var diagnostic_controls := Control.new()
		diagnostic_controls.set_script(
			preload("res://scenes/performance_diagnostic_controls.gd")
		)
		add_child(diagnostic_controls)
	get_viewport().size_changed.connect(_fit_to_safe_area)
	_fit_to_safe_area()
	call_deferred("_configure_multiplayer_role")
	call_deferred("_start_level_tutorial")


func _start_level_tutorial() -> void:
	TutorialManager.start_for_current_level(self)


func _configure_multiplayer_role() -> void:
	if not MultiplayerSession.is_session_active:
		return
	_local_multiplayer_role = MultiplayerSession.get_local_player_role()
	var is_dendritic := _local_multiplayer_role == "dendritic"
	$CommandButtons.visible = not is_dendritic and not _mobile_controls.visible
	if is_instance_valid(_mobile_controls):
		_mobile_controls.set_role(_local_multiplayer_role)
	if is_instance_valid(context_action_button):
		context_action_button.visible = is_dendritic or not _mobile_controls.visible
	_refresh_context_action_button()
	update_player_health(
		int(MultiplayerSession.get_player_health(multiplayer.get_unique_id()).get("health", 100)),
		int(MultiplayerSession.get_player_health(multiplayer.get_unique_id()).get("max_health", 100))
	)
	if is_dendritic:
		objective_label.text = "DEFENSIVE OBJECTIVE"
		objective_status.text = "Stop viruses completing replication and emerging."
	else:
		objective_label.text = "VIRUS OBJECTIVE"
		objective_status.text = "Complete replication and emerge from all 10 host cells."


func set_tutorial_input_suspended(suspended: bool) -> void:
	if is_instance_valid(_mobile_controls):
		_mobile_controls.suspend_input(suspended)


func get_tutorial_control_rect(control_name: String) -> Rect2:
	if control_name == "pause" and is_instance_valid(pause_button):
		return pause_button.get_global_rect()
	if is_instance_valid(_mobile_controls) and _mobile_controls.visible:
		return _mobile_controls.get_control_rect(control_name)
	if control_name == "infect" and is_instance_valid(context_action_button):
		return context_action_button.get_global_rect()
	return Rect2()


func _get_controlled_player() -> Node2D:
	if MultiplayerSession.is_session_active:
		return MultiplayerSession.get_local_player()
	return get_tree().get_first_node_in_group("player") as Node2D


func _fit_to_safe_area() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var safe_rect := UISafeArea.get_safe_rect(viewport_size)
	var health_width := minf(356.0, maxf(220.0, safe_rect.size.x - 40.0))
	health_panel.position = safe_rect.position + Vector2(20.0, 20.0)
	health_panel.size = Vector2(health_width, 96.0)
	health_bar.custom_minimum_size.x = minf(220.0, health_width - 32.0)
	var health_font_size := 16
	if health_width < 300.0:
		health_font_size = 12
	elif health_width < 340.0:
		health_font_size = 14
	health_label.add_theme_font_size_override("font_size", health_font_size)
	if is_instance_valid(_teammate_panel):
		_teammate_panel.position = safe_rect.position + Vector2(20.0, 124.0)
		var teammate_height := clampf(
			_teammate_panel.get_combined_minimum_size().y,
			0.0,
			safe_rect.size.y - 260.0
		)
		_teammate_panel.size = Vector2(health_width, teammate_height)

	_position_context_action_button(safe_rect)

	if is_instance_valid(objective_panel):
		var objective_width := minf(360.0, maxf(280.0, safe_rect.size.x - 32.0))
		var center_delta_x := safe_rect.get_center().x - viewport_size.x * 0.5
		objective_panel.offset_left = center_delta_x - objective_width * 0.5
		objective_panel.offset_right = center_delta_x + objective_width * 0.5
		objective_panel.offset_top = safe_rect.position.y + 20.0
		objective_panel.offset_bottom = safe_rect.position.y + 115.0
		objective_bar.custom_minimum_size.x = objective_width - 40.0

	if is_instance_valid(_minimap):
		_minimap.apply_safe_area(safe_rect, viewport_size)

	if is_instance_valid(_performance_panel):
		_performance_panel.anchor_left = 0.0
		_performance_panel.anchor_right = 0.0
		_performance_panel.anchor_top = 0.0
		_performance_panel.anchor_bottom = 0.0
		_performance_panel.offset_left = health_panel.position.x
		_performance_panel.offset_right = (
			_performance_panel.offset_left + 370.0
		)
		_performance_panel.offset_top = (
			health_panel.position.y + health_panel.size.y + 98.0
		)
		_performance_panel.offset_bottom = (
			_performance_panel.offset_top + 150.0
		)
	if is_instance_valid(_performance_toggle_button):
		_performance_toggle_button.position = health_panel.position + Vector2(0.0, health_panel.size.y + 52.0)

	if is_instance_valid(notification_box):
		var center_delta_x := safe_rect.get_center().x - viewport_size.x * 0.5
		notification_box.offset_left = center_delta_x - 280.0
		notification_box.offset_right = center_delta_x + 280.0
		notification_box.offset_top = safe_rect.end.y - viewport_size.y - 176.0
		notification_box.offset_bottom = safe_rect.end.y - viewport_size.y - 96.0


func _create_teammate_health_panel() -> void:
	_teammate_panel = PanelContainer.new()
	_teammate_panel.name = "TeammateHealthPanel"
	_teammate_panel.visible = MultiplayerSession.is_session_active
	_teammate_panel.add_theme_stylebox_override(
		"panel",
		UIThemeHelper.create_panel_style(Color("#35131F"), Color("#F06489"), 10)
	)
	add_child(_teammate_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_teammate_panel.add_child(margin)

	_teammate_rows = VBoxContainer.new()
	_teammate_rows.add_theme_constant_override("separation", 4)
	margin.add_child(_teammate_rows)
	_refresh_teammate_health()
	MultiplayerSession.roster_changed.connect(_refresh_teammate_health)
	MultiplayerSession.roster_changed.connect(_refresh_local_network_health)


func _refresh_teammate_health() -> void:
	if not is_instance_valid(_teammate_panel) or not is_instance_valid(_teammate_rows):
		return
	var teammate_ids: Array[int] = []
	var local_peer := multiplayer.get_unique_id()
	if MultiplayerSession.is_session_active:
		for peer_id in MultiplayerSession.get_lobby_peer_ids():
			if peer_id != local_peer:
				teammate_ids.append(peer_id)
	_teammate_panel.visible = not teammate_ids.is_empty()
	for child in _teammate_rows.get_children():
		child.queue_free()
	if teammate_ids.is_empty():
		_teammate_panel.size = Vector2.ZERO
		return

	var title := Label.new()
	title.text = "TEAM HEALTH"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 12)
	_teammate_rows.add_child(title)

	for peer_id in teammate_ids:
		var health := MultiplayerSession.get_player_health(peer_id)
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		_teammate_rows.add_child(row)
		var label := Label.new()
		var display_name := MultiplayerSession.get_display_name(peer_id)
		display_name += " (%s)" % String(MultiplayerSession.get_player_role(peer_id)).to_upper()
		if peer_id == 1:
			display_name += " (Host)"
		if bool(health.get("defeated", false)):
			label.text = "%s: DEFEATED" % display_name
		else:
			label.text = "%s: %d / %d" % [
				display_name,
				int(health.get("health", 100)),
				int(health.get("max_health", 100)),
			]
		label.add_theme_font_size_override("font_size", 12)
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.min_value = 0
		bar.max_value = maxi(int(health.get("max_health", 100)), 1)
		bar.value = int(health.get("health", 100))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(180.0, 10.0)
		_style_health_bar(bar)
		row.add_child(bar)
	_fit_to_safe_area()


func _create_exit_direction_indicator() -> void:
	_exit_direction_overlay = Control.new()
	_exit_direction_overlay.name = "ExitDirectionIndicator"
	_exit_direction_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_direction_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_exit_direction_overlay)

	_exit_direction_arrow = Polygon2D.new()
	_exit_direction_arrow.polygon = PackedVector2Array([
		Vector2(0.0, -18.0),
		Vector2(-9.0, 7.0),
		Vector2(-3.5, 4.0),
		Vector2(0.0, 10.0),
		Vector2(3.5, 4.0),
		Vector2(9.0, 7.0),
	])
	_exit_direction_arrow.color = Color("#72FF9B")
	_exit_direction_arrow.visible = false
	_exit_direction_overlay.add_child(_exit_direction_arrow)

	_exit_direction_label = Label.new()
	_exit_direction_label.text = "EXIT"
	_exit_direction_label.size = Vector2(64.0, 22.0)
	_exit_direction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_direction_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_exit_direction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_direction_label.add_theme_font_size_override("font_size", 14)
	_exit_direction_label.add_theme_color_override("font_color", Color.WHITE)
	_exit_direction_label.add_theme_color_override("font_outline_color", Color("#160910"))
	_exit_direction_label.add_theme_constant_override("outline_size", 4)
	_exit_direction_label.visible = false
	_exit_direction_overlay.add_child(_exit_direction_label)


func _style_pause_button() -> void:
	pause_button.custom_minimum_size = Vector2(50.0, 50.0)
	pause_button.tooltip_text = "PAUSE"
	pause_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pause_button.add_theme_stylebox_override(
		"normal",
		_create_pause_button_style(Color("#35131F"), Color("#F06489"))
	)
	pause_button.add_theme_stylebox_override(
		"hover",
		_create_pause_button_style(Color("#4A1A2B"), Color("#FF8FA9"))
	)
	pause_button.add_theme_stylebox_override(
		"pressed",
		_create_pause_button_style(Color("#27101A"), Color("#E04F78"))
	)
	pause_button.add_theme_stylebox_override(
		"focus",
		_create_pause_button_style(Color("#4A1A2B"), Color("#FF8FA9"))
	)


func _create_pause_button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


func _update_exit_direction_indicator() -> void:
	if not is_instance_valid(_exit_direction_arrow) or not is_instance_valid(_exit_direction_label):
		return

	var exit_node: Node2D = null
	for node in get_tree().get_nodes_in_group("level_exit"):
		if (
			is_instance_valid(node)
			and node is Node2D
			and node.has_meta("exit_unlocked")
			and bool(node.get_meta("exit_unlocked"))
		):
			exit_node = node as Node2D
			break

	var player := _get_controlled_player()
	if exit_node == null or not is_instance_valid(player):
		_exit_direction_arrow.visible = false
		_exit_direction_label.visible = false
		return

	var viewport_size := get_viewport().get_visible_rect().size
	var safe_rect := UISafeArea.get_safe_rect(viewport_size)
	var margin := 44.0
	var indicator_rect := Rect2(
		safe_rect.position + Vector2.ONE * margin,
		safe_rect.size - Vector2.ONE * margin * 2.0
	)
	if indicator_rect.size.x <= 0.0 or indicator_rect.size.y <= 0.0:
		indicator_rect = Rect2(
			Vector2.ONE * margin,
			viewport_size - Vector2.ONE * margin * 2.0
		)

	var canvas_transform := get_viewport().get_canvas_transform()
	var exit_screen_position: Vector2 = canvas_transform * exit_node.global_position
	if indicator_rect.has_point(exit_screen_position):
		_exit_direction_arrow.visible = false
		_exit_direction_label.visible = false
		return

	var player_screen_position: Vector2 = canvas_transform * player.global_position
	var direction := exit_screen_position - player_screen_position
	if direction.length_squared() <= 0.001:
		_exit_direction_arrow.visible = false
		_exit_direction_label.visible = false
		return

	var center := indicator_rect.get_center()
	var half_size := indicator_rect.size * 0.5
	var scale_x := INF if absf(direction.x) <= 0.001 else half_size.x / absf(direction.x)
	var scale_y := INF if absf(direction.y) <= 0.001 else half_size.y / absf(direction.y)
	var edge_position := center + direction * minf(scale_x, scale_y)
	_exit_direction_arrow.position = edge_position
	_exit_direction_arrow.rotation = direction.angle() + PI * 0.5

	var label_position := edge_position + Vector2(-32.0, 15.0)
	label_position.x = clampf(label_position.x, safe_rect.position.x, safe_rect.end.x - 64.0)
	label_position.y = clampf(label_position.y, safe_rect.position.y, safe_rect.end.y - 22.0)
	_exit_direction_label.position = label_position
	_exit_direction_arrow.visible = true
	_exit_direction_label.visible = true


func _setup_command_button(button: Button, icon: Texture2D, label_text: String) -> void:
	button.text = ""
	button.tooltip_text = label_text
	button.custom_minimum_size = Vector2(108.0, 108.0)
	button.add_theme_font_size_override("font_size", 12)

	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 4.0
	content.offset_top = 4.0
	content.offset_right = -4.0
	content.offset_bottom = -4.0
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 2)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)

	var icon_rect := TextureRect.new()
	icon_rect.texture = icon
	icon_rect.custom_minimum_size = Vector2(32.0, 32.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon_rect)

	var label := Label.new()
	label.text = label_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.98, 0.91, 0.93))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(label)


func _make_command_style(active: bool, state: String) -> StyleBoxFlat:
	var background := Color(0.55, 0.12, 0.20, 0.94)
	var border := Color(0.75, 0.88, 1.0, 0.9)
	var border_width := 2
	if active:
		background = Color(0.72, 0.16, 0.25, 1.0)
		border = Color(1.0, 0.78, 0.42, 1.0)
		border_width = 4
	if state == "hover":
		background = background.lightened(0.12)
	if state == "pressed":
		background = background.darkened(0.18)
	if state == "disabled":
		background = Color(0.16, 0.08, 0.10, 0.65)
		border = Color(0.35, 0.28, 0.30, 0.55)
		border_width = 2

	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(54)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


func _refresh_command_button_styles() -> void:
	var buttons: Array[Button] = [follow_button, capture_button, defend_button]
	var commands: Array[String] = ["follow", "capture", "defend"]
	for index in range(buttons.size()):
		var button := buttons[index]
		var active := commands[index] == _active_command
		button.add_theme_stylebox_override("normal", _make_command_style(active, "normal"))
		button.add_theme_stylebox_override("hover", _make_command_style(active, "hover"))
		button.add_theme_stylebox_override("pressed", _make_command_style(active, "pressed"))
		button.add_theme_stylebox_override("disabled", _make_command_style(false, "disabled"))
		button.add_theme_stylebox_override("focus", _make_command_style(active, "hover"))


func _set_active_command(command: String) -> void:
	_active_command = command
	_refresh_command_button_styles()
	if is_instance_valid(_mobile_controls):
		_mobile_controls.set_active_command(command)


func get_active_minion_command() -> String:
	return _active_command


func _create_context_action_button() -> void:
	context_action_button = Button.new()
	context_action_button.name = "ContextActionButton"
	context_action_button.text = ""
	context_action_button.custom_minimum_size = Vector2(108.0, 108.0)
	context_action_button.pressed.connect(_on_context_action_button_pressed)
	add_child(context_action_button)

	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 4.0
	content.offset_top = 4.0
	content.offset_right = -4.0
	content.offset_bottom = -4.0
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 1)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context_action_button.add_child(content)

	_context_button_icon = TextureRect.new()
	_context_button_icon.texture = JOIN_ATTACK_ICON
	_context_button_icon.custom_minimum_size = Vector2(30.0, 30.0)
	_context_button_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_context_button_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_context_button_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_context_button_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_context_button_icon)

	_context_button_label = Label.new()
	_context_button_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_context_button_label.add_theme_font_size_override("font_size", 12)
	_context_button_label.add_theme_color_override("font_color", Color(0.98, 0.91, 0.93))
	_context_button_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_context_button_label)
	_refresh_context_action_button()


func _position_context_action_button(safe_rect: Rect2) -> void:
	if not is_instance_valid(context_action_button):
		return

	var layout := GameManager.get_mobile_control_layout()
	var entry: Dictionary = layout.get("infect", GameManager.DEFAULT_CONTROL_LAYOUT["infect"])
	var scale_value: float = clampf(float(entry.get("scale", 1.0)), 0.65, 1.5)
	var button_size := Vector2(108.0, 108.0) * scale_value
	_context_button_opacity = clampf(float(entry.get("opacity", 0.85)), 0.3, 1.0)
	var normalized_position: Vector2 = entry.get("position", Vector2(0.9, 0.8))
	var center := safe_rect.position + normalized_position * safe_rect.size
	var half_size := button_size * 0.5
	center.x = clampf(center.x, safe_rect.position.x + half_size.x, safe_rect.end.x - half_size.x)
	center.y = clampf(center.y, safe_rect.position.y + half_size.y, safe_rect.end.y - half_size.y)
	context_action_button.position = center - half_size
	context_action_button.size = button_size
	_refresh_context_action_button()


func _make_context_action_style(
	join_attack: bool,
	state: String,
	radius: int,
	opacity: float
) -> StyleBoxFlat:
	var background := Color(0.55, 0.12, 0.20, opacity)
	var border := Color(0.95, 0.58, 0.64, 0.95)
	if join_attack:
		background = Color(0.78, 0.34, 0.06, opacity)
		border = Color(1.0, 0.76, 0.30, 1.0)
	if state == "hover":
		background = background.lightened(0.12)
	elif state == "pressed":
		background = background.darkened(0.18)
	elif state == "disabled":
		background = Color(0.16, 0.08, 0.10, 0.65)
		border = Color(0.35, 0.28, 0.30, 0.55)

	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


func _refresh_context_action_button() -> void:
	if not is_instance_valid(context_action_button):
		return

	if is_instance_valid(_context_button_icon):
		_context_button_icon.visible = _context_is_join_attack and _local_multiplayer_role != "dendritic"
	if is_instance_valid(_context_button_label):
		var dendritic_role := MultiplayerSession.is_session_active and _local_multiplayer_role == "dendritic"
		var alert_cooldown := 0
		var local_player := get_tree().get_first_node_in_group("dendritic_players")
		if is_instance_valid(local_player):
			alert_cooldown = ceili(float(local_player.get("alert_cooldown_timer")))
		if dendritic_role:
			_context_button_label.text = "ALERT" if alert_cooldown <= 0 else "ALERT %d" % alert_cooldown
		else:
			_context_button_label.text = "JOIN ATTACK" if _context_is_join_attack else "INFECT"
		_context_button_label.add_theme_font_size_override(
			"font_size",
			10 if _context_is_join_attack and _local_multiplayer_role != "dendritic" else 12
		)
	context_action_button.tooltip_text = "ALERT" if _local_multiplayer_role == "dendritic" else ("JOIN ATTACK" if _context_is_join_attack else "INFECT")
	var radius: int = roundi(context_action_button.size.x * 0.5)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		context_action_button.add_theme_stylebox_override(
			state,
			_make_context_action_style(
				_context_is_join_attack,
				state,
				radius,
				_context_button_opacity
			)
		)


func _set_context_action_mode(join_attack: bool) -> void:
	if _context_is_join_attack == join_attack:
		return
	_context_is_join_attack = join_attack
	if is_instance_valid(_mobile_controls):
		_mobile_controls.set_context_action(join_attack)
	_refresh_context_action_button()


func _find_nearby_infectable_cell(player: Node2D) -> Node2D:
	for node in get_tree().get_nodes_in_group("host_cells"):
		if not is_instance_valid(node) or not node.has_method("can_player_enter"):
			continue
		if node.can_player_enter(player):
			return node as Node2D
	return null


func _find_nearest_join_target(player: Node2D) -> Node2D:
	var nearest: Node2D = null
	var nearest_distance: float = INF
	var visited: Dictionary = {}

	for group_name in ENEMY_GROUPS:
		for node in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(node) or not node is Node2D:
				continue
			var instance_id: int = node.get_instance_id()
			if visited.has(instance_id):
				continue
			visited[instance_id] = true
			if (
				node.get("defeated") == true
				or not node.has_method("can_player_join")
				or not node.has_method("set_player_assisting")
				or not node.can_player_join()
			):
				continue

			var candidate := node as Node2D
			var distance := player.global_position.distance_to(candidate.global_position)
			if distance < nearest_distance:
				nearest = candidate
				nearest_distance = distance
	return nearest


func _can_keep_join_target(player: Node2D, target: Node2D) -> bool:
	return (
		is_instance_valid(target)
		and player.visible
		and target.get("defeated") != true
		and target.has_method("set_player_assisting")
		and target.has_method("is_restrained")
		and target.is_restrained()
	)


func update_context_action(delta: float) -> void:
	if is_instance_valid(_perf_probe) and bool(_perf_probe.get("enabled")):
		var started := int(_perf_probe.call("begin_sample", &"hud_entity_scan"))
		_update_context_action_impl(delta)
		_perf_probe.call("end_sample", &"hud_entity_scan", started)
		return
	_update_context_action_impl(delta)


func _update_context_action_impl(delta: float) -> void:
	if MultiplayerSession.is_session_active and _local_multiplayer_role == "dendritic":
		_mobile_controls.set_interaction_label("ALERT")
		_refresh_context_action_button()
		return
	var player := _get_controlled_player()
	if not is_instance_valid(player):
		nearby_target = null
		_join_target_lost_time = 0.0
		_set_context_action_mode(false)
		_mobile_controls.set_interaction_label("")
		return

	_mobile_controls.set_interaction_label(
		_get_interaction_label(player)
	)
	if not player.visible:
		nearby_target = null
		_join_target_lost_time = 0.0
		_set_context_action_mode(false)
		return
	if is_instance_valid(_find_nearby_infectable_cell(player)):
		nearby_target = null
		_join_target_lost_time = 0.0
		_set_context_action_mode(false)
		return

	var current_target := _find_nearest_join_target(player)
	if is_instance_valid(current_target):
		nearby_target = current_target
		_join_target_lost_time = 0.0
		_set_context_action_mode(true)
		return

	if _can_keep_join_target(player, nearby_target):
		_join_target_lost_time += delta
		if _join_target_lost_time < 0.2:
			_set_context_action_mode(true)
			return

	nearby_target = null
	_join_target_lost_time = 0.0
	_set_context_action_mode(false)


func _get_interaction_label(player: Node2D) -> String:
	var inside_cell: bool = player.get("inside_cell") == true
	if player.get("is_transitioning") == true:
		return ""
	if inside_cell:
		return "EXIT" if is_instance_valid(player.get("host_cell")) else ""
	if is_instance_valid(_find_nearby_infectable_cell(player)):
		return "INFECT"
	return ""


func _on_context_action_button_pressed() -> void:
	var player := _get_controlled_player()
	if is_instance_valid(player) and player.has_method("request_player_alert"):
		player.request_player_alert()
	elif is_instance_valid(player) and player.has_method("perform_context_interaction"):
		player.perform_context_interaction()


func perform_join_attack(player: Node2D) -> bool:
	if not is_instance_valid(player) or not player.visible:
		return false
	if is_instance_valid(_find_nearby_infectable_cell(player)):
		return false

	var target := _find_nearest_join_target(player)
	if not is_instance_valid(target) or not target.can_player_join():
		return false

	target.set_player_assisting(true)
	if target.get("player_assisting") != true:
		return false

	nearby_target = target
	_join_target_lost_time = 0.0
	_set_context_action_mode(true)
	return true


func _on_pause_button_pressed() -> void:
	_open_pause_menu()


func _open_pause_menu() -> void:
	if is_instance_valid(_pause_overlay):
		return

	var in_multiplayer: bool = MultiplayerSession.is_session_active
	_pause_game_if_singleplayer()
	if is_instance_valid(_mobile_controls):
		_mobile_controls.suspend_input(true)

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var safe_rect := UISafeArea.get_safe_rect(viewport_size)
	var compact_menu: bool = safe_rect.size.y < 400.0
	var panel_width: float = minf(460.0, maxf(220.0, safe_rect.size.x - 24.0))
	var panel_height: float = minf(390.0, maxf(240.0, safe_rect.size.y - 16.0))
	var overlay := Control.new()
	overlay.name = "PauseOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 100
	add_child(overlay)
	_pause_overlay = overlay

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.0, 0.0, 0.0, 0.76)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(backdrop)

	var panel := PanelContainer.new()
	var panel_size := Vector2(panel_width, panel_height)
	panel.position = safe_rect.get_center() - panel_size * 0.5
	panel.size = panel_size
	var panel_style := UIThemeHelper.create_panel_style(
		Color(0.10, 0.03, 0.06, 0.98),
		Color(0.78, 0.25, 0.36, 0.95),
		14
	)
	panel_style.content_margin_left = 12.0
	panel_style.content_margin_right = 12.0
	panel_style.content_margin_top = 12.0
	panel_style.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override(
		"panel",
		panel_style
	)
	overlay.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 8 if compact_menu else 14)
	margin.add_theme_constant_override("margin_bottom", 8 if compact_menu else 14)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5 if compact_menu else 8)
	margin.add_child(layout)

	var title := Label.new()
	title.text = (
		"MATCH PAUSED"
		if MultiplayerSession.is_session_active and MultiplayerSession.is_global_paused()
		else ("MULTIPLAYER MENU" if MultiplayerSession.is_session_active else "PAUSED")
	)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20 if compact_menu else 24)
	layout.add_child(title)

	var message := Label.new()
	message.text = (
		"Waiting for the host to resume the match."
		if in_multiplayer and MultiplayerSession.is_global_paused()
		else ("The match is still active." if in_multiplayer else "The current level is paused.")
	)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size.y = 30.0 if compact_menu else 42.0
	message.add_theme_font_size_override("font_size", 12 if compact_menu else 14)
	layout.add_child(message)

	var button_height := 48.0 if compact_menu else 52.0
	if in_multiplayer:
		var globally_paused := MultiplayerSession.is_global_paused()
		if MultiplayerSession.is_host:
			if globally_paused:
				var resume_match := _create_pause_menu_button("RESUME MATCH", true, button_height)
				resume_match.pressed.connect(_on_multiplayer_resume_match_pressed)
				layout.add_child(resume_match)
			else:
				var pause_match := _create_pause_menu_button("PAUSE MATCH", true, button_height)
				pause_match.pressed.connect(_on_multiplayer_pause_match_pressed)
				layout.add_child(pause_match)

			var pending_name := MultiplayerSession.get_pending_pause_request_name()
			if not pending_name.is_empty():
				var request_label := Label.new()
				request_label.text = "%s requested pause/resume." % pending_name
				request_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				layout.add_child(request_label)
				var approve := _create_pause_menu_button("APPROVE", false, button_height)
				approve.pressed.connect(MultiplayerSession.approve_pause_request)
				layout.add_child(approve)
				var decline := _create_pause_menu_button("DECLINE", false, button_height)
				decline.pressed.connect(MultiplayerSession.decline_pause_request)
				layout.add_child(decline)
		elif globally_paused:
			var request_resume := _create_pause_menu_button("REQUEST RESUME", true, button_height)
			request_resume.pressed.connect(MultiplayerSession.request_global_resume)
			layout.add_child(request_resume)
		else:
			var continue_playing := _create_pause_menu_button("CONTINUE PLAYING", true, button_height)
			continue_playing.pressed.connect(_on_resume_button_pressed)
			layout.add_child(continue_playing)
			var request_pause := _create_pause_menu_button("REQUEST PAUSE", false, button_height)
			request_pause.pressed.connect(MultiplayerSession.request_global_pause)
			layout.add_child(request_pause)

		var main_menu_button := _create_pause_menu_button("MAIN MENU", false, button_height)
		main_menu_button.pressed.connect(_on_pause_main_menu_button_pressed)
		layout.add_child(main_menu_button)
	else:
		var resume_button := _create_pause_menu_button("RESUME", true, button_height)
		resume_button.pressed.connect(_on_resume_button_pressed)
		layout.add_child(resume_button)

		var restart_button := _create_pause_menu_button("RESTART LEVEL", false, button_height)
		restart_button.pressed.connect(_on_restart_level_button_pressed)
		layout.add_child(restart_button)

		var main_menu_button := _create_pause_menu_button("MAIN MENU", false, button_height)
		main_menu_button.pressed.connect(_on_pause_main_menu_button_pressed)
		layout.add_child(main_menu_button)


func _create_pause_menu_button(
	label: String,
	is_accent: bool = false,
	minimum_height: float = 52.0
) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0.0, minimum_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(button, is_accent)
	return button


func _pause_game_if_singleplayer() -> void:
	if MultiplayerSession.is_session_active:
		return
	_tree_was_paused_before_menu = get_tree().paused
	get_tree().paused = true
	_paused_by_hud = true


func _resume_game_if_paused_by_hud() -> void:
	if not _paused_by_hud:
		return
	get_tree().paused = _tree_was_paused_before_menu
	_paused_by_hud = false


func _close_pause_menu() -> void:
	if not is_instance_valid(_pause_overlay):
		return
	var overlay := _pause_overlay
	_pause_overlay = null
	_resume_game_if_paused_by_hud()
	if is_instance_valid(_mobile_controls):
		_mobile_controls.suspend_input(false)
	overlay.queue_free()


func _on_resume_button_pressed() -> void:
	_close_pause_menu()


func _on_multiplayer_pause_match_pressed() -> void:
	MultiplayerSession.set_global_pause(true)
	_close_pause_menu()


func _on_multiplayer_resume_match_pressed() -> void:
	MultiplayerSession.set_global_pause(false)
	_close_pause_menu()


func _on_restart_level_button_pressed() -> void:
	if MultiplayerSession.is_session_active or not is_instance_valid(_pause_overlay):
		return
	_close_pause_menu()
	if not GameManager.reload_current_level():
		push_error("HUD: Could not restart the current level.")


func _on_pause_main_menu_button_pressed() -> void:
	if not is_instance_valid(_pause_overlay):
		return
	if _has_unsaved_progress():
		_show_leave_confirmation()
		return
	_leave_to_main_menu()


func _has_unsaved_progress() -> bool:
	var objective_progress: bool = (
		is_instance_valid(objective_bar)
		and objective_bar.value > objective_bar.min_value
	)
	var health_changed: bool = (
		is_instance_valid(health_bar)
		and health_bar.value < health_bar.max_value
	)
	return objective_progress or health_changed


func _show_leave_confirmation() -> void:
	if not is_instance_valid(_pause_overlay):
		return
	if is_instance_valid(_pause_overlay.get_node_or_null("LeaveConfirmation")):
		return

	var viewport_size := get_viewport().get_visible_rect().size
	var safe_rect := UISafeArea.get_safe_rect(viewport_size)
	var confirmation := Control.new()
	confirmation.name = "LeaveConfirmation"
	confirmation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirmation.process_mode = Node.PROCESS_MODE_ALWAYS
	confirmation.mouse_filter = Control.MOUSE_FILTER_STOP
	confirmation.z_index = 1
	_pause_overlay.add_child(confirmation)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.0, 0.0, 0.0, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	confirmation.add_child(backdrop)

	var panel_size := Vector2(
		minf(420.0, safe_rect.size.x - 24.0),
		minf(300.0, safe_rect.size.y - 24.0)
	)
	var panel := PanelContainer.new()
	panel.position = safe_rect.get_center() - panel_size * 0.5
	panel.size = panel_size
	panel.add_theme_stylebox_override(
		"panel",
		UIThemeHelper.create_panel_style(Color("#35131F"), Color("#F06489"), 14)
	)
	confirmation.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)

	var title := Label.new()
	title.text = "UNSAVED PROGRESS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	layout.add_child(title)

	var message := Label.new()
	message.text = "Progress in this level is not saved. Leave for the main menu?"
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(message)

	var leave_button := _create_pause_menu_button("LEAVE LEVEL", true)
	leave_button.pressed.connect(_leave_to_main_menu)
	layout.add_child(leave_button)

	var cancel_button := _create_pause_menu_button("CANCEL")
	cancel_button.pressed.connect(confirmation.queue_free)
	layout.add_child(cancel_button)


func _leave_to_main_menu() -> void:
	_close_pause_menu()
	if MultiplayerSession.is_session_active:
		MultiplayerSession.cancel_session()
	GameManager.load_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and event.keycode == KEY_F3
	):
		if is_instance_valid(
			get_tree().get_first_node_in_group("network_diagnostics_overlay")
		):
			return
		performance_diagnostics_enabled = not performance_diagnostics_enabled
		_set_performance_diagnostics_enabled(performance_diagnostics_enabled)
		get_viewport().set_input_as_handled()
		return

	if not event.is_action_pressed("ui_cancel"):
		return
	_handle_pause_input()
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_pause_input()


func _handle_pause_input() -> void:
	var now_msec: int = Time.get_ticks_msec()
	if now_msec - _last_pause_input_msec < 200:
		return
	_last_pause_input_msec = now_msec

	if is_instance_valid(_pause_overlay):
		var confirmation := _pause_overlay.get_node_or_null("LeaveConfirmation")
		if is_instance_valid(confirmation):
			confirmation.queue_free()
		else:
			_close_pause_menu()
	elif TutorialManager.is_tutorial_active():
		TutorialManager.skip_tutorial()
	else:
		_open_pause_menu()


func _exit_tree() -> void:
	if _paused_by_hud:
		get_tree().paused = _tree_was_paused_before_menu
		_paused_by_hud = false


func _process(delta: float) -> void:
	if is_instance_valid(_perf_probe) and bool(_perf_probe.get("enabled")):
		var started := int(_perf_probe.call("begin_sample", &"hud_process"))
		_process_impl(delta)
		_perf_probe.call("end_sample", &"hud_process", started)
		return
	_process_impl(delta)


func _process_impl(delta: float) -> void:
	if MultiplayerSession.is_session_active:
		_update_readiness_overlay()
	_context_scan_timer += delta
	if _context_scan_timer >= CONTEXT_SCAN_INTERVAL:
		var elapsed: float = _context_scan_timer
		_context_scan_timer = 0.0
		update_context_action(elapsed)

	_exit_direction_update_timer -= delta
	if _exit_direction_update_timer <= 0.0:
		_exit_direction_update_timer = CONTEXT_SCAN_INTERVAL
		_update_exit_direction_indicator()

	if not performance_diagnostics_enabled:
		return
	_diagnostic_elapsed += delta
	_diagnostic_frame_times.append(delta * 1000.0)
	_diagnostic_process_times.append(
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	)
	_diagnostic_physics_times.append(
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	)
	_diagnostic_draw_calls.append(
		float(Performance.get_monitor(
			Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME
		))
	)

	_diagnostics_update_timer -= delta
	if _diagnostics_update_timer <= 0.0:
		_diagnostics_update_timer = DIAGNOSTICS_UPDATE_INTERVAL
		_update_performance_diagnostics()


func _on_multiplayer_status_changed(_message: String, _is_error: bool) -> void:
	_update_readiness_overlay()


func _update_readiness_overlay() -> void:
	if not MultiplayerSession.is_session_active:
		if is_instance_valid(_readiness_overlay):
			_readiness_overlay.queue_free()
			_readiness_overlay = null
		return

	if MultiplayerSession.is_match_ready():
		if is_instance_valid(_readiness_overlay):
			_readiness_overlay.queue_free()
			_readiness_overlay = null
		return

	if is_instance_valid(_readiness_overlay):
		return

	var safe_rect := UISafeArea.get_safe_rect(get_viewport().get_visible_rect().size)
	_readiness_overlay = Control.new()
	_readiness_overlay.name = "MultiplayerReadinessOverlay"
	_readiness_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_readiness_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_readiness_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readiness_overlay.z_index = 95
	add_child(_readiness_overlay)

	var panel := PanelContainer.new()
	var panel_size := Vector2(minf(420.0, safe_rect.size.x - 24.0), 74.0)
	panel.position = safe_rect.get_center() - Vector2(panel_size.x * 0.5, panel_size.y * 0.5)
	panel.size = panel_size
	panel.add_theme_stylebox_override(
		"panel",
		UIThemeHelper.create_panel_style(Color("#35131F"), Color("#F06489"), 12)
	)
	_readiness_overlay.add_child(panel)

	var label := Label.new()
	label.text = "WAITING FOR PLAYERS TO FINISH OR SKIP TUTORIAL..."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(label)


func _create_performance_diagnostics() -> void:
	_performance_panel = PanelContainer.new()
	_performance_panel.name = "PerformanceDiagnostics"
	_performance_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_performance_panel.visible = performance_diagnostics_enabled

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.025, 0.045, 0.88)
	panel_style.border_color = Color(0.68, 0.33, 0.50, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(5)
	panel_style.content_margin_left = 8.0
	panel_style.content_margin_right = 8.0
	panel_style.content_margin_top = 5.0
	panel_style.content_margin_bottom = 5.0
	_performance_panel.add_theme_stylebox_override("panel", panel_style)

	_performance_label = Label.new()
	_performance_label.clip_text = true
	_performance_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_performance_label.name = "Readout"
	_performance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_performance_label.add_theme_font_size_override("font_size", 12)
	_performance_label.add_theme_color_override(
		"font_color",
		Color(0.94, 0.91, 0.95)
	)
	_performance_panel.add_child(_performance_label)
	add_child(_performance_panel)
	if OS.has_feature("mobile"):
		_performance_toggle_button = Button.new()
		_performance_toggle_button.name = "PerformanceDiagnosticsToggle"
		_performance_toggle_button.text = "PERF"
		_performance_toggle_button.custom_minimum_size = Vector2(74.0, 38.0)
		_performance_toggle_button.pressed.connect(
			_toggle_performance_diagnostics
		)
		add_child(_performance_toggle_button)
	_fit_to_safe_area()
	_set_performance_diagnostics_enabled(performance_diagnostics_enabled)


func _update_performance_diagnostics() -> void:
	if not is_instance_valid(_performance_label):
		return
	if _diagnostic_frame_times.is_empty() or _diagnostic_elapsed <= 0.0:
		return

	var enemy_count: int = (
		get_tree().get_nodes_in_group("immune_cells").size()
		+ get_tree().get_nodes_in_group("nkt_cells").size()
	)
	var minion_count: int = get_tree().get_nodes_in_group("minions").size()
	var particle_count: int = (
		get_tree().get_nodes_in_group("cytokine_particles").size()
	)
	var memory_mb: float = (
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	)
	var sorted_frames := _diagnostic_frame_times.duplicate()
	sorted_frames.sort()
	var sorted_process := _diagnostic_process_times.duplicate()
	sorted_process.sort()
	var sorted_physics := _diagnostic_physics_times.duplicate()
	sorted_physics.sort()
	var average_fps := float(_diagnostic_frame_times.size()) / _diagnostic_elapsed
	var draw_calls_average := _mean(_diagnostic_draw_calls)
	var draw_calls_peak := _max_sample(_diagnostic_draw_calls)
	var map_diagnostics := LungsMap.consume_performance_diagnostics()
	var geometry_rate := (
		float(map_diagnostics.geometry_queries) / _diagnostic_elapsed
	)
	var route_rate := (
		float(map_diagnostics.route_requests) / _diagnostic_elapsed
	)
	var active_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var active_bodies := int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS))
	var render_memory_mb := (
		float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		/ 1048576.0
	)
	var subsystem_samples: Dictionary = _perf_probe.call("consume_window") if is_instance_valid(_perf_probe) else {}
	var subsystem_line := _format_subsystem_samples(subsystem_samples)

	_performance_label.text = (
		"FPS avg/now: %.1f/%d  frame ms p50/p90/p99: %.1f/%.1f/%.1f\n"
		+ "Process/physics ms: %.2f/%.2f  draw calls avg/peak: %.0f/%.0f\n"
		+ "Nodes/bodies: %d/%d  memory static/render MB: %.0f/%.0f\n"
		+ "Immune/minion/chemical: %d/%d/%d\n"
		+ "Lung routes/s: %.1f  geometry queries/s: %.0f\n"
		+ "Script total ms/5s: %s"
	) % [
		average_fps,
		Engine.get_frames_per_second(),
		_percentile(sorted_frames, 0.50),
		_percentile(sorted_frames, 0.90),
		_percentile(sorted_frames, 0.99),
		_mean(sorted_process),
		_mean(sorted_physics),
		draw_calls_average,
		draw_calls_peak,
		active_nodes,
		active_bodies,
		memory_mb,
		render_memory_mb,
		enemy_count,
		minion_count,
		particle_count,
		route_rate,
		geometry_rate,
		subsystem_line,
	]
	var sample := (
		"ANDROID_PERF_SAMPLE window_s=%.2f frames=%d fps=%.1f p50=%.1f p90=%.1f p99=%.1f "
		+ "process_ms=%.2f physics_ms=%.2f draw_calls_avg=%.0f peak=%.0f "
		+ "immune=%d minions=%d particles=%d"
	) % [
		_diagnostic_elapsed,
		_diagnostic_frame_times.size(),
		average_fps,
		_percentile(sorted_frames, 0.50),
		_percentile(sorted_frames, 0.90),
		_percentile(sorted_frames, 0.99),
		_mean(sorted_process),
		_mean(sorted_physics),
		draw_calls_average,
		draw_calls_peak,
		enemy_count,
		minion_count,
		particle_count,
	]
	print(sample)
	for subsystem_name in subsystem_samples:
			print("ANDROID_SYS_SAMPLE window_s=%.2f subsystem=%s data=%s" % [
				_diagnostic_elapsed,
				String(subsystem_name),
				subsystem_samples[subsystem_name]
			])
	_diagnostic_elapsed = 0.0
	_diagnostic_frame_times.clear()
	_diagnostic_process_times.clear()
	_diagnostic_physics_times.clear()
	_diagnostic_draw_calls.clear()


func _format_subsystem_samples(samples: Dictionary) -> String:
	var labels: Array[StringName] = [
		&"player_process", &"player_physics", &"player_draw",
		&"immune_physics", &"immune_move_and_slide", &"immune_draw", &"target_acquisition",
		&"immune_group_scan", &"player_entity_scan", &"host_cell_process",
		&"host_cell_draw", &"hud_process", &"hud_entity_scan",
		&"minimap_process", &"minimap_draw", &"muscle_lining_build",
		&"muscle_lining_draw", &"collision_query", &"ambient_process",
		&"ambient_draw", &"neutrophil_signal"
	]
	var parts: PackedStringArray = PackedStringArray()
	for label in labels:
		var stats: Dictionary = samples.get(String(label), {})
		if stats.is_empty():
			continue
		parts.append("%s=%.2f/%d" % [String(label), float(stats["total_ms"]), int(stats["calls"])])
	return ", ".join(parts) if not parts.is_empty() else "no samples"


func _toggle_performance_diagnostics() -> void:
	performance_diagnostics_enabled = not performance_diagnostics_enabled
	_set_performance_diagnostics_enabled(performance_diagnostics_enabled)


func _set_performance_diagnostics_enabled(enabled: bool) -> void:
	performance_diagnostics_enabled = enabled
	if is_instance_valid(_perf_probe):
		_perf_probe.call(
			"set_enabled",
			enabled and OS.has_feature("mobile") and OS.is_debug_build()
		)
	if is_instance_valid(_performance_panel):
		_performance_panel.visible = enabled and _performance_ui_visible
	if is_instance_valid(_performance_toggle_button):
		_performance_toggle_button.visible = false
		_performance_toggle_button.text = "PERF ON" if enabled else "PERF"
		var controls := get_node_or_null("PerformanceDiagnosticControls")
		if is_instance_valid(controls):
			controls.call_deferred("_position_button")
			controls.call_deferred("_update_menu_visibility")
	LungsMap.set_performance_diagnostics_enabled(enabled)
	_diagnostics_update_timer = DIAGNOSTICS_UPDATE_INTERVAL
	_diagnostic_elapsed = 0.0
	_diagnostic_frame_times.clear()
	_diagnostic_process_times.clear()
	_diagnostic_physics_times.clear()
	_diagnostic_draw_calls.clear()


func set_performance_diagnostics_ui_visible(visible: bool) -> void:
	_performance_ui_visible = visible
	if is_instance_valid(_performance_panel):
		_performance_panel.visible = visible and performance_diagnostics_enabled
	if is_instance_valid(_performance_toggle_button):
		_performance_toggle_button.visible = false


func _mean(samples: Array[float]) -> float:
	if samples.is_empty():
		return 0.0
	var total := 0.0
	for sample in samples:
		total += sample
	return total / float(samples.size())


func _max_sample(samples: Array[float]) -> float:
	var result := 0.0
	for sample in samples:
		result = maxf(result, sample)
	return result


func _percentile(sorted_samples: Array[float], percentile: float) -> float:
	if sorted_samples.is_empty():
		return 0.0
	var index := clampi(
		ceili(float(sorted_samples.size()) * percentile) - 1,
		0,
		sorted_samples.size() - 1
	)
	return sorted_samples[index]


func _health_color(current: int, maximum: int) -> Color:
	var ratio := 0.0
	if maximum > 0:
		ratio = clampf(float(current) / float(maximum), 0.0, 1.0)
	if ratio <= 0.0:
		return Color("#3A3A3A")
	if ratio <= 0.30:
		return Color("#D84A58")
	if ratio <= 0.60:
		return Color("#E7C44A")
	return Color("#4CAF72")


func _style_health_bar(bar: ProgressBar) -> void:
	var maximum := maxi(int(bar.max_value), 1)
	var current := clampi(int(bar.value), 0, maximum)
	var fill := StyleBoxFlat.new()
	fill.bg_color = _health_color(current, maximum)
	fill.corner_radius_top_left = 4
	fill.corner_radius_top_right = 4
	fill.corner_radius_bottom_left = 4
	fill.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("fill", fill)
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#25292C")
	background.corner_radius_top_left = 4
	background.corner_radius_top_right = 4
	background.corner_radius_bottom_left = 4
	background.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("background", background)


func update_player_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	_style_health_bar(health_bar)

	var character_name := "DENDRITIC CELL" if _local_multiplayer_role == "dendritic" else "VIRUS"
	health_label.text = "%s HEALTH: %d / %d" % [
		character_name,
		current,
		maximum
	]


# FOLLOW COMMAND
func _on_follow_button_pressed() -> void:
	if MultiplayerSession.is_session_active:
		if MultiplayerSession.request_minion_command("follow"):
			_set_active_command("follow")
		return
	_set_active_command("follow")
	var minions := get_tree().get_nodes_in_group("minions")

	for minion in minions:
		if is_instance_valid(minion) and minion.has_method("set_command"):
			minion.set_command(0)

	GameManager.log_gameplay(
		"Follow command issued to %d minions.",
		[minions.size()]
	)


# CAPTURE COMMAND
func _on_capture_button_pressed() -> void:
	if MultiplayerSession.is_session_active:
		if MultiplayerSession.get_local_player_role() != "virus":
			return
		if MultiplayerSession.request_minion_command("capture"):
			_set_active_command("capture")
		return

	var player := _get_controlled_player()

	if not is_instance_valid(player):
		GameManager.log_gameplay("Cannot capture: Player not found.")
		return

	var selected_target := _find_nearest_active_target(player)

	if not is_instance_valid(selected_target):
		GameManager.log_gameplay("No available enemies to capture.")
		return

	_set_active_command("capture")
	var minions := get_tree().get_nodes_in_group("minions")
	var assigned_count: int = 0

	# Assign the exact same target to every minion.
	for minion in minions:
		if not is_instance_valid(minion):
			continue

		if minion.has_method("set_capture_target"):
			minion.set_capture_target(selected_target)
			assigned_count += 1

	var target_kind := (
		"Neutrophil"
		if selected_target.is_in_group("neutrophils")
		else ("NKT cell" if selected_target.is_in_group("nkt_cells") else "immune cell")
	)
	GameManager.log_gameplay(
		"Capture command: %d minions assigned to %s (%s).",
		[assigned_count, selected_target.name, target_kind]
	)


func _find_nearest_active_target(player: Node2D) -> Node2D:
	var nearest: Node2D = null
	var nearest_distance: float = INF

	for group_name in ENEMY_GROUPS:
		for node in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(node) or not node is Node2D:
				continue
			if node.get("defeated") == true or not node.has_method("take_damage"):
				continue

			var candidate := node as Node2D
			var distance := player.global_position.distance_to(
				candidate.global_position
			)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = candidate

	return nearest


# DEFEND COMMAND
func _on_defend_button_pressed() -> void:
	if MultiplayerSession.is_session_active:
		if MultiplayerSession.request_minion_command("defend"):
			_set_active_command("defend")
		return
	_set_active_command("defend")
	var player := _get_controlled_player()

	if not is_instance_valid(player):
		return

	var minions := get_tree().get_nodes_in_group("minions")

	for minion in minions:
		if is_instance_valid(minion) and minion.has_method("set_command"):
			minion.set_command(2, player.global_position)

	GameManager.log_gameplay(
		"Defend command issued to %d minions.",
		[minions.size()]
	)


# OBJECTIVE DISPLAY
func create_objective_display() -> void:
	objective_panel = PanelContainer.new()
	objective_panel.name = "ObjectivePanel"

	objective_panel.anchor_left = 0.5
	objective_panel.anchor_right = 0.5
	objective_panel.anchor_top = 0.0
	objective_panel.anchor_bottom = 0.0

	objective_panel.offset_left = -180
	objective_panel.offset_right = 180
	objective_panel.offset_top = 20
	objective_panel.offset_bottom = 115

	add_child(objective_panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5)
	objective_panel.add_child(layout)

	objective_label = Label.new()
	objective_label.text = "MISSION OBJECTIVE"
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(objective_label)

	objective_bar = ProgressBar.new()
	objective_bar.min_value = 0
	objective_bar.max_value = 1
	objective_bar.value = 0
	objective_bar.show_percentage = false
	objective_bar.custom_minimum_size = Vector2(320, 14)
	layout.add_child(objective_bar)

	objective_status = Label.new()
	objective_status.text = "Exit locked: eliminate all " + objective_name + "."
	objective_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(objective_status)


# General objective display: an explicit title line, a status line, and a
# progress bar. Lets a level drive a multi-stage objective (see Level 2).
func set_objective(title: String, status: String, current: int, total: int) -> void:
	if not is_instance_valid(objective_panel):
		return

	objective_bar.max_value = maxi(total, 1)
	objective_bar.value = current
	objective_label.text = title
	objective_status.text = status


func update_level_objective(defeated_count: int, total_count: int, custom_name: String = "NEUTROPHILS") -> void:
	var title := "%s: %d / %d" % [custom_name, defeated_count, total_count]

	if defeated_count >= total_count:
		set_objective(title, "EXIT UNLOCKED! Reach the exit.", defeated_count, total_count)
	else:
		set_objective(title, "Exit locked: eliminate all " + custom_name + ".", defeated_count, total_count)


# --------------------------------------------------------------------------
# Brief gameplay notifications (Level 4 NKT feedback)
# --------------------------------------------------------------------------

func create_notification_display() -> void:
	notification_box = VBoxContainer.new()
	notification_box.name = "Notifications"
	notification_box.anchor_left = 0.5
	notification_box.anchor_right = 0.5
	notification_box.anchor_top = 1.0
	notification_box.anchor_bottom = 1.0
	notification_box.offset_left = -280.0
	notification_box.offset_right = 280.0
	notification_box.offset_top = -176.0
	notification_box.offset_bottom = -96.0
	notification_box.alignment = BoxContainer.ALIGNMENT_END
	notification_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notification_box.add_theme_constant_override("separation", 2)
	add_child(notification_box)


## Short, throttled message near the bottom of the screen. Reusing the same
## text within a few seconds is dropped so several NKT cells cannot spam it.
func show_notification(text: String, color: Color = Color(1.0, 0.85, 0.45)) -> void:
	if not is_instance_valid(notification_box):
		create_notification_display()

	if not is_instance_valid(notification_box):
		return

	var now := float(Time.get_ticks_msec()) / 1000.0
	if _notification_cooldowns.has(text):
		if now - float(_notification_cooldowns[text]) < 3.0:
			return
	_notification_cooldowns[text] = now

	# Keep at most four messages alive at once.
	while notification_box.get_child_count() >= 4:
		var oldest := notification_box.get_child(0)
		notification_box.remove_child(oldest)
		oldest.queue_free()

	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notification_box.add_child(label)

	var tween := create_tween()
	tween.tween_interval(1.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.7)
	tween.tween_callback(label.queue_free)


func set_multiplayer_objective_progress(current: int, total: int) -> void:
	if not MultiplayerSession.is_session_active:
		return
	var count := clampi(current, 0, maxi(total, 1))
	if MultiplayerSession.get_local_player_role() == "dendritic":
		set_objective(
			"HOST CELLS COMPLETED: %d / %d" % [count, total],
			"Stop viruses completing replication and emerging.",
			count, total
		)
	else:
		set_objective(
			"HOST CELLS COMPLETED: %d / %d" % [count, total],
			"Complete replication and emerge from each host cell.",
			count, total
		)

func _show_multiplayer_match_result(winning_role: String) -> void:
	if not MultiplayerSession.is_session_active:
		return

	if has_node("MultiplayerResult"):
		return

	var local_role := MultiplayerSession.get_local_player_role()
	var won := local_role == winning_role

	var overlay := ColorRect.new()
	overlay.name = "MultiplayerResult"
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.color = Color(0.08, 0.02, 0.05, 0.95)
	overlay.z_index = 100
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)
	panel.add_theme_constant_override("separation", 20)
	center.add_child(panel)

	var heading := Label.new()
	heading.text = "VICTORY" if won else "DEFEAT"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 42)
	heading.add_theme_color_override(
		"font_color",
		Color("#73E69B") if won else Color("#F06489")
	)
	panel.add_child(heading)

	var description := Label.new()
	description.text = "VIRUS WINS\nAll required host cells infected." if winning_role == "virus" else "DENDRITIC SIDE WINS\nAll viruses defeated."
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 18)
	panel.add_child(description)

	var leave_button := Button.new()
	leave_button.text = "LEAVE MATCH"
	leave_button.custom_minimum_size = Vector2(280, 56)
	leave_button.pressed.connect(
		func() -> void:
			MultiplayerSession.leave_session()
	)
	panel.add_child(leave_button)

	get_tree().paused = true


func _refresh_local_network_health() -> void:
	if not MultiplayerSession.is_session_active:
		return

	var peer_id := multiplayer.get_unique_id()
	var state := MultiplayerSession.get_player_health(peer_id)

	if not state.has("health"):
		return

	var maximum := maxi(int(state.get("max_health", 100)), 1)
	var current := clampi(int(state.get("health", maximum)), 0, maximum)

	if bool(state.get("defeated", false)):
		current = 0

	update_player_health(current, maximum)
