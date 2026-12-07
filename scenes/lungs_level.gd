
extends Node2D

const MAP := preload("res://scenes/lungs_map.gd")
const HOST_CELL_SCENE := preload("res://scenes/cell.tscn")
const NEUTROPHIL_SCENE := preload("res://scenes/neutrophil.tscn")
const MACROPHAGE_SCENE := preload("res://scenes/macrophage.tscn")
const B_CELL_SCENE := preload("res://scenes/b_cell.tscn")
const DENDRITIC_SCENE := preload("res://scenes/dendritic_cell.tscn")
const NKT_SCENE := preload("res://scenes/nkt_cell.tscn")
const REGISTRY_SCRIPT := preload("res://scenes/nkt_host_registry.gd")
const EXIT_VISUAL_SCENE := preload("res://scenes/biological_exit_visual.tscn")
const ExitVisual = preload("res://scenes/biological_exit_visual.gd")
const NAVIGATION_SCRIPT := preload("res://scenes/lungs_navigation.gd")

const HOST_CELL_PLAN := {
	5: 1, 6: 1, 7: 1, 8: 1,
	9: 2, 10: 2, 11: 2, 12: 2,
	13: 2, 14: 2, 15: 2, 16: 2,
}

const NEUTROPHIL_PLAN := {
	2: 1, 3: 1, 4: 1, 5: 2, 6: 1,
	7: 2, 8: 1, 9: 1, 10: 1, 13: 1, 15: 1,
}

const MACROPHAGE_PLAN := {
	5: 1, 6: 1, 8: 1, 12: 1, 16: 1,
}

const B_CELL_PLAN := {
	3: 1, 4: 1, 5: 1, 8: 1, 10: 1, 14: 1,
}

const DENDRITIC_PLAN := {
	4: 1, 7: 1, 11: 1, 15: 1,
}

const NKT_PLAN := {
	6: 1, 10: 1, 14: 1,
}

# Host-cell chamber ids assigned to each NKT so surveillance is distributed
# across the left and right lungs. Chambers 5-8 contain one cell each;
# chambers 9-16 contain two each.
const NKT_SECTIONS := [
	[5, 6, 7, 8, 9, 10],
	[11, 12, 13],
	[14, 15, 16],
]

const EXIT_RADIUS := 64.0
const GOLDEN_ANGLE := 2.399963229728653

var _hud: Node = null
var _registry: Node = null
var _total_cells: int = 0
var _completed_cells: int = 0
var _cell_ids_by_chamber: Dictionary = {}
var _exit: Area2D = null
var _exit_visual: ExitVisual = null
var _exit_label: Label = null
var _exit_locked: bool = true
var _level_complete: bool = false
var _navigation: RefCounted


func _ready() -> void:
	add_to_group("lungs_gameplay")
	_navigation = NAVIGATION_SCRIPT.new()
	_navigation.build()
	_hud = get_tree().get_first_node_in_group("hud")

	_spawn_host_cells()
	_create_registry()
	_spawn_neutrophils()
	_spawn_macrophages()
	_spawn_b_cells()
	_spawn_dendritic_cells()
	_spawn_nkt_cells()

	_create_exit()
	_update_objective()

	GameManager.log_gameplay(
		"[Lungs] Gameplay ready - %d host cells, %d neutrophils, %d macrophages, %d B cells, %d dendritic cells, %d NKT cells.",
		[
			_total_cells,
			_count_plan(NEUTROPHIL_PLAN),
			_count_plan(MACROPHAGE_PLAN),
			_count_plan(B_CELL_PLAN),
			_count_plan(DENDRITIC_PLAN),
			_count_plan(NKT_PLAN),
		]
	)


func is_navigation_segment_clear(a: Vector2, b: Vector2, clearance: float) -> bool:
	return _navigation.segment_is_clear(a, b, clearance)


func get_navigation_route(
	start: Vector2,
	destination: Vector2,
	clearance: float
) -> PackedVector2Array:
	return _navigation.find_route(start, destination, clearance)


func _count_plan(plan: Dictionary) -> int:
	var total := 0
	for chamber in plan:
		total += int(plan[chamber])
	return total


func _spawn_host_cells() -> void:
	var seed_offset := 0
	for chamber in HOST_CELL_PLAN:
		var count: int = HOST_CELL_PLAN[chamber]
		for spawn_position in _scatter(chamber, count, seed_offset, 0.52, 62.0):
			var cell := HOST_CELL_SCENE.instantiate() as Node2D
			cell.global_position = spawn_position
			add_child(cell)
			_total_cells += 1
			if cell.has_signal("objective_completed"):
				cell.objective_completed.connect(_on_host_cell_infected)
			if not _cell_ids_by_chamber.has(chamber):
				_cell_ids_by_chamber[chamber] = []
			_cell_ids_by_chamber[chamber].append(cell.get_instance_id())
		seed_offset += 3


