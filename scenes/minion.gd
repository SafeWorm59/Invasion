
extends CharacterBody2D

enum CommandMode {
	FOLLOW,
	CAPTURE,
	DEFEND
}

const ENEMY_GROUPS: Array[String] = ["immune_cells", "nkt_cells"]
const DEFEND_ALERT_RADIUS: float = 300.0
const DEFEND_CHASE_RADIUS: float = 160.0
const CAPTURE_SLOT_SCAN_INTERVAL: float = 0.25
const DEFEND_TARGET_SCAN_INTERVAL: float = 0.2
const DEFEND_SLOT_SCAN_INTERVAL: float = 0.25
const NAVIGATION_TARGET_REFRESH_INTERVAL: float = 0.25
const NAVIGATION_STUCK_THRESHOLD: float = 0.4
const NAVIGATION_AVOIDANCE_DURATION: float = 0.3
const SEPARATION_SCAN_INTERVAL: float = 0.20
const SEPARATION_DISTANCE: float = 24.0
const SEPARATION_STRENGTH: float = 28.0
const NAVIGATION_SEARCH_DIRECTIONS: Array[Vector2] = [
	Vector2.RIGHT,
	Vector2.DOWN,
	Vector2.LEFT,
	Vector2.UP,
	Vector2(0.70710678, 0.70710678),
	Vector2(-0.70710678, 0.70710678),
	Vector2(-0.70710678, -0.70710678),
	Vector2(0.70710678, -0.70710678),
]

@export var minion_radius: float = 10.0
@export var minion_color: Color = Color("#ff6655")
@export var follow_speed: float = 115.0
@export var follow_distance: float = 35.0

@export var max_health: int = 20
@export var death_animation_duration: float = 0.3
@export var capture_attack_damage: int = 5
@export var capture_attack_interval: float = 0.8
@export var surround_distance: float = 48.0
@export var attack_slot_spacing: float = 28.0

@export var attack_animation_duration: float = 0.22
@export var attack_lunge_distance: float = 10.0

@export var engulf_animation_duration: float = 0.65

var health: int = 20
var player: Node2D = null
var owner_peer_id: int = -1
var network_entity_id: int = 0
var capture_target: Node2D = null
var formation_offset: Vector2 = Vector2.ZERO

var command_mode: CommandMode = CommandMode.FOLLOW
var defend_position: Vector2 = Vector2.ZERO
var _defend_order_active: bool = false

var capture_attack_timer: float = 0.0

var attack_animation_timer: float = 0.0
var is_attacking: bool = false
var attack_direction: Vector2 = Vector2.RIGHT

var temporary_defense: bool = false
var _capture_slot_refresh_timer: float = 0.0
var _capture_slot_index: int = 0
var _capture_formation_direction: Vector2 = Vector2.UP
var _defend_slot_index: int = 0
var _defend_slot_refresh_timer: float = 0.0
var _defend_scan_timer: float = 0.0
var _cached_defend_target: Node2D = null
var _navigation_target: Vector2 = Vector2.ZERO
var _resolved_navigation_target: Vector2 = Vector2.ZERO
var _navigation_target_refresh_timer: float = 0.0
var _navigation_stuck_timer: float = 0.0
var _navigation_avoidance_timer: float = 0.0
var _navigation_avoidance_direction: Vector2 = Vector2.ZERO
var _navigation_avoidance_side: float = 1.0
var _separation_scan_timer: float = 0.0
var _separation_steering: Vector2 = Vector2.ZERO

var dying: bool = false
var being_engulfed: bool = false
var death_timer: float = 0.0
var engulf_timer: float = 0.0
var engulf_target: Node2D = null

## Host-cell ownership. Set by cell.gd when the minion is spawned, so an NKT
## cell can remove exactly the minions belonging to the cell it destroys.
var source_cell: Node2D = null
var owner_cell_id: int = 0
var dissolved: bool = false

var fragment_angles: Array[float] = []
var fragment_distances: Array[float] = []


func _ready() -> void:
	add_to_group("minions")
	if (
		MultiplayerSession.is_session_active
		and is_instance_valid(get_tree().current_scene)
		and get_tree().current_scene.is_in_group("multiplayer_arena")
	):
		add_to_group("arena_network_entities")
		add_to_group("network_minions")
	health = max_health
	player = _resolve_owner_player()

	_assign_distinct_formation_offset()

	if (
		MultiplayerSession.is_session_active
		and is_instance_valid(get_tree().current_scene)
		and get_tree().current_scene.is_in_group("multiplayer_arena")
		and not MultiplayerSession.is_host
	):
		collision_layer = 0
		collision_mask = 0
	else:
		collision_layer = 2
		collision_mask = 1
	queue_redraw()


