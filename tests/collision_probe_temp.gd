extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var session := root.get_node_or_null("MultiplayerSession")

    if is_instance_valid(session):
        session.set("is_session_active", false)

    var world := Node2D.new()
    world.name = "CollisionProbe"
    root.add_child(world)
    current_scene = world

    var player_scene := load("res://scenes/player.tscn") as PackedScene
    var cell_scene := load("res://scenes/cell.tscn") as PackedScene

    var virus := player_scene.instantiate() as CharacterBody2D
    virus.position = Vector2(200, 0)
    world.add_child(virus)
    virus.set_physics_process(false)

    var cell := cell_scene.instantiate() as Node2D
    cell.position = Vector2.ZERO
    world.add_child(cell)

    var area := cell.get_node("InteractionArea") as Area2D
    var virus_shape := virus.get_node("CollisionShape2D") as CollisionShape2D
    var area_shape := area.get_node("CollisionShape2D") as CollisionShape2D

    area.body_entered.connect(
        func(body: Node2D):
            print("BODY_ENTERED=", body.name)
    )

    area.body_exited.connect(
        func(body: Node2D):
            print("BODY_EXITED=", body.name)
    )

    print("VIRUS_LAYER=", virus.collision_layer)
    print("VIRUS_MASK=", virus.collision_mask)
    print("VIRUS_GROUP=", virus.is_in_group("virus_players"))
    print("VIRUS_SHAPE_DISABLED=", virus_shape.disabled)
    print("AREA_LAYER=", area.collision_layer)
    print("AREA_MASK=", area.collision_mask)
    print("AREA_MONITORING=", area.monitoring)
    print("AREA_SHAPE_DISABLED=", area_shape.disabled)
    print("TREE_PAUSED=", paused)

    for i in range(5):
        await physics_frame

    print("INITIAL_OVERLAPS=", area.get_overlapping_bodies().size())

    virus.global_position = Vector2(30, 0)

    for i in range(10):
        await physics_frame
        print(
            "FRAME=", i,
            " POSITION=", virus.global_position,
            " OVERLAPS=", area.get_overlapping_bodies().size(),
            " NEARBY=", cell.get("player_nearby")
        )

    var detected: bool = (
        area.get_overlapping_bodies().has(virus)
        and bool(cell.get("player_nearby"))
        and cell.get("nearby_player") == virus
    )

    print("DETECTION_PASS=", detected)
    print("CAN_ENTER=", cell.call("can_player_enter", virus))

    virus.global_position = Vector2(200, 0)

    for i in range(5):
        await physics_frame

    var exit_detected: bool = (
        not area.get_overlapping_bodies().has(virus)
        and not bool(cell.get("player_nearby"))
    )

    print("AREA_EXIT_PASS=", exit_detected)

    current_scene = null
    world.queue_free()
    await process_frame

    if detected and exit_detected:
        print("COLLISION_PROBE=PASS")
        quit(0)
    else:
        print("COLLISION_PROBE=FAIL")
        quit(1)