func _create_registry() -> void:
	_registry = Node.new()
	_registry.name = "NKTHostRegistry"
	_registry.set_script(REGISTRY_SCRIPT)
	add_child(_registry)
	if _registry.has_method("refresh"):
		_registry.refresh()


func _spawn_neutrophils() -> void:
	var seed_offset := 17
	for chamber in NEUTROPHIL_PLAN:
		var count: int = NEUTROPHIL_PLAN[chamber]
		for spawn_position in _scatter(chamber, count, seed_offset, 0.50, 58.0):
			var neutrophil := NEUTROPHIL_SCENE.instantiate() as Node2D
			neutrophil.global_position = spawn_position
			add_child(neutrophil)
		seed_offset += 5


func _spawn_macrophages() -> void:
	var seed_offset := 41
	for chamber in MACROPHAGE_PLAN:
		var count: int = MACROPHAGE_PLAN[chamber]
		for spawn_position in _scatter(chamber, count, seed_offset, 0.42, 72.0):
			var macrophage := MACROPHAGE_SCENE.instantiate() as Node2D
			macrophage.global_position = spawn_position
			add_child(macrophage)
		seed_offset += 7


func _spawn_b_cells() -> void:
	var seed_offset := 67
	for chamber in B_CELL_PLAN:
		var count: int = B_CELL_PLAN[chamber]
		for spawn_position in _scatter(chamber, count, seed_offset, 0.36, 68.0):
			var b_cell := B_CELL_SCENE.instantiate() as Node2D
			b_cell.global_position = spawn_position
			add_child(b_cell)
		seed_offset += 11


func _spawn_dendritic_cells() -> void:
	var seed_offset := 89
	for chamber in DENDRITIC_PLAN:
		var count: int = DENDRITIC_PLAN[chamber]
		for spawn_position in _scatter(chamber, count, seed_offset, 0.40, 68.0):
			var dendritic := DENDRITIC_SCENE.instantiate() as Node2D
			dendritic.global_position = spawn_position
			add_child(dendritic)
		seed_offset += 13


func _spawn_nkt_cells() -> void:
	var seed_offset := 113
	var index := 0
	for chamber in NKT_PLAN:
		var count: int = NKT_PLAN[chamber]
		for spawn_position in _scatter(chamber, count, seed_offset, 0.38, 68.0):
			var nkt := NKT_SCENE.instantiate() as Node2D
			nkt.global_position = spawn_position
			add_child(nkt)
			if nkt.has_method("setup"):
				nkt.setup(_registry, index, _count_plan(NKT_PLAN), 1.5 + float(index) * 2.2)
			if nkt.has_method("assign_subset"):
				nkt.assign_subset(_ids_for_section(index))
			index += 1
		seed_offset += 17


func _ids_for_section(index: int) -> Array:
	var out: Array = []
	if index < 0 or index >= NKT_SECTIONS.size():
		return out
	for chamber in NKT_SECTIONS[index]:
		if _cell_ids_by_chamber.has(chamber):
			out.append_array(_cell_ids_by_chamber[chamber])
	return out


func _scatter(
	chamber: int, count: int, seed_offset: int, radius_fraction: float, clearance: float
) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var center := MAP.chamber_center(chamber)
	var radii := MAP.chamber_radii(chamber)

	for i in range(count):
		var angle := fposmod(float(seed_offset) * 1.9 + float(i) * GOLDEN_ANGLE, TAU)
		var spread := sqrt(
			0.30 + 0.70 * fposmod(
				float(i) * 0.6180339887 + float(seed_offset) * 0.11,
				1.0
			)
		)
		var candidate := center + Vector2(
			cos(angle) * radii.x * radius_fraction * spread,
			sin(angle) * radii.y * radius_fraction * spread
		)
		positions.append(_walkable_near(candidate, clearance))

	return positions


func _walkable_near(target: Vector2, clearance: float = 30.0) -> Vector2:
	if MAP.walkable(target, clearance):
		return target

	for ring in range(1, 9):
		for step in range(8):
			var angle := TAU * float(step) / 8.0
			var probe := target + Vector2(
				cos(angle), sin(angle)
			) * float(ring) * 40.0

			if MAP.walkable(probe, clearance):
				return probe

	return target


func _on_host_cell_infected(_cell: Node2D) -> void:
	_completed_cells += 1
	_update_objective()

	GameManager.log_gameplay(
		"[Lungs] Host cell infected: %d / %d",
		[_completed_cells, _total_cells]
	)

	if _completed_cells >= _total_cells and _total_cells > 0:
		set_exit_locked(false)