func _resolve_owner_player() -> Node2D:
	if MultiplayerSession.is_session_active:
		if owner_peer_id <= 0:
			return null
		return MultiplayerSession.get_player_for_peer(owner_peer_id)
	return MultiplayerSession.get_nearest_virus_player(global_position)


func _assign_distinct_formation_offset() -> void:
	var owned_minions: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group("minions"):
		if not is_instance_valid(node) or node == self:
			continue
		if source_cell != null and node.get("source_cell") == source_cell:
			owned_minions.append(node)
		elif owner_peer_id >= 0 and int(node.get("owner_peer_id")) == owner_peer_id:
			owned_minions.append(node)

	var index := owned_minions.size()
	var radius := 38.0
	if index > 0:
		radius = 38.0 + float((index - 1) / 8) * 22.0
	var angle := TAU * float(index) / 10.0
	formation_offset = Vector2(cos(angle), sin(angle)) * radius


func set_command(
	new_command: CommandMode,
	command_position: Vector2 = Vector2.ZERO
) -> void:
	if dying or being_engulfed:
		return
	if command_mode == new_command:
		if new_command == CommandMode.DEFEND:
			return
		if new_command == CommandMode.FOLLOW:
			return
		if new_command == CommandMode.CAPTURE:
			return

	var previous_capture_target := capture_target
	var log_defend_activation := (
		new_command == CommandMode.DEFEND
		and not _defend_order_active
		and not _owner_has_defending_minion()
	)
	temporary_defense = false
	command_mode = new_command
	_defend_order_active = command_mode == CommandMode.DEFEND
	_capture_slot_refresh_timer = 0.0
	_defend_slot_refresh_timer = 0.0
	_defend_scan_timer = 0.0
	_cached_defend_target = null

	if command_mode == CommandMode.CAPTURE:
		capture_target = find_nearest_enemy(global_position)
		if is_instance_valid(capture_target):
			_update_capture_formation_direction(capture_target)
		capture_attack_timer = 0.0
		is_attacking = false
		attack_animation_timer = 0.0
		GameManager.log_gameplay("Minion seeking an enemy.")

	elif command_mode == CommandMode.FOLLOW:
		capture_target = null
		is_attacking = false
		attack_animation_timer = 0.0
		GameManager.log_gameplay("Minion command: Follow")

	elif command_mode == CommandMode.DEFEND:
		capture_target = null
		capture_attack_timer = 0.0
		is_attacking = false
		attack_animation_timer = 0.0
		defend_position = command_position
		if log_defend_activation and not MultiplayerSession.is_session_active:
			GameManager.log_gameplay(
				"[Minion Defense] DEFEND activated for owner peer %d; %d living owned minions."
				,
				[owner_peer_id, _count_living_owned_minions()]
			)

	_update_restraint_for_target(previous_capture_target)
	_update_restraint_for_target(capture_target)
	queue_redraw()


# Used by the HUD to give every minion the same target.
func set_capture_target(target_node: Node2D) -> void:
	if dying or being_engulfed:
		return

	if not is_instance_valid(target_node):
		return
	if (
		command_mode == CommandMode.CAPTURE
		and capture_target == target_node
		and _defend_order_active == false
	):
		return

	var previous_capture_target := capture_target
	temporary_defense = false
	_defend_order_active = false
	command_mode = CommandMode.CAPTURE
	capture_target = target_node
	_update_capture_formation_direction(target_node)
	_capture_slot_refresh_timer = 0.0
	_defend_slot_refresh_timer = 0.0
	_cached_defend_target = null
	capture_attack_timer = 0.0
	is_attacking = false
	attack_animation_timer = 0.0

	_update_restraint_for_target(previous_capture_target)
	_update_restraint_for_target(capture_target)
	GameManager.log_gameplay("Minion assigned shared capture target.")


func apply_network_capture_target(target_node: Node2D) -> void:
	capture_target = target_node


func _update_restraint_for_target(target_node: Variant) -> void:
	if not is_instance_valid(target_node):
		return
	if not target_node is Node2D or not target_node.has_method("update_restraint"):
		return
	target_node.update_restraint()


func _update_capture_formation_direction(target_node: Node2D) -> void:
	if is_instance_valid(player):
		var direction := target_node.global_position.direction_to(
			player.global_position
		)
		if direction.length_squared() > 0.001:
			_capture_formation_direction = direction.normalized()


