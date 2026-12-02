extends SceneTree

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var music_manager := get_root().get_node_or_null("MusicManager")
	var game_manager := get_root().get_node_or_null("GameManager")
	var multiplayer_session := get_root().get_node_or_null("MultiplayerSession")
	_expect(is_instance_valid(music_manager), "MusicManager autoload was not found.")
	_expect(is_instance_valid(game_manager), "GameManager autoload was not found.")
	_expect(
		is_instance_valid(multiplayer_session),
		"MultiplayerSession autoload was not found."
	)
	if not is_instance_valid(music_manager):
		_finish()
		return
	if not is_instance_valid(game_manager):
		_finish()
		return
	if not is_instance_valid(multiplayer_session):
		_finish()
		return

	var player := music_manager.get_node_or_null("GameplayMusic") as AudioStreamPlayer
	_expect(is_instance_valid(player), "Expected exactly one managed gameplay music player.")
	if not is_instance_valid(player):
		_finish()
		return
	var player_count := 0
	for child in music_manager.get_children():
		if child is AudioStreamPlayer:
			player_count += 1
	_expect(player_count == 1, "MusicManager created duplicate music players.")
	_expect(
		player.stream is AudioStreamOggVorbis,
		"Gameplay music did not load as an Ogg Vorbis stream."
	)
	if player.stream is AudioStreamOggVorbis:
		_expect(
			(player.stream as AudioStreamOggVorbis).loop,
			"Gameplay music stream is not configured to loop."
		)
	_expect(player.bus == "Music", "Gameplay music is not routed through the Music bus.")
	_expect(
		is_zero_approx(player.volume_db),
		"Music player has user-volume attenuation duplicated outside its bus."
	)

	var level_paths := [
		"res://scenes/nasal_passage.tscn",
		"res://scenes/pharynx.tscn",
		"res://scenes/level3.tscn",
		"res://scenes/level4.tscn",
		"res://scenes/level5.tscn",
	]
	for scene_path in level_paths:
		_expect(
			music_manager.call("_is_singleplayer_level_scene", scene_path),
			"Music scene filter omitted %s." % scene_path
		)
	_expect(
		not music_manager.call(
			"_is_singleplayer_level_scene",
			"res://scenes/main_menu.tscn"
		),
		"Main menu was classified as a gameplay music scene."
	)

	var music_bus := AudioServer.get_bus_index("Music")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	var master_bus := AudioServer.get_bus_index("Master")
	_expect(
		music_bus >= 0 and sfx_bus >= 0 and master_bus >= 0,
		"Master, Music, and SFX buses must all exist."
	)
	if music_bus >= 0 and sfx_bus >= 0 and master_bus >= 0:
		_expect(
			AudioServer.get_bus_send(music_bus) == "Master"
			and AudioServer.get_bus_send(sfx_bus) == "Master",
			"Music and SFX buses are not independently routed through Master."
		)
		var saved_music := float(game_manager.get("music_volume"))
		var saved_sfx := float(game_manager.get("sfx_volume"))
		var saved_master := float(game_manager.get("master_volume"))
		game_manager.call("set_music_volume", 0.23)
		var music_after_change := AudioServer.get_bus_volume_db(music_bus)
		var sfx_after_music_change := AudioServer.get_bus_volume_db(sfx_bus)
		_expect(
			is_equal_approx(music_after_change, linear_to_db(0.23)),
			"Music setting did not apply to the Music bus."
		)
		_expect(
			is_equal_approx(
				sfx_after_music_change,
				linear_to_db(saved_sfx)
			),
			"Changing music volume also changed SFX volume."
		)
		game_manager.call("set_sfx_volume", 0.62)
		_expect(
			is_equal_approx(AudioServer.get_bus_volume_db(music_bus), music_after_change),
			"Changing SFX volume also changed music volume."
		)
		var sfx_after_change := AudioServer.get_bus_volume_db(sfx_bus)
		game_manager.call("set_master_volume", 0.33)
		_expect(
			is_equal_approx(
				AudioServer.get_bus_volume_db(master_bus),
				linear_to_db(0.33)
			),
			"Master volume did not apply to the Master bus."
		)
		_expect(
			is_equal_approx(AudioServer.get_bus_volume_db(music_bus), music_after_change)
			and is_equal_approx(AudioServer.get_bus_volume_db(sfx_bus), sfx_after_change),
			"Changing master volume also changed Music or SFX bus levels."
		)
		game_manager.call("set_music_volume", 0.0)
		_expect(
			AudioServer.is_bus_mute(music_bus),
			"Muting music did not mute the Music bus."
		)
		_expect(
			not AudioServer.is_bus_mute(sfx_bus),
			"Muting music also muted sound effects."
		)
		game_manager.call("set_sfx_volume", 0.0)
		_expect(
			AudioServer.is_bus_mute(sfx_bus),
			"Muting SFX did not mute the SFX bus."
		)
		_expect(
			AudioServer.is_bus_mute(music_bus),
			"Changing SFX volume unexpectedly changed the music mute state."
		)
		game_manager.call("set_music_volume", saved_music)
		game_manager.call("set_sfx_volume", saved_sfx)
		game_manager.call("set_master_volume", saved_master)

	var menu_scene := Node.new()
	get_root().add_child(menu_scene)
	current_scene = menu_scene
	music_manager.call("_on_scene_changed")
	_expect(not player.playing, "Gameplay music played outside a gameplay scene.")

	var arena_scene := Node.new()
	arena_scene.add_to_group("multiplayer_arena")
	get_root().add_child(arena_scene)
	current_scene = arena_scene
	music_manager.call("_on_scene_changed")
	_expect(player.playing, "Gameplay music did not start in the multiplayer arena.")
	await create_timer(0.2).timeout
	var playback_position := player.get_playback_position()
	music_manager.call("_on_scene_changed")
	await create_timer(0.2).timeout
	_expect(
		player.get_playback_position() > playback_position,
		"Resynchronizing the same gameplay scene restarted or stopped the music."
	)

	paused = true
	await create_timer(0.2).timeout
	_expect(player.stream_paused, "Gameplay music did not pause with the multiplayer match.")
	paused = false
	await create_timer(0.2).timeout
	_expect(not player.stream_paused, "Gameplay music did not resume after unpausing.")

	multiplayer_session.set("is_session_active", true)
	multiplayer_session.set("_match_result", "")
	multiplayer_session.set("_global_paused", false)
	paused = true
	await create_timer(0.2).timeout
	_expect(
		not player.stream_paused,
		"Multiplayer readiness pause incorrectly stopped local background music."
	)
	multiplayer_session.set("_global_paused", true)
	await create_timer(0.2).timeout
	_expect(player.stream_paused, "Multiplayer global pause did not pause local music.")
	multiplayer_session.set("_global_paused", false)
	await create_timer(0.2).timeout
	_expect(not player.stream_paused, "Music did not resume after multiplayer unpause.")
	multiplayer_session.set("_match_result", "virus")
	await create_timer(0.2).timeout
	_expect(player.stream_paused, "Music did not pause when the multiplayer match ended.")
	multiplayer_session.set("_match_result", "")
	multiplayer_session.set("is_session_active", false)
	paused = false
	await create_timer(0.2).timeout
	_expect(not player.stream_paused, "Music did not resume after multiplayer state cleared.")

	player.stream_paused = true
	current_scene = menu_scene
	music_manager.call("_on_scene_changed")
	_expect(
		not player.playing and not player.stream_paused,
		"Leaving paused gameplay did not stop and release the music playback."
	)
	current_scene = arena_scene
	music_manager.call("_on_scene_changed")
	player.stream_paused = true
	music_manager.call("_release_audio_resources")
	_expect(
		not player.playing and not player.stream_paused and player.stream == null,
		"Releasing a paused gameplay stream did not stop and detach its playback."
	)
	current_scene = null
	arena_scene.queue_free()
	menu_scene.queue_free()
	await process_frame
	await create_timer(0.2).timeout
	_finish()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("MUSIC_MANAGER_TESTS=PASS")
		quit(0)
	else:
		print("MUSIC_MANAGER_TESTS=FAIL (%d failures)" % _failures.size())
		quit(1)
