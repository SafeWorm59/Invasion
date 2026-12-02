extends SceneTree

var _failures: PackedStringArray = PackedStringArray()
var _game_manager: Node
var _multiplayer_session: Node


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    _game_manager = get_root().get_node_or_null("GameManager")
    _multiplayer_session = get_root().get_node_or_null("MultiplayerSession")
    if not is_instance_valid(_game_manager) or not is_instance_valid(_multiplayer_session):
        push_error("Batch-update test requires the GameManager and MultiplayerSession autoloads.")
        quit(1)
        return
    await _test_player_names()
    await _test_vignette()
    await _test_tutorial_positioning()
    await _test_hud_structure()
    await _test_multiplayer_guards()
    await _test_health_and_team_panel_helpers()
    await _test_music_manager()

    for failure in _failures:
        push_error(failure)
    var music_manager := get_root().get_node_or_null("MusicManager")
    if is_instance_valid(music_manager):
        music_manager.call("_release_audio_resources")
        await create_timer(0.2).timeout
    if _failures.is_empty():
        print("BATCH_UPDATE_TESTS=PASS")
        quit(0)
    else:
        print("BATCH_UPDATE_TESTS=FAIL (%d failures)" % _failures.size())
        quit(1)


func _test_player_names() -> void:
    _expect(
        _game_manager.call("validate_player_name", "  Alex  ") == "Alex",
        "Player-name trimming is invalid."
    )
    _expect(
        String(_game_manager.call("validate_player_name", "abcdefghijklmnopq")).length() == 16,
        "Player-name length limit is not 16 characters."
    )
    _expect(
        _game_manager.call("validate_player_name", "   ") == "Player",
        "Empty player names are not converted safely."
    )
    var control_chars_removed: String = String(
        _game_manager.call("validate_player_name", "A\nB")
    )
    _expect(
        control_chars_removed == "AB",
        "Unsupported control characters are not rejected or removed."
    )


func _test_vignette() -> void:
    var vignette_script := preload("res://scenes/low_health_vignette.gd") as GDScript
    var vignette := vignette_script.new() as Node
    if is_instance_valid(current_scene):
        current_scene.add_child(vignette)
    else:
        get_root().add_child(vignette)
    await process_frame

    _expect(
        is_equal_approx(vignette.call("_intensity_for_ratio", 0.31), 0.0),
        "Vignette activates above 30 percent health."
    )
    _expect(
        vignette.call("_intensity_for_ratio", 0.30) > 0.0,
        "Vignette does not activate at 30 percent health."
    )
    _expect(
        vignette.call("_intensity_for_ratio", 0.10)
            > vignette.call("_intensity_for_ratio", 0.20),
        "Vignette intensity does not increase near low health."
    )
    _expect(
        vignette.call("_intensity_for_ratio", 0.04)
            > vignette.call("_intensity_for_ratio", 0.10),
        "Vignette intensity does not reach intense 1-5 percent levels."
    )
    _expect(
        is_equal_approx(vignette.call("_intensity_for_ratio", 0.0), 0.82),
        "Vignette has an incorrect zero-health intensity."
    )
    vignette.queue_free()


func _test_tutorial_positioning() -> void:
    if change_scene_to_file("res://scenes/nasal_passage.tscn") != OK:
        _failures.append("Tutorial-position test could not load Level 1.")
        return
    await process_frame
    await process_frame

    var hud := get_first_node_in_group("hud")
    if not is_instance_valid(hud):
        _failures.append("Tutorial-position test could not find the shared HUD.")
        return
    var pause_button := hud.get_node_or_null(
        "HealthPanel/HealthLayout/HealthHeader/PauseButton"
    ) as Button
    _expect(
        is_instance_valid(pause_button),
        "Tutorial-position test cannot find the highlighted pause control."
    )
    if not is_instance_valid(pause_button):
        return

    var overlay_script := preload("res://scenes/tutorial_overlay.gd") as GDScript
    var overlay := overlay_script.new() as Control
    hud.add_child(overlay)
    await process_frame
    overlay.set("_highlight_rect", pause_button.get_global_rect().grow(8.0))
    var overlap := float(overlay.call("_panel_highlight_overlap", pause_button.get_global_rect(), 16.0))
    _expect(
        is_instance_valid(overlay) and overlap > 0.0,
        "Tutorial highlight collision helper did not detect overlap."
    )
    overlay.queue_free()


func _test_hud_structure() -> void:
    var hud := get_first_node_in_group("hud")
    if not is_instance_valid(hud):
        _failures.append("Batch HUD test could not find the shared HUD.")
        return
    _expect(
        hud.get_node_or_null("ExitButton") == null,
        "Redundant EXIT button remains in the gameplay HUD."
    )
    _expect(
        hud.get_node_or_null("HealthPanel/HealthLayout/HealthHeader/PauseButton") != null,
        "Compact pause button is missing from the health header."
    )
    _expect(
        hud.get_node_or_null("TeammateHealthPanel") != null,
        "Mutual multiplayer teammate health panel is missing."
    )


func _test_multiplayer_guards() -> void:
    _expect(
        _multiplayer_session.has_method("set_global_pause"),
        "Host global-pause API is missing."
    )
    _expect(
        _multiplayer_session.has_method("request_global_pause"),
        "Client pause-request API is missing."
    )
    _expect(
        _multiplayer_session.has_method("register_tutorial_ready"),
    "Multiplayer tutorial-readiness API is missing."
    )
    _expect(
        _multiplayer_session.has_method("report_local_player_health"),
        "Authoritative player-health reporting API is missing."
    )
    _expect(
        _multiplayer_session.has_method("get_local_peer_id"),
        "Null-safe local peer ID API is missing."
    )


func _test_health_and_team_panel_helpers() -> void:
    var hud := get_first_node_in_group("hud")
    if not is_instance_valid(hud):
        _failures.append("Health/helper test could not find the shared HUD.")
        return
    _expect(
        hud.call("_health_color", 80, 100).is_equal_approx(Color("#4CAF72")),
        "Green health color threshold is incorrect."
    )
    _expect(
        hud.call("_health_color", 50, 100).is_equal_approx(Color("#E7C44A")),
        "Yellow health color threshold is incorrect."
    )
    _expect(
        hud.call("_health_color", 20, 100).is_equal_approx(Color("#D84A58")),
        "Red health color threshold is incorrect."
    )
    _expect(
        hud.call("_health_color", 0, 100).is_equal_approx(Color("#3A3A3A")),
        "Defeated health color is incorrect."
    )


func _test_music_manager() -> void:
    var music_manager := get_root().get_node_or_null("MusicManager")
    _expect(
        is_instance_valid(music_manager),
        "Centralized MusicManager autoload is missing."
    )
    var config := ConfigFile.new()
    var expected_volume: float = 0.4
    if config.load("user://settings.cfg") == OK:
        expected_volume = float(
            config.get_value("audio", "music_volume", 0.4)
        )

    _expect(
        is_equal_approx(
            float(_game_manager.get("music_volume")),
            expected_volume
        ),
        "Music volume does not match the saved preference or default."
    )
    if is_instance_valid(music_manager):
        _expect(
            music_manager.has_method("set_volume"),
            "MusicManager volume controls are missing."
        )


func _expect(condition: bool, message: String) -> void:
    if not condition:
        _failures.append(message)