func is_contributing_to_restraint(target_node: Node2D) -> bool:
	if (
		dying
		or being_engulfed
		or dissolved
		or (
			_has_property(target_node, "defeated")
			and target_node.get("defeated") == true
		)
		or (
			_has_property(target_node, "eliminated")
			and target_node.get("eliminated") == true
		)
		or capture_target != target_node
	):
		return false
	return (
		command_mode == CommandMode.CAPTURE
		or (
			command_mode == CommandMode.DEFEND
			and _defend_order_active
			and _cached_defend_target == target_node
		)
	)


func _owner_has_defending_minion() -> bool:
	for node in get_tree().get_nodes_in_group("minions"):
		if (
			node != self
			and is_instance_valid(node)
			and int(node.get("owner_peer_id")) == owner_peer_id
			and node.get("command_mode") == CommandMode.DEFEND
			and node.get("_defend_order_active") == true
			and node.get("dying") != true
			and node.get("being_engulfed") != true
		):
			return true
	return false


func _count_living_owned_minions() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("minions"):
		if (
			is_instance_valid(node)
			and int(node.get("owner_peer_id")) == owner_peer_id
			and node.get("dying") != true
			and node.get("being_engulfed") != true
			and node.get("dissolved") != true
		):
			count += 1
	return count


# Called when a Neutrophil successfully attacks the player.
func respond_to_player_attack(attacking_enemy: Node2D) -> void:
	if dying or being_engulfed:
		return

	if not is_instance_valid(attacking_enemy):
		return

	if attacking_enemy.get("defeated") == true:
		return

	if _defend_order_active and command_mode == CommandMode.DEFEND:
		if _cached_defend_target != attacking_enemy:
			GameManager.log_gameplay(
				"[Minion Defense] %s acquired attacking threat %s."
				,
				[name, attacking_enemy.name]
			)
		var previous_target := _cached_defend_target
		_cached_defend_target = attacking_enemy
		capture_target = attacking_enemy
		_defend_scan_timer = 0.0
		capture_attack_timer = 0.0
		_update_restraint_for_target(previous_target)
		_update_restraint_for_target(attacking_enemy)
		return

	var previous_target := capture_target
	temporary_defense = true
	command_mode = CommandMode.CAPTURE
	capture_target = attacking_enemy
	_capture_slot_refresh_timer = 0.0
	_cached_defend_target = null
	capture_attack_timer = 0.0
	is_attacking = false
	attack_animation_timer = 0.0

	_update_restraint_for_target(previous_target)
	_update_restraint_for_target(attacking_enemy)
	GameManager.log_gameplay("Minion responding to an attack on the player!")


func find_nearest_enemy(origin: Vector2, max_distance: float = INF) -> Node2D:
	var nearest: Node2D = null
	var nearest_distance: float = max_distance

	for group_name in ENEMY_GROUPS:
		for node in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(node) or not node is Node2D:
				continue

			if node.get("defeated") == true or not node.has_method("take_damage"):
				continue

			var enemy := node as Node2D
			var distance := origin.distance_to(enemy.global_position)

			if distance < nearest_distance:
				nearest_distance = distance
				nearest = enemy

	return nearest


func _physics_process(delta: float) -> void:
	if MultiplayerSession.is_session_active:
		if (
			not MultiplayerSession.is_host
			or MultiplayerSession.is_global_paused()
			or not MultiplayerSession.is_match_ready()
			or MultiplayerSession.is_match_finished()
		):
			return
	if dissolved:
		return

	if being_engulfed:
		update_engulf_animation(delta)
		return

	if dying:
		death_timer += delta
		queue_redraw()

		if death_timer >= death_animation_duration:
			queue_free()

		return

	if is_attacking:
		attack_animation_timer += delta

		if attack_animation_timer >= attack_animation_duration:
			is_attacking = false
			attack_animation_timer = 0.0

		queue_redraw()

	if not is_instance_valid(player):
		player = _resolve_owner_player()

	if not is_instance_valid(player):
		velocity = Vector2.ZERO
		return

	if _defend_order_active:
		defend_position = player.global_position
	_navigation_target_refresh_timer = maxf(
		_navigation_target_refresh_timer - delta,
		0.0
	)
	_navigation_avoidance_timer = maxf(
		_navigation_avoidance_timer - delta,
		0.0
	)

	# A defeated target ends the capture or temporary defense.
	if command_mode == CommandMode.CAPTURE:
		if not is_instance_valid(capture_target):
			_return_from_capture_target()

		elif capture_target.get("defeated") == true:
			_return_from_capture_target()
		elif (
			temporary_defense
			and _defend_order_active
			and capture_target.global_position.distance_to(defend_position)
				> DEFEND_ALERT_RADIUS
		):
			_return_from_capture_target()

	match command_mode:
		CommandMode.FOLLOW:
			follow_player()

		CommandMode.CAPTURE:
			capture_behavior(delta)

		CommandMode.DEFEND:
			defend_position_behavior(delta)

	_separation_scan_timer -= delta
	if _separation_scan_timer <= 0.0:
		_update_lightweight_separation()
		_separation_scan_timer = SEPARATION_SCAN_INTERVAL
	velocity += _separation_steering

	var movement_start := global_position
	move_and_slide()
	_update_navigation_recovery(delta, movement_start)


