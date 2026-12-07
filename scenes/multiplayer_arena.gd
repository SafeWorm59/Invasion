extends Node2D

const HUD_SCENE := preload("res://scenes/hud.tscn")
const CELL_SCENE := preload("res://scenes/cell.tscn")
const NEUTROPHIL_SCENE := preload("res://scenes/neutrophil.tscn")
const MACROPHAGE_SCENE := preload("res://scenes/macrophage.tscn")
const NETWORK_DIAGNOSTICS_SCENE := preload(
	"res://scripts/network_diagnostics_overlay.gd"
)

const VIRUS_SPAWN := Vector2(-1200.0, 0.0)
const DENDRITIC_SPAWN := Vector2(1200.0, 0.0)
const REQUIRED_HOST_CELLS: int = 10

var _match_result: String = ""
var _check_timer: float = 0.0
var _spawn_protection_remaining: float = 10.0
var _last_synced_count: int = -1
var _completed_objective_ids: Dictionary = {}
var _replication_complete_cells: Dictionary = {}
var _hud: Node


func _ready() -> void:
	add_to_group("multiplayer_arena")
	_build_arena()
	_spawn_objectives_and_npcs()
	var ambient_script = preload("res://scenes/ambient_particles.gd")
	var ambient := ambient_script.new() as Node2D
	ambient.name = "AmbientParticles"
	ambient.z_index = -8
	ambient.set("particle_count", 35)
	add_child(ambient)
	_hud = HUD_SCENE.instantiate()
	_hud.name = "HUD"
	add_child(_hud)
	var diagnostics := NETWORK_DIAGNOSTICS_SCENE.new() as CanvasLayer
	diagnostics.name = "NetworkDiagnostics"
	diagnostics.set("mobile_toggle_enabled", OS.has_feature("mobile"))
	add_child(diagnostics)
	call_deferred("_configure_simulation")
	call_deferred("_spawn_players")


func get_spawn_position(role: String, peer_index: int) -> Vector2:
	var base := VIRUS_SPAWN if role == "virus" else DENDRITIC_SPAWN
	var vertical_offset := (float(peer_index) - 1.5) * 80.0
	return base + Vector2(0.0, vertical_offset)


func _spawn_players() -> void:
	MultiplayerSession.spawn_arena_players()


func _configure_simulation() -> void:
	MultiplayerSession.configure_arena_simulation()


func _process(delta: float) -> void:
	if not MultiplayerSession.is_session_active or not MultiplayerSession.is_host:
		return
	if not MultiplayerSession.is_match_ready() or not _match_result.is_empty():
		return
	_spawn_protection_remaining = maxf(_spawn_protection_remaining - delta, 0.0)
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = 0.25
	_update_completed_replications()
	var completed_count := _completed_objective_ids.size()
	if completed_count != _last_synced_count:
		_last_synced_count = completed_count
		MultiplayerSession.sync_objective_progress(completed_count, REQUIRED_HOST_CELLS)
	if completed_count >= REQUIRED_HOST_CELLS:
		_finish_match("virus")
		return
	var virus_count := 0
	var active_viruses := 0
	for peer_id in MultiplayerSession.get_lobby_peer_ids():
		if MultiplayerSession.get_player_role(peer_id) != "virus":
			continue
		virus_count += 1
		var health := MultiplayerSession.get_player_health(peer_id)
		if not bool(health.get("defeated", false)):
			active_viruses += 1
	if virus_count > 0 and active_viruses == 0:
		_finish_match("dendritic")


func _finish_match(winning_role: String) -> void:
	if not _match_result.is_empty():
		return
	_match_result = winning_role
	MultiplayerSession.finish_match(winning_role)


func _spawn_objectives_and_npcs() -> void:
	var cell_positions := [
		Vector2(-1200.0, 200.0),
		Vector2(-450.0, -600.0),
		Vector2(-450.0, -780.0),
		Vector2(-450.0, 600.0),
		Vector2(-450.0, 780.0),
		Vector2(450.0, -600.0),
		Vector2(450.0, -780.0),
		Vector2(450.0, 600.0),
		Vector2(450.0, 780.0),
		Vector2(1200.0, -200.0),
	]
	for index in range(cell_positions.size()):
		var cell := CELL_SCENE.instantiate() as Node2D
		cell.name = "ArenaHostCell_%d" % (index + 1)
		cell.position = cell_positions[index]
		cell.add_to_group("host_cells")
		cell.add_to_group("arena_network_entities")
		cell.replication_completed.connect(_on_cell_replication_completed)
		cell.set("replication_time", 8.0)
		add_child(cell)
	var neutrophil := NEUTROPHIL_SCENE.instantiate() as Node2D
	neutrophil.name = "ArenaNeutrophil"
	neutrophil.position = Vector2(0.0, -600.0)
	neutrophil.add_to_group("arena_network_entities")
	add_child(neutrophil)
	var second_neutrophil := NEUTROPHIL_SCENE.instantiate() as Node2D
	second_neutrophil.name = "ArenaNeutrophil2"
	second_neutrophil.position = Vector2(0.0, 600.0)
	second_neutrophil.add_to_group("arena_network_entities")
	add_child(second_neutrophil)
	var macrophage := MACROPHAGE_SCENE.instantiate() as Node2D
	macrophage.name = "ArenaMacrophage"
	macrophage.position = Vector2(1050.0, 0.0)
	macrophage.add_to_group("arena_network_entities")
	add_child(macrophage)


