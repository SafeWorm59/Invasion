extends SceneTree

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := load("res://scenes/level4.tscn") as PackedScene
	_expect(scene != null, "Level 4 scene is missing.")
	if scene == null:
		_finish()
		return

	var level := scene.instantiate() as Node2D
	root.add_child(level)
	current_scene = level
	await process_frame

	var tissue := level.get_node_or_null("Environment/Tissue") as ColorRect
	_expect(tissue != null, "Level 4 tissue renderer is missing.")
	if tissue != null:
		var tile_count := 0
		for child in tissue.get_children():
			if child is Sprite2D and (child as Sprite2D).texture != null:
				tile_count += 1
		_expect(tile_count > 0, "Level 4 did not load any retained tissue tiles.")
		_expect(tissue.material == null, "Cached Level 4 tissue still runs the procedural shader.")

	current_scene = null
	level.queue_free()
	await process_frame
	var music_manager := root.get_node_or_null("MusicManager")
	if is_instance_valid(music_manager):
		music_manager.call("_release_audio_resources")
		await create_timer(0.2, true).timeout
	await process_frame
	_finish()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("TRACHEA_TISSUE_CACHE_TEST=PASS")
		quit(0)
	else:
		print("TRACHEA_TISSUE_CACHE_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)