func _update_lightweight_separation() -> void:
	var separation := Vector2.ZERO
	var checked := 0
	for node in get_tree().get_nodes_in_group("minions"):
		if checked >= 24:
			break
		if not is_instance_valid(node) or node == self or node.get("dying") == true:
			continue
		if owner_peer_id >= 0 and int(node.get("owner_peer_id")) != owner_peer_id:
			continue
		var offset: Vector2 = global_position - node.global_position
		var distance := offset.length()
		if distance <= 0.001:
			var stable_angle := float(get_instance_id() % 360) * TAU / 360.0
			separation += Vector2.RIGHT.rotated(stable_angle)
		elif distance < SEPARATION_DISTANCE:
			separation += offset.normalized() * (
				SEPARATION_STRENGTH * (SEPARATION_DISTANCE - distance)
					/ SEPARATION_DISTANCE
			)
		checked += 1
	_separation_steering = separation.limit_length(SEPARATION_STRENGTH)


func _return_from_capture_target() -> void:
	var previous_target := capture_target
	capture_target = null
	command_mode = (
		CommandMode.DEFEND
		if _defend_order_active
		else CommandMode.FOLLOW
	)
	temporary_defense = false
	is_attacking = false
	attack_animation_timer = 0.0
	capture_attack_timer = 0.0
	_capture_slot_refresh_timer = 0.0
	_defend_scan_timer = 0.0
	_cached_defend_target = null

	if command_mode == CommandMode.FOLLOW:
		GameManager.log_gameplay("Minion returning to the player.")
	_update_restraint_for_target(previous_target)


func follow_player() -> void:
	var target_position: Vector2 = (
		player.global_position + formation_offset
	)

	move_toward_position(target_position, follow_distance)


func capture_behavior(delta: float) -> void:
	if not is_instance_valid(capture_target):
		velocity = Vector2.ZERO
		return

	_capture_slot_refresh_timer -= delta
	if _capture_slot_refresh_timer <= 0.0:
		_refresh_capture_slot_index()
		_capture_slot_refresh_timer = CAPTURE_SLOT_SCAN_INTERVAL

	var slot_position: Vector2 = get_capture_slot_position()
	move_toward_position(slot_position, 5.0)

	if (
		capture_target.has_method("is_restrained")
		and not capture_target.is_restrained()
	):
		return

	capture_attack_timer -= delta

	var distance_to_target: float = global_position.distance_to(
		capture_target.global_position
	)

	if (
		distance_to_target <= surround_distance + 30.0
		and capture_attack_timer <= 0.0
	):
		capture_attack_timer = capture_attack_interval

		attack_direction = global_position.direction_to(
			capture_target.global_position
		)

		is_attacking = true
		attack_animation_timer = 0.0
		queue_redraw()

		if capture_target.has_method("take_damage"):
			var previous_health := int(capture_target.get("health"))
			capture_target.take_damage(capture_attack_damage)
			if (
				OS.is_debug_build()
				and is_instance_valid(capture_target)
				and capture_target.is_in_group("neutrophils")
			):
				var current_health := int(capture_target.get("health"))
				if current_health < previous_health:
					GameManager.log_gameplay(
						"[Combat] %s hit %s for %d; HP %d/%d."
						,
						[
							name,
							capture_target.name,
							previous_health - current_health,
							current_health,
							int(capture_target.get("max_health")),
						]
					)


# Staggered positions instead of a circular formation.
func get_capture_slot_position() -> Vector2:
	var row: int = _capture_slot_index / 3
	var column: int = _capture_slot_index % 3

	var horizontal_offset: float = (
		float(column - 1) * attack_slot_spacing
	)

	if row % 2 == 1:
		horizontal_offset += attack_slot_spacing * 0.5

	var target_to_player := _capture_formation_direction
	if target_to_player.length_squared() < 0.001:
		target_to_player = Vector2.UP

	var sideways := target_to_player.rotated(PI / 2.0)

	var forward_distance: float = (
		surround_distance + float(row) * attack_slot_spacing
	)
	if _has_property(capture_target, "restraint_radius"):
		var restraint_radius := maxf(
			float(capture_target.get("restraint_radius"))
				- maxf(minion_radius * 2.0, 8.0),
			surround_distance
		)
		var maximum_forward := sqrt(
			maxf(
				restraint_radius * restraint_radius
					- horizontal_offset * horizontal_offset,
				0.0
			)
		)
		forward_distance = minf(
			forward_distance,
			maxf(maximum_forward, surround_distance)
		)

	return (
		capture_target.global_position
		+ target_to_player * forward_distance
		+ sideways * horizontal_offset
	)


