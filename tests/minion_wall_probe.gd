extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var session := root.get_node_or_null("MultiplayerSession")
    if is_instance_valid(session):
        session.set("is_session_active", false)

    var world := Node2D.new()
    root.add_child(world)
    current_scene = world

    var wall := StaticBody2D.new()
    wall.collision_layer = 1
    wall.position = Vector2(100, 0)

    var wall_shape := CollisionShape2D.new()
    var rectangle := RectangleShape2D.new()
    rectangle.size = Vector2(16, 400)
    wall_shape.shape = rectangle
    wall.add_child(wall_shape)
    world.add_child(wall)

    var scene := load("res://scenes/minion.tscn") as PackedScene
    var minion := scene.instantiate() as CharacterBody2D
    minion.position = Vector2.ZERO
    world.add_child(minion)
    minion.set_physics_process(false)

    for i in range(5):
        await physics_frame

    print("MINION_LAYER=", minion.collision_layer)
    print("MINION_MASK=", minion.collision_mask)
    print("WALL_LAYER=", wall.collision_layer)
    print("START_POSITION=", minion.global_position)

    for i in range(120):
        await physics_frame
        minion.velocity = Vector2(200, 0)
        minion.move_and_slide()

    print("FINAL_POSITION=", minion.global_position)

    var passed := minion.global_position.x < 92.0

    if passed:
        print("MINION_WALL_COLLISION=PASS")
    else:
        print("MINION_WALL_COLLISION=FAIL")

    current_scene = null
    world.queue_free()
    await process_frame
    quit(0 if passed else 1)