func set_exit_locked(locked: bool) -> void:
	var was_locked := _exit_locked
	_exit_locked = locked
	if is_instance_valid(_exit):
		_exit.set_meta("exit_unlocked", not locked)
	_apply_exit_visual()
	get_tree().call_group("minimap", "queue_redraw")
	if was_locked and not locked:
		call_deferred("_check_exit_overlap_after_unlock")

	GameManager.log_gameplay(
		"Exit locked. Infect every host cell first."
		if locked else "Lungs exit unlocked!"
	)


func _check_exit_overlap_after_unlock() -> void:
	if _exit_locked or _level_complete or not is_instance_valid(_exit):
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	for body in _exit.get_overlapping_bodies():
		_on_exit_body_entered(body)
		if _level_complete:
			return
	var space := get_world_2d().direct_space_state
	var point_query := PhysicsPointQueryParameters2D.new()
	point_query.position = _exit.global_position
	point_query.collide_with_bodies = true
	point_query.collide_with_areas = false
	for hit in space.intersect_point(point_query, 32):
		var body := hit.get("collider") as Node
		if is_instance_valid(body) and body.is_in_group("player"):
			_on_exit_body_entered(body)
			return
	var exit_shape: CollisionShape2D
	for child in _exit.get_children():
		if child is CollisionShape2D:
			exit_shape = child
			break
	if exit_shape == null or exit_shape.shape == null:
		return
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = exit_shape.shape
	query.transform = exit_shape.global_transform
	query.collision_mask = _exit.collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	for result in get_world_2d().direct_space_state.intersect_shape(query, 32):
		var body := result["collider"] as Node2D
		if is_instance_valid(body) and body.is_in_group("player"):
			_on_exit_body_entered(body)
			if _level_complete:
				return


func is_exit_locked() -> bool:
	return _exit_locked


func get_progress() -> Dictionary:
	return {
		"infected": _completed_cells,
		"total": _total_cells
	}


func _create_exit() -> void:
	_exit = Area2D.new()
	_exit.name = "LevelExit"
	_exit.add_to_group("level_exit")
	_exit.set_meta("exit_unlocked", not _exit_locked)
	_exit.collision_layer = 0
	_exit.collision_mask = 0xFFFFFFFF

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = EXIT_RADIUS
	shape.shape = circle
	_exit.add_child(shape)

	_exit_visual = EXIT_VISUAL_SCENE.instantiate() as ExitVisual
	_exit_visual.name = "ExitVisual"
	_exit_visual.scale = Vector2.ONE * 0.25
	_exit.add_child(_exit_visual)

	_exit_label = Label.new()
	_exit_label.name = "ExitLabel"
	_exit_label.position = Vector2(-120.0, -152.0)
	_exit_label.size = Vector2(240.0, 42.0)
	_exit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_exit_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_label.add_theme_font_size_override("font_size", 28)
	_exit_label.add_theme_color_override("font_color", Color.WHITE)
	_exit_label.add_theme_color_override(
		"font_outline_color",
		Color("#35101D")
	)
	_exit_label.add_theme_constant_override("outline_size", 6)
	_exit.add_child(_exit_label)

	_exit.global_position = _walkable_near(MAP.route_end(), 40.0)
	_exit.body_entered.connect(_on_exit_body_entered)

	add_child(_exit)
	_apply_exit_visual()


func _apply_exit_visual() -> void:
	if _exit_visual == null or _exit_label == null:
		return
	_exit_visual.set_unlocked(not _exit_locked)

	if _exit_locked:
		_exit_label.text = "EXIT LOCKED"
		_exit_label.add_theme_color_override(
			"font_color",
			Color("#FFE1E3")
		)
	else:
		_exit_label.text = "EXIT"
		_exit_label.add_theme_color_override(
			"font_color",
			Color("#D9FFE0")
		)


func _update_objective() -> void:
	if not is_instance_valid(_hud):
		return

	if _hud.has_method("set_objective"):
		if _completed_cells <= 0:
			_hud.set_objective(
				"INFECT THE LEFT AND RIGHT LUNGS",
				"Infect host cells throughout both lung branches and alveoli.",
				0,
				_total_cells
			)

		elif _completed_cells >= _total_cells:
			_hud.set_objective(
				"PRIMARY OBJECTIVE COMPLETE",
				"Return to the tracheal entrance to complete the level.",
				_total_cells,
				_total_cells
			)

		else:
			_hud.set_objective(
				"HOST CELLS INFECTED: %d/%d"
				% [_completed_cells, _total_cells],
				"Exit locked: infect all host cells in both lungs.",
				_completed_cells,
				_total_cells
			)

	elif _hud.has_method("update_level_objective"):
		_hud.update_level_objective(
			_completed_cells,
			_total_cells,
			"HOST CELLS"
		)


func _on_exit_body_entered(body: Node2D) -> void:
	if _level_complete or _exit_locked or not body.is_in_group("player"):
		return

	_level_complete = true
	_show_completion_popup()


func _show_completion_popup() -> void:
	GameManager.show_level_completion_dialog(5)