func _refresh_capture_slot_index() -> void:
	var squad: Array[Node2D] = []

	for node in get_tree().get_nodes_in_group("minions"):
		if not is_instance_valid(node) or not node is Node2D:
			continue

		var minion := node as Node2D

		if minion.get("dying") == true:
			continue

		if minion.get("being_engulfed") == true:
			continue
		if minion.get("dissolved") == true:
			continue

		if minion.get("command_mode") != CommandMode.CAPTURE:
			continue

		if minion.get("capture_target") != capture_target:
			continue

		squad.append(minion)

	squad.sort_custom(
		func(a: Node2D, b: Node2D) -> bool:
			return a.get_instance_id() < b.get_instance_id()
	)
	var slot_index: int = squad.find(self)
	_capture_slot_index = maxi(slot_index, 0)


func _refresh_defend_slot_index() -> void:
	var squad: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group("minions"):
		if (
			not is_instance_valid(node)
			or not node is Node2D
			or node.get("dying") == true
			or node.get("being_engulfed") == true
			or node.get("dissolved") == true
		):
			continue
		if (
			int(node.get("owner_peer_id")) == owner_peer_id
			and int(node.get("command_mode")) == CommandMode.DEFEND
			and node.get("_cached_defend_target") == _cached_defend_target
		):
			squad.append(node)
	squad.sort_custom(func(a: Node2D, b: Node2D): return a.get_instance_id() < b.get_instance_id())
	_defend_slot_index = maxi(squad.find(self), 0)


func get_defend_slot_position(threat: Node2D) -> Vector2:
	var threat_to_owner := (
		threat.global_position.direction_to(player.global_position)
		if is_instance_valid(player)
		else Vector2.UP
	)
	var sideways := threat_to_owner.rotated(PI / 2.0)
	var row: int = _defend_slot_index / 3
	var column: int = _defend_slot_index % 3
	var lateral := float(column - 1) * attack_slot_spacing
	if row % 2 == 1:
		lateral += attack_slot_spacing * 0.5
	var distance_from_threat := surround_distance + float(row) * attack_slot_spacing
	var slot := (
		threat.global_position
		+ threat_to_owner * distance_from_threat
		+ sideways * lateral
	)
	if is_instance_valid(player):
		var owner_distance := player.global_position.distance_to(slot)
		if owner_distance > DEFEND_CHASE_RADIUS:
			slot = (
				player.global_position
				+ player.global_position.direction_to(threat.global_position)
					* DEFEND_CHASE_RADIUS
			)
	return slot