func _on_cell_replication_completed(cell: Node2D) -> void:
	if not is_instance_valid(cell) or cell.get("eliminated") == true:
		return
	_replication_complete_cells[cell.get_instance_id()] = cell


func _update_completed_replications() -> void:
	for instance_id in _replication_complete_cells.keys():
		var cell := _replication_complete_cells[instance_id] as Node2D
		if not is_instance_valid(cell) or cell.get("eliminated") == true:
			_replication_complete_cells.erase(instance_id)
			continue
		var owner_peer_id := int(cell.get("infected_by_peer_id"))
		var owner := MultiplayerSession.get_player_for_peer(owner_peer_id)
		if not is_instance_valid(owner) or owner.get("is_dead") == true:
			continue
		if (
			owner.get("inside_cell") == true
			or owner.get("is_transitioning") == true
			or not owner.visible
		):
			continue
		cell.set("arena_objective_complete", true)
		_completed_objective_ids[instance_id] = true
		_replication_complete_cells.erase(instance_id)

var _arena_outline := PackedVector2Array()

func minimap_bounds() -> Rect2:
	return Rect2(-1600.0, -1000.0, 3200.0, 2000.0)


func minimap_outline() -> Array:
	return [_arena_outline]


func _build_arena() -> void:
	var rooms: Array[Vector2] = [
		Vector2(-1200, 0),
		Vector2(-450, -600),
		Vector2(450, -600),
		Vector2(-450, 600),
		Vector2(450, 600),
		Vector2(1200, 0)
	]

	var links: Array[Vector2i] = [
		Vector2i(0, 1),
		Vector2i(1, 2),
		Vector2i(2, 5),
		Vector2i(0, 3),
		Vector2i(3, 4)
	]

	var pieces: Array[PackedVector2Array] = []

	for room in rooms:
		var polygon := PackedVector2Array()

		for i in range(64):
			var angle := TAU * float(i) / 64.0
			polygon.append(
				room + Vector2(cos(angle), sin(angle)) * 320.0
			)

		pieces.append(polygon)

	for link in links:
		var a := rooms[link.x]
		var b := rooms[link.y]
		var normal := (b - a).normalized().orthogonal() * 140.0

		pieces.append(PackedVector2Array([
			a + normal,
			b + normal,
			b - normal,
			a - normal
		]))

	var merged: Array[PackedVector2Array] = []

	for piece in pieces:
		var candidate := piece
		var index := 0

		while index < merged.size():
			var result := Geometry2D.merge_polygons(
				candidate, merged[index]
			)

			if result.size() == 1:
				candidate = result[0]
				merged.remove_at(index)
				index = 0
			else:
				index += 1

		merged.append(candidate)

	var background := Polygon2D.new()

	background.polygon = PackedVector2Array([
		Vector2(-5000, -5000),
		Vector2(5000, -5000),
		Vector2(5000, 5000),
		Vector2(-5000, 5000)
	])

	background.color = Color("#21121C")
	background.z_index = -20
	add_child(background)

	var wall := StaticBody2D.new()
	wall.name = "ArenaBoundary"
	wall.collision_layer = 1
	wall.collision_mask = 0
	add_child(wall)

	if merged.size() != 1:
		push_error("Arena geometry did not merge into one polygon.")
		return

	_arena_outline = merged[0]

	var floor_node := Polygon2D.new()
	floor_node.name = "Floor"
	floor_node.polygon = _arena_outline
	floor_node.color = Color("#512638")
	floor_node.z_index = -10
	add_child(floor_node)

	var outline := Line2D.new()
	outline.points = _arena_outline
	outline.closed = true
	outline.width = 12.0
	outline.default_color = Color("#9C536A")
	outline.joint_mode = Line2D.LINE_JOINT_ROUND
	outline.z_index = -9
	add_child(outline)

	var boundary := CollisionPolygon2D.new()
	boundary.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	boundary.polygon = _arena_outline
	wall.add_child(boundary)

	GameManager.log_gameplay("ARENA_GEOMETRY_READY")
	GameManager.log_gameplay(
		"ARENA_BOUNDARY_VERTICES=%d",
		[_arena_outline.size()]
	)


func is_spawn_protected() -> bool:
	return _spawn_protection_remaining > 0.0


func is_valid_arena_position(world_position: Vector2) -> bool:
	if _arena_outline.size() < 3:
		return false
	return Geometry2D.is_point_in_polygon(
		to_local(world_position), _arena_outline
	)


func is_valid_arena_motion(from_position: Vector2, to_position: Vector2) -> bool:
	if not is_valid_arena_position(from_position):
		return false
	if not is_valid_arena_position(to_position):
		return false

	var start := to_local(from_position)
	var destination := to_local(to_position)

	if start.distance_squared_to(destination) < 0.001:
		return true

	for i in range(_arena_outline.size()):
		var a := _arena_outline[i]
		var b := _arena_outline[(i + 1) % _arena_outline.size()]
		var intersection: Variant = Geometry2D.segment_intersects_segment(
			start, destination, a, b
		)
		if intersection != null:
			return false

	return true
