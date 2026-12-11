extends SceneTree

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var session := root.get_node_or_null("MultiplayerSession")
	var game_manager := root.get_node_or_null("GameManager")
	_expect(is_instance_valid(session), "MultiplayerSession autoload is missing.")
	_expect(is_instance_valid(game_manager), "GameManager autoload is missing.")
	if not is_instance_valid(session) or not is_instance_valid(game_manager):
		_finish()
		return
	var api: MultiplayerAPI = session.get_multiplayer()

	var original_name := String(game_manager.get("player_name"))
	session.call("cancel_session")
	_expect(not session.call("can_send_session_rpc"), "Offline session must not send RPCs.")
	var first_attempt: int = session.call("join_game", "192.0.2.1")
	_expect(first_attempt == OK, "First client attempt did not start (%d)." % first_attempt)
	if first_attempt == OK:
		var peer := api.multiplayer_peer as ENetMultiplayerPeer
		_expect(peer != null, "Client attempt did not install an ENet peer.")
		_expect(not session.call("can_send_session_rpc"), "Connecting client must not send session RPCs.")
		var duplicate_attempt: int = session.call("join_game", "192.0.2.1")
		_expect(
			duplicate_attempt == ERR_ALREADY_IN_USE,
			"Overlapping join attempt should be rejected (%d)." % duplicate_attempt
		)
		session.call("set_local_display_name", "Reconnect test")
		_expect(
			String(session.call("get_display_name", session.call("get_local_peer_id")))
				== "Reconnect test",
			"Local display name should update while network publication is deferred."
		)
		session.call("cancel_session")
		_expect(not session.get("is_session_active"), "Cancel did not clear client session state.")
		_expect(
			api.multiplayer_peer is OfflineMultiplayerPeer,
			"Cancel did not replace the closed peer with an offline peer."
		)
		var retry_attempt: int = session.call("join_game", "192.0.2.1")
		_expect(retry_attempt == OK, "A new client attempt after cancel was rejected (%d)." % retry_attempt)
		session.call("cancel_session")
	game_manager.call("set_player_name", original_name)
	_finish()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("MULTIPLAYER_RPC_READINESS_TEST=PASS")
		quit(0)
	else:
		print("MULTIPLAYER_RPC_READINESS_TEST=FAIL (%d failures)" % _failures.size())
		quit(1)