func defend_position_behavior(delta: float) -> void:
	_defend_scan_timer -= delta
	if (
		_defend_scan_timer <= 0.0
		or (
			is_instance_valid(_cached_defend_target)
			and not _is_valid_defend_target(_cached_defend_target)
		)
	):
		var previous_target := _cached_defend_target
		_cached_defend_target = _find_urgent_defend_target()
		_defend_scan_timer = DEFEND_TARGET_SCAN_INTERVAL
		if previous_target != _cached_defend_target:
			capture_attack_timer = 0.0
			is_attacking = false
			capture_target = _cached_defend_target
			_defend_slot_refresh_timer = 0.0
			if previous_target != null:
				var transition := (
					"eliminated"
					if (
						is_instance_valid(previous_target)
						and previous_target.get("defeated") == true
					)
					else "lost"
				)
				GameManager.log_gameplay(
					"[Minion Defense] Threat %s %s."
					,
					[
						previous_target.name if is_instance_valid(previous_target) else "target",
						transition,
					]
				)
			if is_instance_valid(_cached_defend_target):
				GameManager.log_gameplay(
					"[Minion Defense] %s acquired threat %s."
					,
					[name, _cached_defend_target.name]
				)
			elif previous_target != null:
				GameManager.log_gameplay(
					"[Minion Defense] %s returning to defensive formation."
					,
					[name]
				)
			_update_restraint_for_target(previous_target)
			_update_restraint_for_target(_cached_defend_target)

	var threat := _cached_defend_target
	if is_instance_valid(threat):
		_defend_slot_refresh_timer -= delta
		if _defend_slot_refresh_timer <= 0.0:
			_refresh_defend_slot_index()
			_defend_slot_refresh_timer = DEFEND_SLOT_SCAN_INTERVAL
		var pursuit_position := get_defend_slot_position(threat)
		var owner_to_threat := player.global_position.direction_to(
			threat.global_position
		)
		var owner_distance := player.global_position.distance_to(
			pursuit_position
		)
		if owner_distance > DEFEND_CHASE_RADIUS:
			pursuit_position = (
				player.global_position
				+ owner_to_threat * DEFEND_CHASE_RADIUS
			)

		var distance_to_threat := global_position.distance_to(
			threat.global_position
		)
		if distance_to_threat > surround_distance + 30.0:
			move_toward_position(pursuit_position, 8.0)
		else:
			velocity = Vector2.ZERO

		capture_attack_timer = maxf(capture_attack_timer - delta, 0.0)
		if (
			distance_to_threat <= surround_distance + 30.0
			and capture_attack_timer <= 0.0
		):
			capture_attack_timer = capture_attack_interval
			if (
				threat.has_method("is_restrained")
				and not threat.is_restrained()
			):
				return
			GameManager.log_gameplay(
				"[Minion Defense] %s executed attack on %s.",
				[name, threat.name]
			)
			attack_direction = global_position.direction_to(
				threat.global_position
			)
			is_attacking = true
			attack_animation_timer = 0.0
			queue_redraw()

			var previous_health := -1
			if _has_property(threat, "health"):
				previous_health = int(threat.get("health"))
			if threat.has_method("take_damage"):
				threat.take_damage(capture_attack_damage)
			if (
				previous_health > 0
				and is_instance_valid(threat)
				and _has_property(threat, "health")
			):
				var current_health := int(threat.get("health"))
				if current_health < previous_health:
					GameManager.log_gameplay(
						"[Minion Defense] %s attacked %s for %d; HP %d."
						,
						[
							name,
							threat.name,
							previous_health - current_health,
							current_health,
						]
					)
		return

	_defend_slot_refresh_timer = 0.0
	var target_position: Vector2 = (
		defend_position + formation_offset
	)

	move_toward_position(target_position, 8.0)


func _find_urgent_defend_target() -> Node2D:
	var nearest: Node2D = null
	var nearest_priority: int = 2
	var nearest_distance: float = DEFEND_ALERT_RADIUS

	for group_name in ENEMY_GROUPS:
		for node in get_tree().get_nodes_in_group(group_name):
			if (
				not is_instance_valid(node)
				or not node is Node2D
				or node.get("defeated") == true
				or not node.has_method("take_damage")
			):
				continue

			var candidate := node as Node2D
			var distance := player.global_position.distance_to(
				candidate.global_position
			)
			if distance > DEFEND_ALERT_RADIUS:
				continue

			var priority := 0 if _is_threatening_owner(candidate) else 1
			if (
				priority < nearest_priority
				or (priority == nearest_priority and distance < nearest_distance)
			):
				nearest = candidate
				nearest_priority = priority
				nearest_distance = distance

	return nearest


func _is_threatening_owner(candidate: Node2D) -> bool:
	if candidate.get("target") == player:
		return true
	var distance := player.global_position.distance_to(candidate.global_position)
	if (
		candidate.is_in_group("b_cells")
		and candidate.get("player") == player
		and player.visible
	):
		var active_range := minf(
			float(candidate.get("detection_range")),
			float(candidate.get("attack_range"))
		)
		if distance <= active_range:
			return true
	if (
		candidate.is_in_group("dendritic_cells")
		and candidate.get("alert_active") == true
	):
		return true
	if (
		candidate.is_in_group("nkt_cells")
		and candidate.get("player") == player
		and distance <= float(candidate.get("body_radius")) + 22.0
	):
		return true
	return false


func _is_valid_defend_target(candidate: Node2D) -> bool:
	return (
		is_instance_valid(candidate)
		and (
			candidate.is_in_group("immune_cells")
			or candidate.is_in_group("nkt_cells")
		)
		and candidate.get("defeated") != true
		and candidate.has_method("take_damage")
		and player.global_position.distance_squared_to(candidate.global_position)
			<= DEFEND_ALERT_RADIUS * DEFEND_ALERT_RADIUS
	)


func _has_property(object: Object, property_name: String) -> bool:
	for property in object.get_property_list():
		if String(property.get("name", "")) == property_name:
			return true
	return false


