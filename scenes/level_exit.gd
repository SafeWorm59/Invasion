
extends Area2D

const ExitVisual = preload("res://scenes/biological_exit_visual.gd")

@export var player_group: String = "player"
@onready var exit_visual: ExitVisual = $ExitVisual

var completed := false
var exit_locked := true


func _ready() -> void:
	add_to_group("level_exit")
	set_meta("exit_unlocked", not exit_locked)
	body_entered.connect(_on_body_entered)


func set_exit_locked(locked: bool) -> void:
	var was_locked := exit_locked
	exit_locked = locked
	set_meta("exit_unlocked", not exit_locked)

	if was_locked and not exit_locked:
		update_exit_visual()
		play_unlock_animation()
		get_tree().call_group("minimap", "queue_redraw")
		call_deferred("_check_exit_overlap_after_unlock")
	else:
		update_exit_visual()

	if exit_locked:
		GameManager.log_gameplay("Exit is locked. Defeat all Neutrophils first.")
	else:
		GameManager.log_gameplay("Exit is now unlocked!")


func _check_exit_overlap_after_unlock() -> void:
	if exit_locked or completed or not is_inside_tree():
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	for body in get_overlapping_bodies():
		_on_body_entered(body)
		if completed:
			return
	var space := get_world_2d().direct_space_state
	var query := PhysicsPointQueryParameters2D.new()
	query.position = global_position
	query.collide_with_bodies = true
	query.collide_with_areas = false
	for hit in space.intersect_point(query, 32):
		var body := hit.get("collider") as Node
		if is_instance_valid(body) and body.is_in_group(player_group):
			_on_body_entered(body)
			if completed:
				return


func play_unlock_animation() -> void:
	# Make the mucus plug shake.
	var shake := create_tween()
	shake.tween_property(exit_visual, "rotation", 0.08, 0.08)
	shake.tween_property(exit_visual, "rotation", -0.08, 0.08)
	shake.tween_property(exit_visual, "rotation", 0.05, 0.08)
	shake.tween_property(exit_visual, "rotation", 0.0, 0.08)

	# Wait until the shaking finishes.
	await shake.finished

	# Create the mucus splash.
	create_mucus_splash()

	# Reveal the open passage.
	update_exit_visual()


func create_mucus_splash() -> void:
	for i in range(10):
		var droplet := Polygon2D.new()
		var points := PackedVector2Array()

		for j in range(12):
			var angle := j * TAU / 12
			points.append(Vector2(cos(angle), sin(angle)) * randf_range(3.0, 6.0))

		droplet.polygon = points
		droplet.color = Color(0.65, 0.85, 0.12, 1.0)
		droplet.position = exit_visual.position
		get_parent().add_child(droplet)

		var angle := randf_range(0.0, TAU)
		var distance := randf_range(25.0, 65.0)
		var destination := droplet.position + Vector2(cos(angle), sin(angle)) * distance

		var splash := create_tween()
		splash.set_parallel(true)
		splash.tween_property(droplet, "position", destination, 0.45)
		splash.tween_property(droplet, "modulate:a", 0.0, 0.45)
		splash.tween_property(droplet, "scale", Vector2.ZERO, 0.45)

		splash.chain().tween_callback(droplet.queue_free)


func _on_body_entered(body: Node2D) -> void:
	if completed or exit_locked:
		return

	if body.is_in_group(player_group):
		completed = true
		show_completion_popup()


func show_completion_popup() -> void:
	GameManager.show_level_completion_dialog(1)


func update_exit_visual() -> void:
	exit_visual.set_unlocked(not exit_locked)
