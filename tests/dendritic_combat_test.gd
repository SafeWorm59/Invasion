extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var session := root.get_node("MultiplayerSession")
    session.set("is_session_active", false)

    var world := Node2D.new()
    root.add_child(world)
    current_scene = world

    var dendritic_scene := load("res://scenes/dendritic_cell.tscn") as PackedScene
    var minion_scene := load("res://scenes/minion.tscn") as PackedScene
    var player_scene := load("res://scenes/player.tscn") as PackedScene

    var virus := player_scene.instantiate() as Node2D
    virus.position = Vector2(150, 0)
    world.add_child(virus)
    virus.set_physics_process(false)

    var target := dendritic_scene.instantiate() as Node2D
    target.set("player_controlled", true)
    world.add_child(target)
    target.set_physics_process(false)

    var minions: Array[Node2D] = []

    for i in range(3):
        var minion := minion_scene.instantiate() as Node2D
        var angle := TAU * float(i) / 3.0
        minion.position = Vector2.RIGHT.rotated(angle) * 48.0
        world.add_child(minion)
        minion.set_physics_process(false)
        minion.set("player", virus)
        minions.append(minion)

    await physics_frame

    var targeting_pass: bool = (
        minions[0].call("find_nearest_enemy", minions[0].global_position)
        == target
    )

    var command_target_pass: bool = (
        session.call("_find_nearest_minion_command_target", virus)
        == target
    )

    minions[0].call("set_capture_target", target)
    target.call("update_restraint")

    var insufficient_pass := not bool(target.call("is_restrained"))

    for minion in minions:
        minion.call("set_capture_target", target)

    target.call("update_restraint")

    var restraint_pass := bool(target.call("is_restrained"))
    var initial_health := int(target.get("health"))

    for minion in minions:
        minion.call("capture_behavior", 1.0)

    var final_health := int(target.get("health"))
    var damage_pass := final_health < initial_health

    print("ENEMY_TARGETING=", targeting_pass)
    print("COMMAND_TARGETING=", command_target_pass)
    print("INSUFFICIENT_MINIONS=", insufficient_pass)
    print("THREE_MINION_RESTRAINT=", restraint_pass)
    print("INITIAL_HEALTH=", initial_health)
    print("FINAL_HEALTH=", final_health)
    print("DAMAGE_APPLIED=", damage_pass)

    var passed := (
        targeting_pass
        and command_target_pass
        and insufficient_pass
        and restraint_pass
        and damage_pass
    )

    print("DENDRITIC_COMBAT_TEST=", "PASS" if passed else "FAIL")

    current_scene = null
    world.queue_free()
    await process_frame
    quit(0 if passed else 1)