func move_toward_position(
	target_position: Vector2,
	stop_distance: float
) -> void:
	target_position = _clamp_to_playable_bounds(target_position)
	if (
		_navigation_target_refresh_timer <= 0.0
		or _resolved_navigation_target.distance_to(target_position) > 48.0
	):
		_navigation_target = target_position
		_resolved_navigation_target = find_clear_position(
			target_position,
			minion_radius * 5.0,
			minion_radius * 1.5
		)
		_navigation_target_refresh_timer = NAVIGATION_TARGET_REFRESH_INTERVAL
	else:
		_navigation_target = target_position

	var distance_to_target: float = global_position.distance_to(
		_resolved_navigation_target
	)

	if distance_to_target > stop_distance:
		var direction: Vector2 = (
			_navigation_avoidance_direction
			if _navigation_avoidance_timer > 0.0
				and _navigation_avoidance_direction.length_squared() > 0.001
			else global_position.direction_to(_resolved_navigation_target)
		)
		velocity = direction * follow_speed
	else:
		velocity = Vector2.ZERO


func find_clear_position(
	preferred_position: Vector2,
	max_search_distance: float = 60.0,
	search_step: float = 15.0
) -> Vector2:
	preferred_position = _clamp_to_playable_bounds(preferred_position)
	if _is_position_clear(preferred_position):
		return preferred_position

	var step_count := maxi(
		ceili(max_search_distance / maxf(search_step, 1.0)),
		1
	)
	for step_index in range(1, step_count + 1):
		var distance := float(step_index) * search_step
		for direction in NAVIGATION_SEARCH_DIRECTIONS:
			var candidate := preferred_position + direction * distance
			if _is_position_clear(candidate):
				return candidate
	return preferred_position


func _clamp_to_playable_bounds(position_to_check: Vector2) -> Vector2:
	var current_scene := get_tree().current_scene
	if (
		not is_instance_valid(current_scene)
		or not current_scene.has_method("minimap_bounds")
	):
		return position_to_check
	var bounds_value: Variant = current_scene.call("minimap_bounds")
	if not bounds_value is Rect2:
		return position_to_check
	var bounds: Rect2 = bounds_value
	var margin := Vector2.ONE * minion_radius
	if (
		bounds.size.x <= margin.x * 2.0
		or bounds.size.y <= margin.y * 2.0
	):
		return position_to_check
	var safe_bounds := Rect2(
		bounds.position + margin,
		bounds.size - margin * 2.0
	)
	return position_to_check.clamp(
		safe_bounds.position,
		safe_bounds.position + safe_bounds.size
	)


func _is_position_clear(candidate: Vector2) -> bool:
	var world := get_world_2d()
	if world == null or not is_inside_tree():
		return true
	var collision_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if collision_shape == null or collision_shape.shape == null:
		return true
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = collision_shape.shape
	query.transform = Transform2D(0.0, candidate)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.margin = 0.0
	return world.direct_space_state.intersect_shape(query, 4).is_empty()


func _update_navigation_recovery(delta: float, movement_start: Vector2) -> void:
	if velocity.length_squared() < 1.0:
		_navigation_stuck_timer = 0.0
		return

	var before_distance := movement_start.distance_to(
		_resolved_navigation_target
	)
	var after_distance := global_position.distance_to(
		_resolved_navigation_target
	)
	var progress := before_distance - after_distance
	if progress >= maxf(velocity.length() * delta * 0.05, 0.35):
		_navigation_stuck_timer = 0.0
		return

	_navigation_stuck_timer += delta
	if _navigation_stuck_timer < NAVIGATION_STUCK_THRESHOLD:
		return
	_navigation_stuck_timer = 0.0

	var toward_target := global_position.direction_to(
		_resolved_navigation_target
	)
	for side in [1.0, -1.0]:
		var candidate_direction := toward_target.rotated(
			PI / 3.0 * side * _navigation_avoidance_side
		)
		if not test_move(
			global_transform,
			candidate_direction * follow_speed * NAVIGATION_AVOIDANCE_DURATION
		):
			_navigation_avoidance_direction = candidate_direction
			_navigation_avoidance_timer = NAVIGATION_AVOIDANCE_DURATION
			_navigation_avoidance_side *= -1.0
			return
	_navigation_avoidance_direction = -toward_target
	_navigation_avoidance_timer = NAVIGATION_AVOIDANCE_DURATION


func take_damage(amount: int) -> void:
	if (
		MultiplayerSession.is_session_active
		and not MultiplayerSession.is_host
	):
		return
	if dying or being_engulfed or dissolved or amount <= 0:
		return

	health = max(health - amount, 0)
	GameManager.log_gameplay(
		"Minion health: %d / %d",
		[health, max_health]
	)

	if health <= 0:
		start_death_animation()


