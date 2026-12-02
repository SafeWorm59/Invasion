extends SceneTree

class CombatTarget extends Node2D:
	var health: int = 100
	var defeated: bool = false

	func take_damage(amount: int) -> void:
		health = maxi(health - amount, 0)
		defeated = health == 0


var _failures: PackedStringArray = PackedStringArray()
var _test_scene: Node2D
var _minion_scene: PackedScene
var _session: Node
var _formation_owner: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_session = get_root().get_node_or_null("MultiplayerSession")
	if not is_instance_valid(_session):
		push_error("Enemy collective combat test requires MultiplayerSession.")
		quit(1)
		return
	_session.set("is_session_active", false)
	_minion_scene = load("res://scenes/minion.tscn") as PackedScene
	_test_scene = Node2D.new()
	_test_scene.name = "EnemyCollectiveCombatTest"
	get_root().add_child(_test_scene)
	current_scene = _test_scene
	_formation_owner = Node2D.new()
	_formation_owner.global_position = Vector2(700.0, -180.0)
	_formation_owner.add_to_group("virus_players")
	_test_scene.add_child(_formation_owner)
	var cases := [
		{"path": "res://scenes/neutrophil.tscn", "required": 3, "name": "Neutrophil"},
		{"path": "res://scenes/macrophage.tscn", "required": 5, "name": "Macrophage"},
		{"path": "res://scenes/dendritic_cell.tscn", "required": 3, "name": "Dendritic Cell"},
		{"path": "res://scenes/b_cell.tscn", "required": 4, "name": "B Cell"},
		{"path": "res://scenes/nkt_cell.tscn", "required": 4, "name": "Natural Killer T Cell"},
	]
	for test_case in cases:
		await _test_enemy_threshold(test_case)
	await _test_macrophage_capture_formation()
	_test_attack_target_lock()

	for failure in _failures:
		push_error(failure)
	current_scene = null
	_test_scene.queue_free()
	await process_frame
	if _failures.is_empty():
		print("ENEMY_COLLECTIVE_COMBAT_TESTS=PASS")
		quit(0)
	else:
		print("ENEMY_COLLECTIVE_COMBAT_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)


func _test_enemy_threshold(test_case: Dictionary) -> void:
	var enemy_scene := load(String(test_case["path"])) as PackedScene
	if enemy_scene == null or _minion_scene == null:
		_failures.append("Could not load enemy/minion scenes for %s." % test_case["name"])
		return
	var enemy := enemy_scene.instantiate() as Node2D
	enemy.name = String(test_case["name"]).replace(" ", "")
	enemy.position = Vector2.ZERO
	_test_scene.add_child(enemy)
	await process_frame

	var required := int(test_case["required"])
	_expect(
		int(enemy.get("required_minions")) == required,
		"%s has an incorrect collective combat threshold." % test_case["name"]
	)
	var minions: Array[Node2D] = []
	for index in range(required - 1):
		var minion := _create_capture_minion(enemy, Vector2(12.0 + index * 6.0, 0.0))
		minions.append(minion)
	enemy.call("update_restraint")
	_expect(
		not bool(enemy.call("is_restrained")),
		"%s was restrained below its required minion threshold." % test_case["name"]
	)

	var health_before := int(enemy.get("health"))
	minions[0].call("capture_behavior", 1.0)
	_expect(
		int(enemy.get("health")) == health_before,
		"CAPTURE damaged %s before the collective threshold." % test_case["name"]
	)

	var final_minion := _create_capture_minion(
		enemy, Vector2(12.0 + (required - 1) * 6.0, 0.0)
	)
	minions.append(final_minion)
	enemy.call("update_restraint")
	_expect(
		bool(enemy.call("is_restrained")),
		"%s did not become restrained at its required minion threshold." % test_case["name"]
	)
	var extra_minion := _create_capture_minion(
		enemy, Vector2(12.0 + (required) * 6.0, 0.0)
	)
	minions.append(extra_minion)
	enemy.call("update_restraint")
	_expect(
		bool(enemy.call("is_restrained")),
		"%s did not remain restrained above its required threshold." % test_case["name"]
	)
	if enemy.get("attack_active") != null:
		enemy.set("attack_active", true)
		enemy.set("attack_timer", 0.1)
		enemy.call("update_restraint")
		enemy.call("_physics_process", 0.016)
		_expect(
			bool(enemy.call("is_restrained")),
			"%s lost restraint while threshold plus one was present." % test_case["name"]
		)
	minions[0].call("capture_behavior", 1.0)
	var health_after_attack := int(enemy.get("health"))
	_expect(
		health_after_attack == health_before - int(minions[0].get("capture_attack_damage")),
		"CAPTURE did not apply actual damage to restrained %s." % test_case["name"]
	)

	final_minion.call("set_command", 0)
	extra_minion.call("set_command", 0)
	enemy.call("update_restraint")
	_expect(
		not bool(enemy.call("is_restrained")),
		"%s remained restrained after its squad fell below threshold." % test_case["name"]
	)
	minions[0].call("capture_behavior", 1.0)
	_expect(
		int(enemy.get("health")) == health_after_attack,
		"CAPTURE continued damaging %s after restraint ended." % test_case["name"]
	)

	for minion in minions:
		minion.queue_free()
	enemy.queue_free()
	await process_frame


func _test_macrophage_capture_formation() -> void:
	var enemy_scene := load("res://scenes/macrophage.tscn") as PackedScene
	if enemy_scene == null or _minion_scene == null:
		_failures.append("Could not load scenes for Macrophage formation test.")
		return
	var enemy := enemy_scene.instantiate() as Node2D
	enemy.name = "FormationMacrophage"
	enemy.global_position = Vector2(700.0, 0.0)
	_test_scene.add_child(enemy)
	enemy.set_physics_process(false)
	var minions: Array[Node2D] = []
	for index in range(5):
		var angle := TAU * float(index) / 5.0
		var minion := _minion_scene.instantiate() as Node2D
		_test_scene.add_child(minion)
		minion.set("player", _formation_owner)
		minion.global_position = enemy.global_position + Vector2(cos(angle), sin(angle)) * 150.0
		minion.call("set_capture_target", enemy)
		minions.append(minion)
	for _frame in range(180):
		await physics_frame
		enemy.call("update_restraint")
	var formation_state := PackedStringArray()
	for minion in minions:
		formation_state.append(
			"pos=%s slot=%s distance=%.1f owner_valid=%s"
			% [
				minion.global_position,
				minion.call("get_capture_slot_position"),
				minion.global_position.distance_to(enemy.global_position),
				is_instance_valid(minion.get("player")),
			]
		)
	_expect(
		bool(enemy.call("is_restrained"))
			and int(enemy.get("required_minions")) == 5,
		"Five moving CAPTURE minions did not collectively restrain a Macrophage: %s"
			% "; ".join(formation_state)
	)
	var assigned_slot := int(minions[4].get("_capture_slot_index"))
	for _frame in range(30):
		await physics_frame
		enemy.call("update_restraint")
	_expect(
		int(minions[4].get("_capture_slot_index")) == assigned_slot,
		"Capture formation slot reassignment was not stable."
	)
	minions[4].call("take_damage", 1000)
	_expect(
		not bool(enemy.call("is_restrained")),
		"Macrophage restraint was not released immediately after a minion died."
	)
	for minion in minions:
		minion.queue_free()
	enemy.queue_free()
	await process_frame


func _test_attack_target_lock() -> void:
	var attack_test_scene := Node2D.new()
	attack_test_scene.name = "AttackTargetLockTest"
	get_root().add_child(attack_test_scene)
	for enemy_path in [
		"res://scenes/neutrophil.tscn",
		"res://scenes/macrophage.tscn",
	]:
		var enemy_scene := load(enemy_path) as PackedScene
		var enemy := enemy_scene.instantiate() as Node2D
		enemy.set_physics_process(false)
		attack_test_scene.add_child(enemy)

		var player := CombatTarget.new()
		player.add_to_group("player")
		player.add_to_group("virus_players")
		attack_test_scene.add_child(player)
		enemy.set("player", player)
		enemy.set("target", player)
		enemy.call("start_attack")

		var minion := _minion_scene.instantiate() as Node2D
		minion.set_physics_process(false)
		attack_test_scene.add_child(minion)
		enemy.set("target", minion)
		var player_health_before := int(player.get("health"))
		var minion_health_before := int(minion.get("health"))
		enemy.call("perform_attack")
		_expect(
			int(player.get("health")) < player_health_before
				and int(minion.get("health")) == minion_health_before
				and minion.get("being_engulfed") != true,
			"%s attack windup retargeted from the Virus to a newly closer minion."
				% enemy.name
		)
		enemy.queue_free()
		player.queue_free()
		minion.queue_free()
		await process_frame
	attack_test_scene.queue_free()
	await process_frame


func _create_capture_minion(target: Node2D, spawn_position: Vector2) -> Node2D:
	var minion := _minion_scene.instantiate() as Node2D
	_test_scene.add_child(minion)
	minion.global_position = target.global_position + spawn_position
	minion.call("set_capture_target", target)
	return minion


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
