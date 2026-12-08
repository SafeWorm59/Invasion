extends Node2D

@onready var _perf_probe: Node = get_node_or_null("/root/PerformanceProbe")

const RESTRAINT_SCAN_INTERVAL: float = 0.1

var total_neutrophils: int = 0
var defeated_neutrophils: int = 0
var hud: Node = null
var _counted_neutrophil_ids: Dictionary = {}

@onready var level_exit: Area2D = $LevelExit


func _ready() -> void:
	add_to_group("level_manager")
	_create_level_background()

	level_exit.set_exit_locked(true)

	var neutrophils: Array[Node] = []
	for neutrophil in get_tree().get_nodes_in_group("neutrophils"):
		if is_instance_valid(neutrophil) and neutrophil.has_signal("defeated_signal"):
			neutrophils.append(neutrophil)

	total_neutrophils = neutrophils.size()
	
	hud = get_tree().get_first_node_in_group("hud")

	update_objective_display()

	GameManager.log_gameplay(
		"Level objective: Defeat %d Neutrophils.",
		[total_neutrophils]
	)

	for neutrophil in neutrophils:
		if neutrophil.has_method("set_restraint_scan_interval"):
			neutrophil.set_restraint_scan_interval(RESTRAINT_SCAN_INTERVAL)

		var defeated_callback := Callable(
			self,
			"_on_neutrophil_defeated"
		).bind(neutrophil)
		if not neutrophil.defeated_signal.is_connected(defeated_callback):
			neutrophil.defeated_signal.connect(defeated_callback)


func _on_neutrophil_defeated(neutrophil: Node) -> void:
	if is_instance_valid(_perf_probe) and bool(_perf_probe.get("enabled")):
		var started := int(_perf_probe.call("begin_sample", &"neutrophil_signal"))
		_on_neutrophil_defeated_impl(neutrophil)
		_perf_probe.call("end_sample", &"neutrophil_signal", started)
		return
	_on_neutrophil_defeated_impl(neutrophil)


func _on_neutrophil_defeated_impl(neutrophil: Node) -> void:
	if not is_instance_valid(neutrophil) or neutrophil.get("defeated") != true:
		return

	var neutrophil_id := neutrophil.get_instance_id()
	if _counted_neutrophil_ids.has(neutrophil_id):
		return

	_counted_neutrophil_ids[neutrophil_id] = true
	defeated_neutrophils = _counted_neutrophil_ids.size()
	update_objective_display()

	if OS.is_debug_build():
		GameManager.log_gameplay(
			"[Objective] Confirmed %s defeat: %d/%d.",
			[neutrophil.name, defeated_neutrophils, total_neutrophils]
		)

	if total_neutrophils > 0 and defeated_neutrophils == total_neutrophils:
		unlock_exit()


func unlock_exit() -> void:
	level_exit.set_exit_locked(false)
	update_objective_display()
	GameManager.log_gameplay("All Neutrophils defeated! Exit unlocked.")


func update_objective_display() -> void:
	if is_instance_valid(hud) and hud.has_method("update_level_objective"):
		hud.update_level_objective(
			defeated_neutrophils,
			total_neutrophils
		)


# --------------------------------------------------------------------------
# Minimap provider
# --------------------------------------------------------------------------

func minimap_bounds() -> Rect2:
	var floor_node := get_node_or_null("Floor") as Polygon2D

	if floor_node == null or floor_node.polygon.size() < 3:
		return Rect2(-1200.0, -3200.0, 3100.0, 4500.0)

	return _points_bounds(_world_points(floor_node))


func minimap_outline() -> Array:
	var polys: Array = []
	var floor_node := get_node_or_null("Floor") as Polygon2D

	if floor_node != null and floor_node.polygon.size() >= 3:
		polys.append(_world_points(floor_node))

	return polys


func _world_points(poly: Polygon2D) -> PackedVector2Array:
	var out := PackedVector2Array()

	for p in poly.polygon:
		out.append(poly.global_transform * p)

	return out


func _points_bounds(points: PackedVector2Array) -> Rect2:
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)

	for p in points:
		mn = mn.min(p)
		mx = mx.max(p)

	return Rect2(mn, mx - mn)


# --------------------------------------------------------------------------
# Save confirmation dialog handling
# --------------------------------------------------------------------------
const SAVE_CONFIRMATION_SCENE: String = "res://scenes/save_confirmation.tscn"

static var _dialog_instance: Control = null
static var _is_showing: bool = false

func open_save_confirmation() -> void:
	if _is_showing or _dialog_instance != null:
		return
	_is_showing = true
	_dialog_instance = preload(SAVE_CONFIRMATION_SCENE).instantiate()
	add_child(_dialog_instance)
	# Connect to dialog buttons - use the button names from the scene
	var sd: Control = _dialog_instance
	sd.save_exit_btn.pressed.connect(_on_save_exit_pressed)
	sd.exit_without_save_btn.pressed.connect(_on_exit_without_save_pressed)
	sd.cancel_btn.pressed.connect(_on_cancel_pressed)

func _on_save_exit_pressed() -> void:
	_is_showing = false
	remove_child(_dialog_instance)
	_dialog_instance.free()
	_dialog_instance = null
	GameManager.log_gameplay("Game: Saving progress before returning to main menu")
	# TODO: Implement actual save using ConfigFile
	transition_to_main_menu()

func _on_exit_without_save_pressed() -> void:
	_is_showing = false
	remove_child(_dialog_instance)
	_dialog_instance.free()
	_dialog_instance = null
	transition_to_main_menu()

func _on_cancel_pressed() -> void:
	_is_showing = false
	remove_child(_dialog_instance)
	_dialog_instance.free()
	_dialog_instance = null
	pass

func transition_to_main_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _create_level_background() -> void:
	var background := Polygon2D.new()
	background.name = "LevelBackground"
	background.polygon = PackedVector2Array([
		Vector2(-10000, -10000),
		Vector2(10000, -10000),
		Vector2(10000, 10000),
		Vector2(-10000, 10000)
	])
	background.color = Color("#21121C")
	background.z_index = -100
	add_child(background)