func start_death_animation() -> void:
	if dying or being_engulfed or dissolved:
		return

	var previous_target := capture_target
	dying = true
	velocity = Vector2.ZERO
	is_attacking = false
	attack_animation_timer = 0.0

	remove_from_group("minions")
	_update_restraint_for_target(previous_target)
	collision_layer = 0
	collision_mask = 0

	fragment_angles.clear()
	fragment_distances.clear()

	for i in range(7):
		fragment_angles.append(randf_range(0.0, TAU))
		fragment_distances.append(randf_range(12.0, 30.0))

	death_timer = 0.0
	GameManager.log_gameplay("Viral minion popped and eliminated!")
	queue_redraw()


## Removed instantly when the NKT cell destroys the host cell that spawned it.
## Guards against duplicate cleanup and against continuing to act for a frame.
func dissolve() -> void:
	if dissolved:
		return

	var previous_target := capture_target
	dissolved = true
	dying = false
	being_engulfed = false
	velocity = Vector2.ZERO
	is_attacking = false
	attack_animation_timer = 0.0

	remove_from_group("minions")
	_update_restraint_for_target(previous_target)
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)

	queue_free()


func start_engulf_animation(immune_cell: Node2D) -> void:
	if dying or being_engulfed or dissolved:
		return

	if not is_instance_valid(immune_cell):
		start_death_animation()
		return

	var previous_target := capture_target
	being_engulfed = true
	engulf_target = immune_cell
	engulf_timer = 0.0
	velocity = Vector2.ZERO
	is_attacking = false
	attack_animation_timer = 0.0

	remove_from_group("minions")
	_update_restraint_for_target(previous_target)
	collision_layer = 0
	collision_mask = 0

	GameManager.log_gameplay("Neutrophil is engulfing a viral minion!")
	queue_redraw()


func update_engulf_animation(delta: float) -> void:
	engulf_timer += delta

	if not is_instance_valid(engulf_target):
		queue_free()
		return

	var progress: float = clampf(
		engulf_timer / engulf_animation_duration,
		0.0,
		1.0
	)

	global_position = global_position.lerp(
		engulf_target.global_position,
		minf(delta * 7.0, 1.0)
	)

	queue_redraw()

	if progress >= 1.0:
		GameManager.log_gameplay("Viral minion engulfed!")
		queue_free()


func _draw() -> void:
	if being_engulfed:
		var progress: float = clampf(
			engulf_timer / engulf_animation_duration,
			0.0,
			1.0
		)

		var remaining_scale: float = 1.0 - progress
		var body_size: float = minion_radius * remaining_scale

		if body_size > 0.1:
			draw_circle(Vector2.ZERO, body_size, minion_color)
			draw_circle(
				Vector2(2, 1) * remaining_scale,
				body_size * 0.35,
				Color("#8c1025")
			)

		return

	if dying:
		var progress: float = clampf(
			death_timer / death_animation_duration,
			0.0,
			1.0
		)

		var remaining_scale: float = 1.0 - progress

		for i in range(fragment_angles.size()):
			var angle: float = fragment_angles[i]
			var distance: float = fragment_distances[i] * progress

			var fragment_position := Vector2(
				cos(angle), sin(angle)
			) * distance

			var fragment_size: float = 3.0 * remaining_scale

			var points := PackedVector2Array([
				fragment_position + Vector2(-fragment_size, -fragment_size),
				fragment_position + Vector2(fragment_size, 0.0),
				fragment_position + Vector2(0.0, fragment_size)
			])

			draw_colored_polygon(points, minion_color)

		return

	draw_circle(Vector2.ZERO, minion_radius, minion_color)
	draw_circle(
		Vector2(2, 1),
		minion_radius * 0.35,
		Color("#8c1025")
	)

	for i in range(4):
		var angle := TAU * float(i) / 4.0
		var direction := Vector2(cos(angle), sin(angle))

		var points := PackedVector2Array([
			direction * (minion_radius * 0.7)
				+ direction.rotated(PI / 2.0) * 3.0,
			direction * (minion_radius * 1.4),
			direction * (minion_radius * 0.7)
				- direction.rotated(PI / 2.0) * 3.0
		])

		draw_colored_polygon(points, minion_color)

	if is_attacking:
		var progress: float = clampf(
			attack_animation_timer / attack_animation_duration,
			0.0,
			1.0
		)

		var lunge: float = (
			sin(progress * PI) * attack_lunge_distance
		)

		var attack_tip: Vector2 = attack_direction * (
			minion_radius + lunge + 8.0
		)

		draw_line(
			Vector2.ZERO,
			attack_tip,
			Color("#ffd166"),
			4.0,
			true
		)

		draw_circle(
			attack_tip,
			3.0,
			Color("#fff1b8")
		)
