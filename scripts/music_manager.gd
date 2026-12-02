extends Node

const MUSIC_PATH := "res://assets/audio/music/gameplay.ogg"
const PAUSE_POLL_INTERVAL := 0.1

var _player: AudioStreamPlayer
var _pause_timer: Timer
var _gameplay_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_music_bus()

	_player = AudioStreamPlayer.new()
	_player.name = "GameplayMusic"
	_player.bus = "Music"
	add_child(_player)

	if not ResourceLoader.exists(MUSIC_PATH):
		push_error("MusicManager: required gameplay music is missing at %s." % MUSIC_PATH)
		return

	var loaded_stream: Resource = load(MUSIC_PATH)
	if not loaded_stream is AudioStreamOggVorbis:
		push_error("MusicManager: expected an Ogg Vorbis stream at %s." % MUSIC_PATH)
		return
	var music_stream := loaded_stream as AudioStreamOggVorbis
	music_stream.loop = true
	_player.stream = music_stream
	_player.volume_db = 0.0

	get_tree().scene_changed.connect(_on_scene_changed)
	_pause_timer = Timer.new()
	_pause_timer.name = "MusicPauseStatePoll"
	_pause_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_timer.wait_time = PAUSE_POLL_INTERVAL
	_pause_timer.timeout.connect(_refresh_playback_pause)
	add_child(_pause_timer)
	_pause_timer.start()
	call_deferred("_on_scene_changed")


func _exit_tree() -> void:
	_release_audio_resources()


func _release_audio_resources() -> void:
	if is_instance_valid(_pause_timer):
		_pause_timer.stop()
	if is_instance_valid(_player):
		_player.stream_paused = false
		_player.stop()
		_player.stream = null
	_gameplay_active = false


func ensure_music_bus() -> void:
	var bus_index := AudioServer.get_bus_index("Music")
	if bus_index != -1:
		return
	bus_index = AudioServer.bus_count
	AudioServer.add_bus(bus_index)
	AudioServer.set_bus_name(bus_index, "Music")
	AudioServer.set_bus_send(bus_index, "Master")


func set_volume(volume: float) -> void:
	var bus_index := AudioServer.get_bus_index("Music")
	if bus_index == -1:
		push_error("MusicManager: Music audio bus is unavailable.")
		return
	var clamped_volume := clampf(volume, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_index, clamped_volume <= 0.001)
	AudioServer.set_bus_volume_db(
		bus_index,
		linear_to_db(clamped_volume) if clamped_volume > 0.001 else -80.0
	)


func _on_scene_changed() -> void:
	if not is_instance_valid(_player) or _player.stream == null:
		return
	var current_scene := get_tree().current_scene
	if _is_gameplay_scene(current_scene) or _is_menu_scene(current_scene):
		if not _gameplay_active:
			_player.play()
			_gameplay_active = true
		_refresh_playback_pause()
		return
	_player.stream_paused = false
	if _gameplay_active:
		_player.stop()
		_gameplay_active = false


func _is_menu_scene(scene: Node) -> bool:
	if not is_instance_valid(scene):
		return false
	return String(scene.scene_file_path) in [
		"res://scenes/main_menu.tscn",
		"res://scenes/level_selection.tscn",
		"res://scenes/multiplayer_menu.tscn",
	]


func _is_gameplay_scene(scene: Node) -> bool:
	if not is_instance_valid(scene):
		return false
	if scene.is_in_group("multiplayer_arena"):
		return true
	return _is_singleplayer_level_scene(String(scene.scene_file_path))


func _is_singleplayer_level_scene(scene_path: String) -> bool:
	for level in GameManager.get_levels():
		if scene_path == String(level.get("scene_path", "")):
			return true
	return false


func _refresh_playback_pause() -> void:
	if not is_instance_valid(_player) or not _gameplay_active:
		return
	var should_pause := get_tree().paused
	if MultiplayerSession.is_session_active:
		should_pause = (
			MultiplayerSession.is_global_paused()
			or MultiplayerSession.is_match_finished()
		)
	if _player.stream_paused != should_pause:
		_player.stream_paused = should_pause
