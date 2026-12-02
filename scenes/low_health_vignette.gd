extends CanvasLayer

const VIGNETTE_SHADER := preload("res://shaders/low_health_vignette.gdshader")

@export var reduced_motion: bool = false

var _rect: ColorRect
var _material: ShaderMaterial
var _pulse_time: float = 0.0
var _local_player: CharacterBody2D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 90
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.color = Color.WHITE
	_material = ShaderMaterial.new()
	_material.shader = VIGNETTE_SHADER
	_rect.material = _material
	add_child(_rect)


func _process(delta: float) -> void:
	if not is_instance_valid(_rect):
		return

	var local_player := _local_player
	if not is_instance_valid(local_player):
		local_player = get_tree().get_first_node_in_group("player") as CharacterBody2D
	if not is_instance_valid(local_player):
		_set_effect(0.0)
		return
	_local_player = local_player

	var multiplayer_session := get_node_or_null("/root/MultiplayerSession")
	if is_instance_valid(multiplayer_session) and bool(multiplayer_session.get("is_session_active")):
		var peer_id := multiplayer.get_unique_id()
		var health_entry := multiplayer_session.call("get_player_health", peer_id) as Dictionary
		var max_health := maxi(int(health_entry.get("max_health", local_player.max_health)), 1)
		var health := clampi(int(health_entry.get("health", local_player.health)), 0, max_health)
		_update_health_ratio(delta, health, max_health)
		return

	var max_health := maxi(int(local_player.get("max_health")), 1)
	var health := clampi(int(local_player.get("health")), 0, max_health)
	var ratio := float(health) / float(max_health)
	if ratio <= 0.0 or ratio > 0.30:
		_set_effect(0.0)
		_pulse_time = 0.0
		return

	if get_tree().paused:
		_set_effect(_intensity_for_ratio(ratio), false)
		return

	_pulse_time += delta
	var pulse_speed := lerpf(1.1, 2.2, 1.0 - ratio)
	var phase := sin(_pulse_time * TAU * pulse_speed)
	var pulse := 0.72 + 0.28 * ((phase + 1.0) * 0.5)
	if reduced_motion:
		pulse = 0.78
	_set_effect(_intensity_for_ratio(ratio), true, pulse)


func _intensity_for_ratio(ratio: float) -> float:
	if ratio > 0.30:
		return 0.0
	if ratio > 0.15:
		var t := (0.30 - ratio) / 0.15
		return lerpf(0.18, 0.32, t)
	if ratio > 0.05:
		var t := (0.15 - ratio) / 0.10
		return lerpf(0.32, 0.60, t)
	var t := clampf((0.05 - ratio) / 0.05, 0.0, 1.0)
	return lerpf(0.60, 0.82, t)


func _update_health_ratio(delta: float, health: int, max_health: int) -> void:
	var ratio := float(health) / float(maxi(max_health, 1))
	if ratio <= 0.0 or ratio > 0.30:
		_set_effect(0.0)
		_pulse_time = 0.0
		return
	if get_tree().paused:
		_set_effect(_intensity_for_ratio(ratio), false)
		return
	_pulse_time += delta
	var pulse_speed := lerpf(1.1, 2.2, 1.0 - ratio)
	var phase := sin(_pulse_time * TAU * pulse_speed)
	var pulse := 0.72 + 0.28 * ((phase + 1.0) * 0.5)
	if reduced_motion:
		pulse = 0.78
	_set_effect(_intensity_for_ratio(ratio), true, pulse)


func _set_effect(intensity: float, animate: bool = true, pulse: float = 1.0) -> void:
	if not is_instance_valid(_material):
		return
	_material.set_shader_parameter("intensity", intensity)
	_material.set_shader_parameter("pulse", pulse if animate else 0.78)


func _exit_tree() -> void:
	_local_player = null
