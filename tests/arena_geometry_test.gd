extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena_script = load("res://scenes/multiplayer_arena.gd")
	var arena := arena_script.new() as Node2D

	arena.set("_arena_outline", PackedVector2Array([
		Vector2(0, 0),
		Vector2(300, 0),
		Vector2(300, 100),
		Vector2(100, 100),
		Vector2(100, 300),
		Vector2(0, 300)
	]))

	var inside: bool = arena.call(
		"is_valid_arena_position", Vector2(50, 250)
	)
	var outside: bool = not arena.call(
		"is_valid_arena_position", Vector2(200, 200)
	)
	var valid_motion: bool = arena.call(
		"is_valid_arena_motion",
		Vector2(50, 250), Vector2(50, 50)
	)
	var blocked_motion: bool = not arena.call(
		"is_valid_arena_motion",
		Vector2(50, 250), Vector2(250, 50)
	)
	var stationary: bool = arena.call(
		"is_valid_arena_motion",
		Vector2(50, 50), Vector2(50, 50)
	)

	print("INSIDE_POSITION=", inside)
	print("OUTSIDE_POSITION_REJECTED=", outside)
	print("VALID_MOTION=", valid_motion)
	print("WALL_CROSSING_REJECTED=", blocked_motion)
	print("STATIONARY_POSITION_VALID=", stationary)

	var passed := (
		inside and outside and valid_motion
		and blocked_motion and stationary
	)

	arena.free()

	if passed:
		print("ARENA_GEOMETRY_TEST=PASS")
		quit(0)
	else:
		print("ARENA_GEOMETRY_TEST=FAIL")
		quit(1)