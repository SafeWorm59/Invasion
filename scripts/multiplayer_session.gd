extends Node

signal status_changed(message: String, is_error: bool)
signal roster_changed
signal global_pause_changed(paused: bool)
signal match_finished(winning_role: String)

const PORT: int = 24567
const MAX_PLAYERS: int = 4
const CONNECTION_TIMEOUT_SECONDS: float = 15.0
const PLAYER_SPEED: float = 200.0
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const DENDRITIC_PLAYER_SCENE := preload("res://scenes/dendritic_player.tscn")
const MULTIPLAYER_ARENA_SCENE: String = "res://scenes/multiplayer_arena.tscn"
const LOBBY_SCENE: String = "res://scenes/multiplayer_lobby.tscn"
const MULTIPLAYER_MENU_SCENE: String = "res://scenes/multiplayer_menu.tscn"
const ROLE_VIRUS: String = "virus"
const ROLE_DENDRITIC: String = "dendritic"
const ARENA_SNAPSHOT_PACKET_BUDGET: int = 1000
const ARENA_SNAPSHOT_PROTOCOL_RESERVE: int = 256
const ARENA_RELIABLE_EVENT_PACKET_BUDGET: int = 1000
const MAX_ARENA_SNAPSHOT_BATCHES: int = 256
const ARENA_MOVEMENT_PACKET_BUDGET: int = 1000
const ARENA_MOVEMENT_PROTOCOL_RESERVE: int = 256
const ARENA_MOVEMENT_INTERVAL: float = 0.05
const ARENA_RECOVERY_INTERVAL: float = 5.0
const ARENA_REGISTRY_INTERVAL: float = 0.1
const ARENA_CRITICAL_STATE_INTERVAL: float = 0.1
const REMOTE_POSITION_INTERPOLATION_RATE: float = 18.0
const CRITICAL_ARENA_PROPERTIES: Array[String] = [
	"health",
	"max_health",
	"defeated",
	"eliminated",
	"infected",
	"arena_objective_complete",
	"replication_started",
	"replication_remaining",
	"warning_active",
	"bursting",
	"alert_active",
	"restrained",
	"player_assisting",
	"owner_peer_id",
	"command_mode",
	"defend_position",
	"_defend_order_active",
	"temporary_defense",
	"dying",
	"being_engulfed",
	"is_attacking",
	"attack_active",
	"engulf_active",
	"engulf_point",
	"has_taken_damage",
	"state",
	"network_scan_active",
	"network_scan_position",
	"_effect_timer",
	"_effect_target",
	"eliminate_timer",
	"_scan_phase",
	"attack_direction",
	"dissolved",
	"infected_by_peer_id",
	"visible",
]

var is_session_active: bool = false
var is_host: bool = false

var _lobby_peer_ids: Array[int] = []
var _match_started: bool = false
var _local_player: Node2D
var _network_players_root: Node2D
var _player_nodes: Dictionary = {}
var _minion_commands_by_peer: Dictionary = {}
var _remote_inputs: Dictionary = {}
var _remote_input_times: Dictionary = {}
var _remote_input_sequences: Dictionary = {}
var _client_input_sequence: int = 0
var _remote_position_targets: Dictionary = {}
var _player_position_sequences: Dictionary = {}
var _latest_player_position_sequences: Dictionary = {}
var _spawn_origin := Vector2.ZERO
var _state_send_timer: float = 0.0
var _connection_timeout_remaining: float = 0.0
var _last_connection_error: String = ""
var _display_names: Dictionary = {}
var _player_roles: Dictionary = {}
var _player_health: Dictionary = {}
var _health_versions: Dictionary = {}
var _match_ready: bool = false
var _tutorial_ready: Dictionary = {}
var _global_paused: bool = false
var _pause_requests: Dictionary = {}
var _pending_pause_request: int = 0
var _pending_pause_request_action: String = ""
var _match_result: String = ""
var _arena_snapshot_cache: Array[Dictionary] = []
var _arena_snapshot_batches: Array[Dictionary] = []
var _arena_snapshot_generation: int = 0
var _arena_snapshot_batch_cursor: int = 0
var _latest_applied_snapshot_generation: int = 0
var _latest_received_snapshot_generation: int = 0
var _arena_snapshot_staging: Dictionary = {}
var _known_arena_snapshot_paths: Dictionary = {}
var _known_arena_snapshot_ids_by_path: Dictionary = {}
var _arena_nodes_by_sync_id: Dictionary = {}
var _arena_sync_id_by_instance: Dictionary = {}
var _arena_entity_paths: Dictionary = {}
var _arena_supported_properties: Dictionary = {}
var _arena_critical_state_cache: Dictionary = {}
var _arena_entity_state_sequences: Dictionary = {}
var _arena_entity_movement_sequences: Dictionary = {}
var _arena_entity_lifecycle_sequences: Dictionary = {}
var _arena_movement_targets: Dictionary = {}
var _next_arena_sync_id: int = 1
var _arena_lifecycle_sequence: int = 0
var _arena_movement_sequence: int = 0
var _latest_arena_movement_sequence: int = 0
var _arena_registry_timer: float = 0.0
var _arena_critical_state_timer: float = 0.0
var _arena_recovery_timer: float = 0.0
var _last_movement_received_msec: int = -1
var _network_metrics_window_start_msec: int = 0
var _network_packets_in_window: int = 0
var _network_packets_out_window: int = 0
var _network_bytes_in_window: int = 0
var _network_bytes_out_window: int = 0
var _network_diagnostic_rates: Dictionary = {
	"incoming_packets_per_second": 0.0,
	"outgoing_packets_per_second": 0.0,
	"incoming_kib_per_second": 0.0,
	"outgoing_kib_per_second": 0.0,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game() -> Error:
	if is_session_active:
		return ERR_ALREADY_IN_USE

	_last_connection_error = ""
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		status_changed.emit("Could not host on port %d (error %d)." % [PORT, err], true)
		return err

	_reset_session_state()
	is_session_active = true
	is_host = true
	_lobby_peer_ids = [1]
	_display_names[1] = GameManager.validate_player_name(GameManager.player_name)
	_player_roles[1] = ROLE_VIRUS
	multiplayer.multiplayer_peer = peer
	status_changed.emit("Hosting LAN game on port %d." % PORT, false)

	err = get_tree().change_scene_to_file(LOBBY_SCENE)
	if err != OK:
		_clear_session()
		status_changed.emit("Could not open the multiplayer lobby (error %d)." % err, true)
	return err


func join_game(address: String) -> Error:
	address = address.strip_edges()
	if is_session_active:
		status_changed.emit("A multiplayer session is already active.", true)
		return ERR_ALREADY_IN_USE

	_last_connection_error = ""
	if not address.is_valid_ip_address() or not address.contains("."):
		status_changed.emit("Enter the PC host's LAN IPv4 address.", true)
		return ERR_INVALID_PARAMETER

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, PORT)
	if err != OK:
		status_changed.emit("Could not start the connection (error %d)." % err, true)
		return err

	_reset_session_state()
	is_session_active = true
	is_host = false
	_connection_timeout_remaining = CONNECTION_TIMEOUT_SECONDS
	multiplayer.multiplayer_peer = peer
	status_changed.emit("Connecting to %s:%d..." % [address, PORT], false)
	return OK


func get_local_ipv4_addresses() -> PackedStringArray:
	var addresses := PackedStringArray()
	for address in IP.get_local_addresses():
		if (
			address.is_valid_ip_address()
			and address.contains(".")
			and not address.begins_with("127.")
			and not address.begins_with("169.254.")
			and address != "0.0.0.0"
			and not addresses.has(address)
		):
			addresses.append(address)
	return addresses


func get_local_ip_address() -> String:
	var addresses := get_local_ipv4_addresses()
	return addresses[0] if not addresses.is_empty() else ""


func consume_last_connection_error() -> String:
	var message := _last_connection_error
	_last_connection_error = ""
	return message


func get_local_display_name() -> String:
	var local_peer_id := multiplayer.get_unique_id()
	return get_display_name(local_peer_id)


func get_local_peer_id() -> int:
	var peer := multiplayer.multiplayer_peer
	if peer == null:
		return 1
	return int(multiplayer.get_unique_id())


func get_local_player() -> Node2D:
	return _local_player if is_instance_valid(_local_player) else null


func get_display_name(peer_id: int) -> String:
	var saved_name := String(_display_names.get(peer_id, ""))
	if not saved_name.is_empty():
		return saved_name
	if peer_id == 1:
		return "%s" % GameManager.validate_player_name(GameManager.player_name)
	return "Player"


func get_display_names() -> Dictionary:
	return _display_names.duplicate(true)


func get_player_role(peer_id: int) -> String:
	var role := String(_player_roles.get(peer_id, ""))
	return role if role in [ROLE_VIRUS, ROLE_DENDRITIC] else ROLE_VIRUS


func get_local_player_role() -> String:
	return get_player_role(multiplayer.get_unique_id())


func set_local_player_role(role: String) -> bool:
	if not is_session_active or _match_started or role not in [ROLE_VIRUS, ROLE_DENDRITIC]:
		return false
	var peer_id := multiplayer.get_unique_id()
	_player_roles[peer_id] = role
	if is_host:
		_broadcast_player_roles.rpc(_player_roles)
	else:
		_request_player_role.rpc_id(1, role)
	roster_changed.emit()
	return true


func has_valid_role_distribution() -> bool:
	var peer_ids := get_lobby_peer_ids()
	if peer_ids.size() < 2 or peer_ids.size() > MAX_PLAYERS:
		return false
	var has_virus := false
	var has_dendritic := false
	for peer_id in peer_ids:
		var role := String(_player_roles.get(peer_id, ""))
		if role == ROLE_VIRUS:
			has_virus = true
		elif role == ROLE_DENDRITIC:
			has_dendritic = true
		else:
			return false
	return has_virus and has_dendritic


func spawn_arena_players() -> void:
	if not is_session_active or not _match_started:
		return
	var peer_ids := get_lobby_peer_ids()
	for peer_id in peer_ids:
		if peer_id == multiplayer.get_unique_id():
			_spawn_local_arena_player(peer_id, peer_ids)
		else:
			_spawn_remote_player(peer_id, peer_ids)


func set_local_display_name(display_name: String) -> void:
	var validated: String = GameManager.validate_player_name(display_name)
	GameManager.set_player_name(validated)
	var peer_id := multiplayer.get_unique_id()
	_display_names[peer_id] = validated
	if can_send_session_rpc():
		_set_display_name.rpc(validated)
	roster_changed.emit()


func can_send_session_rpc() -> bool:
	if not is_session_active:
		return false
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null:
		return false
	return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_global_paused() -> bool:
	return _global_paused


func is_match_ready() -> bool:
	return _match_ready


func is_match_finished() -> bool:
	return _match_result != ""


func get_player_health(peer_id: int) -> Dictionary:
	var entry: Variant = _player_health.get(peer_id, {})
	if entry is Dictionary:
		return (entry as Dictionary).duplicate(true)
	return {"health": 100, "max_health": 100, "defeated": false}


func get_all_player_health() -> Dictionary:
	return _player_health.duplicate(true)


func register_tutorial_ready() -> void:
	if not is_session_active:
		return
	var peer_id := multiplayer.get_unique_id()
	_tutorial_ready[peer_id] = true
	if is_host:
		_evaluate_match_readiness()
	else:
		_report_tutorial_ready.rpc_id(1, peer_id)


func report_local_player_health(health: int, max_health: int, defeated: bool) -> void:
	if not is_session_active or not is_host:
		return
	var peer_id := multiplayer.get_unique_id()
	report_authoritative_player_health(peer_id, health, max_health, defeated)


func report_authoritative_player_health(
	peer_id: int,
	health: int,
	max_health: int,
	defeated: bool
) -> void:
	if not is_session_active or not is_host or not _player_nodes.has(peer_id):
		return
	var version := int(_health_versions.get(peer_id, 0)) + 1
	_health_versions[peer_id] = version
	var valid_maximum := maxi(max_health, 1)
	var valid_health := clampi(health, 0, valid_maximum)
	var is_defeated := defeated or valid_health <= 0
	_player_health[peer_id] = {
		"health": valid_health,
		"max_health": valid_maximum,
		"defeated": is_defeated,
	}
	_broadcast_player_health.rpc(peer_id, valid_health, valid_maximum, is_defeated, version)


func apply_authoritative_player_damage(peer_id: int, amount: int) -> void:
	if is_session_active and is_host:
		if get_player_role(peer_id) == "virus":
			var arena := get_tree().current_scene

			if is_instance_valid(arena) and arena.is_in_group("multiplayer_arena"):
				if arena.has_method("is_spawn_protected") and arena.is_spawn_protected():
					return

				var virus_safe_ref: Variant = _player_nodes.get(peer_id)
				var virus: Node2D = null
				if is_instance_valid(virus_safe_ref):
					virus = virus_safe_ref as Node2D

				if is_instance_valid(virus):
					if virus.get("inside_cell") == true:
						return
	if (
		not is_session_active
		or not is_host
		or amount <= 0
		or _global_paused
		or not _match_ready
	):
		return
	var player_ref: Variant = _player_nodes.get(peer_id)
	var player: Node2D = null
	if is_instance_valid(player_ref):
		player = player_ref as Node2D
	if not is_instance_valid(player):
		return
	var state := get_player_health(peer_id)
	if bool(state.get("defeated", false)):
		return
	var maximum := maxi(int(player.get("max_health")), 1)
	var current := clampi(int(state.get("health", maximum)) - amount, 0, maximum)
	report_authoritative_player_health(peer_id, current, maximum, current <= 0)


func request_player_alert(peer_id: int) -> void:
	if not is_session_active or _match_started == false:
		return
	if is_host:
		_handle_player_alert_request(peer_id)
	else:
		_request_player_alert.rpc_id(1, peer_id)


func request_player_interaction(peer_id: int) -> void:
	if (
		not is_session_active
		or not _match_started
		or not _match_ready
		or _global_paused
		or not _match_result.is_empty()
		or get_local_player_role() != ROLE_VIRUS
	):
		return
	if is_host:
		_handle_player_interaction(peer_id)
	else:
		_request_player_interaction.rpc_id(1, peer_id)


func request_minion_command(command: String) -> bool:
	if (
		not is_session_active
		or not _match_started
		or not _match_ready
		or _global_paused
		or not _match_result.is_empty()
		or command not in ["follow", "capture", "defend"]
		or get_local_player_role() != ROLE_VIRUS
	):
		return false

	var peer_id := multiplayer.get_unique_id()
	if is_host:
		return _handle_minion_command_request(peer_id, command)

	_request_minion_command.rpc_id(1, command)
	return true


func apply_active_minion_command(minion: Node2D, peer_id: int) -> void:
	if (
		not is_session_active
		or not is_host
		or not is_instance_valid(minion)
		or get_player_role(peer_id) != ROLE_VIRUS
	):
		return

	var player := get_player_for_peer(peer_id)
	if not is_instance_valid(player):
		return

	var command := String(_minion_commands_by_peer.get(peer_id, "follow"))
	match command:
		"capture":
			var target := _find_nearest_minion_command_target(player)
			if is_instance_valid(target):
				minion.call("set_capture_target", target)
			else:
				minion.call("set_command", 0, player.global_position)
		"defend":
			minion.call("set_command", 2, player.global_position)
		_:
			minion.call("set_command", 0, player.global_position)


func sync_player_alert(peer_id: int, cooldown: float) -> void:
	if is_session_active and is_host:
		_broadcast_player_alert.rpc(peer_id, cooldown)


func finish_match(winning_role: String) -> void:
	if not is_session_active or not is_host or _match_result != "":
		return
	if winning_role not in [ROLE_VIRUS, ROLE_DENDRITIC]:
		return
	_broadcast_match_result.rpc(winning_role)


func get_nearest_virus_player(from_position: Vector2) -> Node2D:
	if not is_session_active:
		return get_tree().get_first_node_in_group("player") as Node2D
	var nearest: Node2D = null
	var nearest_distance := INF
	for peer_id in _player_nodes.keys():
		if get_player_role(int(peer_id)) != ROLE_VIRUS:
			continue
		var player_ref: Variant = _player_nodes.get(peer_id)
		var player: Node2D = null
		if is_instance_valid(player_ref):
			player = player_ref as Node2D
		if not is_instance_valid(player) or player.get("is_dead") == true or player.get("defeated") == true:
			continue
		var distance := from_position.distance_to(player.global_position)
		if distance < nearest_distance:
			nearest = player
			nearest_distance = distance
	return nearest


func get_player_for_peer(peer_id: int) -> Node2D:
	var candidate: Variant = _player_nodes.get(peer_id)
	if not is_instance_valid(candidate):
		return null
	return candidate as Node2D


func configure_arena_simulation() -> void:
	if is_host:
		return
	for group in ["arena_network_entities", "immune_cells", "host_cells", "minions", "b_cells", "nkt_cells", "neutrophils", "macrophages"]:
		for node in get_tree().get_nodes_in_group(group):
			if is_instance_valid(node):
				node.set_process(node.has_method("process_network_visuals"))
				node.set_physics_process(false)


func request_global_pause() -> void:
	if not is_session_active:
		return
	if is_host:
		set_global_pause(true)
	else:
		_request_global_pause.rpc_id(1)


func request_global_resume() -> void:
	if not is_session_active:
		return
	if is_host:
		set_global_pause(false)
	else:
		_request_global_resume.rpc_id(1)


func set_global_pause(paused: bool) -> void:
	if not is_session_active or not is_host:
		return
	_apply_global_pause.rpc(paused)


func approve_pause_request() -> void:
	if not is_session_active or not is_host:
		return
	set_global_pause(
		false if _pending_pause_request_action == "resume" else true
	)
	_pending_pause_request = 0
	_pending_pause_request_action = ""


func decline_pause_request() -> void:
	if not is_session_active or not is_host:
		return
	var requester := _pending_pause_request
	_pending_pause_request = 0
	_pending_pause_request_action = ""
	_pause_requests.clear()
	_decline_pause_request.rpc(requester)


func get_pending_pause_request_name() -> String:
	return get_display_name(_pending_pause_request) if _pending_pause_request > 0 else ""


func get_lobby_peer_ids() -> Array[int]:
	if is_host and is_session_active:
		return _get_current_peer_ids()
	if not _lobby_peer_ids.is_empty():
		return _lobby_peer_ids.duplicate()

	var fallback: Array[int] = [1]
	if is_session_active and multiplayer.get_unique_id() != 1:
		fallback.append(multiplayer.get_unique_id())
	fallback.sort()
	return fallback


func start_match(_scene_path: String = "") -> bool:
	if not is_session_active or not is_host:
		status_changed.emit("Only the host can start the match.", true)
		return false
	if _get_current_peer_ids().size() > MAX_PLAYERS:
		status_changed.emit("The lobby is full.", true)
		return false
	if not has_valid_role_distribution():
		status_changed.emit("Select at least one Virus and one Dendritic Cell.", true)
		return false
	if not ResourceLoader.exists(MULTIPLAYER_ARENA_SCENE):
		status_changed.emit("The multiplayer arena is unavailable.", true)
		return false

	_match_started = true
	_match_ready = false
	_tutorial_ready.clear()
	for peer_id in _get_current_peer_ids():
		_tutorial_ready[peer_id] = false
	_begin_match.rpc(MULTIPLAYER_ARENA_SCENE)
	return true


func cancel_session() -> void:
	_clear_session()


func leave_session() -> void:
	_clear_session()
	var err := get_tree().change_scene_to_file(MULTIPLAYER_MENU_SCENE)
	if err != OK:
		push_error("MultiplayerSession: Could not return to multiplayer menu (error %d)." % err)


func register_local_player(player: Node2D) -> void:
	if not is_session_active or not _match_started or not is_instance_valid(player):
		return
	if _local_player == player:
		return

	_local_player = player
	var local_peer_id := multiplayer.get_unique_id()
	player.set_meta("network_peer_id", local_peer_id)
	player.set_multiplayer_authority(local_peer_id, true)
	var registered_name := String(_display_names.get(local_peer_id, "")).strip_edges()
	if registered_name.is_empty():
		registered_name = GameManager.validate_player_name(GameManager.player_name)
		_display_names[local_peer_id] = registered_name
	if can_send_session_rpc():
		_set_display_name.rpc(registered_name)

	var peer_ids := get_lobby_peer_ids()
	if not peer_ids.has(local_peer_id):
		peer_ids.append(local_peer_id)
	peer_ids.sort()

	if is_instance_valid(get_tree().current_scene) and get_tree().current_scene.has_method("get_spawn_position"):
		player.global_position = _arena_spawn_position(
			get_player_role(local_peer_id),
			peer_ids.find(local_peer_id)
		)
	else:
		_spawn_origin = player.global_position
		player.global_position = _spawn_position_for(local_peer_id, peer_ids)
	_player_nodes[local_peer_id] = player
	if is_host:
		report_authoritative_player_health(
			local_peer_id,
			int(player.get("health")),
			int(player.get("max_health")),
			false
		)
	_ensure_network_players_root()

	for peer_id in peer_ids:
		if peer_id == local_peer_id:
			continue
		_spawn_remote_player(peer_id, peer_ids)

	if is_host:
		for peer_id in peer_ids:
			if peer_id != local_peer_id:
				_remote_inputs[peer_id] = Vector2.ZERO
				_remote_input_times[peer_id] = Time.get_ticks_msec()

	_state_send_timer = 0.0


func _process(delta: float) -> void:
	if _connection_timeout_remaining > 0.0:
		_connection_timeout_remaining = maxf(0.0, _connection_timeout_remaining - delta)
		if _connection_timeout_remaining == 0.0:
			var client_peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
			if (
				is_session_active
				and not is_host
				and (
					client_peer == null
					or client_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED
				)
			):
				_clear_session()
				status_changed.emit(
					"Connection timed out. Check the PC's LAN IPv4 address, same-network Wi-Fi, "
					+ "and inbound UDP %d in Windows Firewall." % PORT,
					true
				)

	_update_remote_player_positions(delta)
	_update_arena_movement_positions(delta)

	if (
		not is_session_active
		or not _match_started
		or not is_instance_valid(_local_player)
	):
		return

	_state_send_timer += delta
	if _state_send_timer < ARENA_MOVEMENT_INTERVAL:
		return
	var sync_delta := _state_send_timer
	_state_send_timer = fmod(_state_send_timer, ARENA_MOVEMENT_INTERVAL)

	var local_peer_id := multiplayer.get_unique_id()
	if is_host:
		for peer_id in _player_nodes.keys():
			var network_player_safe_ref: Variant = _player_nodes.get(peer_id)
			var network_player: Node2D = null
			if is_instance_valid(network_player_safe_ref):
				network_player = network_player_safe_ref as Node2D
			if is_instance_valid(network_player):
				var position_sequence := int(
					_player_position_sequences.get(peer_id, 0)
				) + 1
				_player_position_sequences[peer_id] = position_sequence
				var cell_state: Dictionary = {}
				if get_player_role(int(peer_id)) == ROLE_VIRUS:
					cell_state = {
						"inside_cell": network_player.get("inside_cell"),
						"is_transitioning": network_player.get("is_transitioning"),
						"scale": network_player.scale,
						"alpha": network_player.modulate.a,
						"transition_type": network_player.get("transition_type"),
						"is_team_attacking": network_player.get("is_team_attacking"),
						"team_attack_animation_timer": network_player.get("team_attack_animation_timer"),
						"team_attack_direction": network_player.get("team_attack_direction"),
						"visible": network_player.visible,
					}
				var player_packet_size := var_to_bytes([
					int(peer_id),
					position_sequence,
					network_player.global_position,
					network_player.visible,
					cell_state,
				]).size()
				_broadcast_player_position.rpc(
					int(peer_id),
					position_sequence,
					network_player.global_position,
					network_player.visible,
					cell_state
				)
				_record_network_packet(true, player_packet_size)
		if _is_multiplayer_arena_active():
			_service_arena_synchronization(sync_delta)
	else:
		var movement_input: Vector2 = _local_player.get("network_movement_input")
		_client_input_sequence += 1
		_submit_player_input.rpc_id(
			1,
			local_peer_id,
			_client_input_sequence,
			movement_input
		)
		_record_network_packet(
			true,
			var_to_bytes([
				local_peer_id,
				_client_input_sequence,
				movement_input,
			]).size()
		)


func _is_multiplayer_arena_active() -> bool:
	var scene := get_tree().current_scene
	return is_instance_valid(scene) and scene.is_in_group("multiplayer_arena")


func _service_arena_synchronization(delta: float) -> void:
	_arena_registry_timer += delta
	if _arena_registry_timer >= ARENA_REGISTRY_INTERVAL:
		_arena_registry_timer = fmod(
			_arena_registry_timer,
			ARENA_REGISTRY_INTERVAL
		)
		_refresh_arena_entity_registry()

	_arena_critical_state_timer += delta
	if _arena_critical_state_timer >= ARENA_CRITICAL_STATE_INTERVAL:
		_arena_critical_state_timer = fmod(
			_arena_critical_state_timer,
			ARENA_CRITICAL_STATE_INTERVAL
		)
		_poll_authoritative_arena_state()

	_send_arena_movement_update()
	_arena_recovery_timer += delta
	if _arena_snapshot_batches.is_empty():
		if _arena_recovery_timer < ARENA_RECOVERY_INTERVAL:
			return
		_arena_recovery_timer = fmod(
			_arena_recovery_timer,
			ARENA_RECOVERY_INTERVAL
		)
		_arena_snapshot_generation += 1
		_arena_snapshot_cache = _collect_arena_snapshot()
		_arena_snapshot_batches = build_arena_snapshot_batches(
			_arena_snapshot_cache,
			_arena_snapshot_generation,
			_arena_lifecycle_sequence
		)
		_arena_snapshot_batch_cursor = 0

	if _arena_snapshot_batch_cursor >= _arena_snapshot_batches.size():
		_arena_snapshot_batches.clear()
		_arena_snapshot_batch_cursor = 0
		return
	var batch: Dictionary = _arena_snapshot_batches[
		_arena_snapshot_batch_cursor
	]
	_broadcast_arena_snapshot.rpc(
		batch["entities"],
		int(batch["generation"]),
		int(batch["batch_index"]),
		int(batch["batch_count"]),
		int(batch["lifecycle_sequence"])
	)
	_record_network_packet(
		true,
		var_to_bytes([
			int(batch["generation"]),
			int(batch["batch_index"]),
			int(batch["batch_count"]),
			int(batch["lifecycle_sequence"]),
			batch["entities"],
		]).size()
	)
	_arena_snapshot_batch_cursor += 1
	if _arena_snapshot_batch_cursor >= _arena_snapshot_batches.size():
		_arena_snapshot_batches.clear()
		_arena_snapshot_batch_cursor = 0


func _update_remote_player_positions(delta: float) -> void:
	if delta <= 0.0:
		return
	var interpolation_weight := 1.0 - exp(
		-REMOTE_POSITION_INTERPOLATION_RATE * delta
	)
	for peer_id in _remote_position_targets.keys():
		var remote_player_ref: Variant = _player_nodes.get(peer_id)
		var remote_player: Node2D = null
		if is_instance_valid(remote_player_ref):
			remote_player = remote_player_ref as Node2D
		if not is_instance_valid(remote_player):
			_remote_position_targets.erase(peer_id)
			continue
		var target_position: Vector2 = _remote_position_targets[peer_id]
		remote_player.global_position = remote_player.global_position.lerp(
			target_position,
			interpolation_weight
		)


func _record_network_packet(is_outgoing: bool, payload_bytes: int) -> void:
	var now := Time.get_ticks_msec()
	if _network_metrics_window_start_msec == 0:
		_network_metrics_window_start_msec = now
	_refresh_network_diagnostic_rates(now)
	var packet_copies := 1
	if is_outgoing and is_host:
		packet_copies = multiplayer.get_peers().size()
		if packet_copies == 0:
			return
	var wire_estimate := (
		maxi(payload_bytes, 0) + ARENA_MOVEMENT_PROTOCOL_RESERVE
	) * packet_copies
	if is_outgoing:
		_network_packets_out_window += packet_copies
		_network_bytes_out_window += wire_estimate
	else:
		_network_packets_in_window += 1
		_network_bytes_in_window += wire_estimate


func _refresh_network_diagnostic_rates(now: int = -1) -> void:
	if now < 0:
		now = Time.get_ticks_msec()
	if _network_metrics_window_start_msec == 0:
		_network_metrics_window_start_msec = now
		return
	var elapsed_msec := now - _network_metrics_window_start_msec
	if elapsed_msec < 1000:
		return
	var scale := 1000.0 / float(elapsed_msec)
	_network_diagnostic_rates = {
		"incoming_packets_per_second": _network_packets_in_window * scale,
		"outgoing_packets_per_second": _network_packets_out_window * scale,
		"incoming_kib_per_second": (
			_network_bytes_in_window * scale / 1024.0
		),
		"outgoing_kib_per_second": (
			_network_bytes_out_window * scale / 1024.0
		),
	}
	_network_packets_in_window = 0
	_network_packets_out_window = 0
	_network_bytes_in_window = 0
	_network_bytes_out_window = 0
	_network_metrics_window_start_msec = now


func get_performance_diagnostics() -> Dictionary:
	_refresh_network_diagnostic_rates()
	var movement_age_msec := -1
	if _last_movement_received_msec >= 0:
		movement_age_msec = Time.get_ticks_msec() - _last_movement_received_msec
	return {
		"movement_interval_seconds": ARENA_MOVEMENT_INTERVAL,
		"latency_ms": _get_network_latency_ms(),
		"incoming_packets_per_second": float(
			_network_diagnostic_rates.get("incoming_packets_per_second", 0.0)
		),
		"outgoing_packets_per_second": float(
			_network_diagnostic_rates.get("outgoing_packets_per_second", 0.0)
		),
		"incoming_kib_per_second": float(
			_network_diagnostic_rates.get("incoming_kib_per_second", 0.0)
		),
		"outgoing_kib_per_second": float(
			_network_diagnostic_rates.get("outgoing_kib_per_second", 0.0)
		),
		"active_entity_count": _arena_nodes_by_sync_id.size(),
		"movement_state_age_msec": movement_age_msec,
	}


func _get_network_latency_ms() -> float:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return -1.0
	var peer_id := 1
	if is_host:
		var connected_peers := multiplayer.get_peers()
		if connected_peers.is_empty():
			return -1.0
		peer_id = int(connected_peers[0])
	var enet_peer := peer.get_peer(peer_id)
	if enet_peer == null:
		return -1.0
	return float(enet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func _physics_process(_delta: float) -> void:
	if not is_session_active or not is_host or not _match_started or _global_paused or not _match_ready:
		return

	var now := Time.get_ticks_msec()
	for peer_id in _remote_inputs.keys():
		var remote_player := _player_nodes.get(peer_id) as CharacterBody2D
		if not is_instance_valid(remote_player):
			continue
		var health := get_player_health(int(peer_id))
		if bool(health.get("defeated", false)):
			remote_player.velocity = Vector2.ZERO
			continue

		if get_player_role(int(peer_id)) == "virus":
			if remote_player.get("inside_cell") == true or remote_player.get("is_transitioning") == true:
				remote_player.velocity = Vector2.ZERO
				continue

		var input_received_at := int(_remote_input_times.get(peer_id, now))
		var movement_input: Vector2 = _remote_inputs.get(peer_id, Vector2.ZERO)
		if now - input_received_at > 300:
			movement_input = Vector2.ZERO

		remote_player.velocity = movement_input * (155.0 if get_player_role(int(peer_id)) == ROLE_DENDRITIC else PLAYER_SPEED)
		remote_player.move_and_slide()


func _reset_session_state() -> void:
	_lobby_peer_ids.clear()
	_match_started = false
	_match_ready = false
	_match_result = ""
	_tutorial_ready.clear()
	_global_paused = false
	_pause_requests.clear()
	_pending_pause_request = 0
	_pending_pause_request_action = ""
	_display_names.clear()
	_player_roles.clear()
	_player_health.clear()
	_health_versions.clear()
	_local_player = null
	_player_nodes.clear()
	_minion_commands_by_peer.clear()
	_remote_inputs.clear()
	_remote_input_times.clear()
	_remote_input_sequences.clear()
	_client_input_sequence = 0
	_remote_position_targets.clear()
	_player_position_sequences.clear()
	_latest_player_position_sequences.clear()
	_network_players_root = null
	_state_send_timer = 0.0
	_arena_snapshot_cache.clear()
	_arena_snapshot_batches.clear()
	_arena_snapshot_generation = 0
	_arena_snapshot_batch_cursor = 0
	_latest_applied_snapshot_generation = 0
	_latest_received_snapshot_generation = 0
	_arena_snapshot_staging.clear()
	_known_arena_snapshot_paths.clear()
	_known_arena_snapshot_ids_by_path.clear()
	_arena_nodes_by_sync_id.clear()
	_arena_sync_id_by_instance.clear()
	_arena_entity_paths.clear()
	_arena_supported_properties.clear()
	_arena_critical_state_cache.clear()
	_arena_entity_state_sequences.clear()
	_arena_entity_movement_sequences.clear()
	_arena_entity_lifecycle_sequences.clear()
	_arena_movement_targets.clear()
	_next_arena_sync_id = 1
	_arena_lifecycle_sequence = 0
	_arena_movement_sequence = 0
	_latest_arena_movement_sequence = 0
	_arena_registry_timer = 0.0
	_arena_critical_state_timer = 0.0
	_arena_recovery_timer = 0.0
	_last_movement_received_msec = -1
	_network_metrics_window_start_msec = 0
	_network_packets_in_window = 0
	_network_packets_out_window = 0
	_network_bytes_in_window = 0
	_network_bytes_out_window = 0
	_network_diagnostic_rates = {
		"incoming_packets_per_second": 0.0,
		"outgoing_packets_per_second": 0.0,
		"incoming_kib_per_second": 0.0,
		"outgoing_kib_per_second": 0.0,
	}
	_connection_timeout_remaining = 0.0


func _clear_session() -> void:
	var peer := multiplayer.multiplayer_peer
	is_session_active = false
	is_host = false
	_connection_timeout_remaining = 0.0

	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	if peer is ENetMultiplayerPeer:
		(peer as ENetMultiplayerPeer).close()

	if is_instance_valid(_network_players_root):
		_network_players_root.queue_free()

	_reset_session_state()
	get_tree().paused = false
	get_tree().multiplayer_poll = true
	print("[Multiplayer] Session cleared; ready for new connection.")


func _get_current_peer_ids() -> Array[int]:
	var peer_ids: Array[int] = [1]
	if is_session_active:
		for peer_id in multiplayer.get_peers():
			var id := int(peer_id)
			if not peer_ids.has(id):
				peer_ids.append(id)
	peer_ids.sort()
	return peer_ids


func _is_known_level_path(scene_path: String) -> bool:
	for level in GameManager.get_levels():
		if String(level.get("scene_path", "")) == scene_path:
			return ResourceLoader.exists(scene_path)
	return false


func _ensure_network_players_root() -> void:
	if is_instance_valid(_network_players_root):
		return
	var current_scene := get_tree().current_scene
	if not is_instance_valid(current_scene):
		return
	_network_players_root = Node2D.new()
	_network_players_root.name = "NetworkPlayers"
	current_scene.add_child(_network_players_root)


func _spawn_remote_player(peer_id: int, peer_ids: Array[int]) -> void:
	if _player_nodes.has(peer_id) or not is_instance_valid(_network_players_root):
		return

	var role := get_player_role(peer_id)
	var remote_player := _character_scene_for_role(role).instantiate() as Node2D
	remote_player.name = "Player_%d" % peer_id
	remote_player.set_meta("network_peer_id", peer_id)
	remote_player.set_multiplayer_authority(peer_id, true)
	_network_players_root.add_child(remote_player)
	remote_player.global_position = _arena_spawn_position(role, peer_ids.find(peer_id))
	_player_nodes[peer_id] = remote_player
	if is_host:
		report_authoritative_player_health(
			peer_id,
			int(remote_player.get("health")),
			int(remote_player.get("max_health")),
			false
		)


func _spawn_local_arena_player(peer_id: int, peer_ids: Array[int]) -> void:
	if _player_nodes.has(peer_id):
		return
	_ensure_network_players_root()
	if not is_instance_valid(_network_players_root):
		return
	var role := get_player_role(peer_id)
	var local_player := _character_scene_for_role(role).instantiate() as Node2D
	local_player.name = "Player_%d" % peer_id
	local_player.set_meta("network_peer_id", peer_id)
	local_player.set_multiplayer_authority(peer_id, true)
	_network_players_root.add_child(local_player)
	local_player.global_position = _arena_spawn_position(role, peer_ids.find(peer_id))


func _character_scene_for_role(role: String) -> PackedScene:
	return DENDRITIC_PLAYER_SCENE if role == ROLE_DENDRITIC else PLAYER_SCENE


func _arena_spawn_position(role: String, peer_index: int) -> Vector2:
	var arena := get_tree().current_scene
	if is_instance_valid(arena) and arena.has_method("get_spawn_position"):
		return arena.get_spawn_position(role, peer_index)
	var offset := Vector2(0.0, float(peer_index % 2) * 64.0)
	if role == ROLE_VIRUS:
		return Vector2(-420.0, 0.0) + offset
	return Vector2(420.0, 0.0) + offset


func _spawn_position_for(peer_id: int, peer_ids: Array[int]) -> Vector2:
	var index := peer_ids.find(peer_id)
	var offsets: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(36.0, 0.0),
		Vector2(-36.0, 0.0),
		Vector2(0.0, 36.0),
	]
	if index < 0 or index >= offsets.size():
		index = 0
	return _spawn_origin + offsets[index]


func _publish_lobby_roster() -> void:
	if not is_host or _match_started:
		return
	_set_lobby_roster.rpc(PackedInt32Array(_get_current_peer_ids()))
	_broadcast_display_names.rpc(_display_names)
	_broadcast_player_roles.rpc(_player_roles)


func _arena_entity_nodes() -> Array[Node2D]:
	var entities: Array[Node2D] = []
	var seen: Dictionary = {}
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return entities
	for group_name in [
		"arena_network_entities",
		"immune_cells",
		"host_cells",
		"minions",
		"b_cells",
		"nkt_cells",
		"neutrophils",
		"macrophages",
	]:
		for node in get_tree().get_nodes_in_group(group_name):
			if (
				not is_instance_valid(node)
				or not node is Node2D
				or not scene.is_ancestor_of(node)
				or seen.has(node.get_instance_id())
			):
				continue
			seen[node.get_instance_id()] = true
			entities.append(node as Node2D)

	for sync_id in _arena_nodes_by_sync_id.keys():
		var registered_node := _get_arena_node(int(sync_id))
		if not is_instance_valid(registered_node):
			continue
		if registered_node.is_queued_for_deletion():
			continue
		if not scene.is_ancestor_of(registered_node):
			continue
		if seen.has(registered_node.get_instance_id()):
			continue

		seen[registered_node.get_instance_id()] = true
		entities.append(registered_node)

	return entities


func _refresh_arena_entity_registry() -> void:
	if not is_host:
		return
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return
	for node in _arena_entity_nodes():
		if node.is_queued_for_deletion():
			continue
		var instance_id := node.get_instance_id()
		if _arena_sync_id_by_instance.has(instance_id):
			continue
		var sync_id := _next_arena_sync_id
		_next_arena_sync_id += 1
		_arena_lifecycle_sequence += 1
		var lifecycle_sequence := _arena_lifecycle_sequence
		var entity_path := String(scene.get_path_to(node))
		var properties := _snapshot_properties(node, scene)
		var state := _critical_state_for(node, _property_name_set(node), scene)
		var create_arguments := [
			sync_id,
			entity_path,
			String(node.scene_file_path),
			String(node.name),
			node.global_position,
			node.visible,
			properties,
			0,
			lifecycle_sequence,
		]
		var create_payload_bytes := var_to_bytes(create_arguments).size()
		if create_payload_bytes > ARENA_RELIABLE_EVENT_PACKET_BUDGET:
			push_error(
				"MultiplayerSession: Entity creation for %s exceeds packet budget."
				% entity_path
			)
			continue
		_arena_sync_id_by_instance[instance_id] = sync_id
		_arena_nodes_by_sync_id[sync_id] = node
		_arena_entity_paths[sync_id] = entity_path
		_arena_supported_properties[sync_id] = _property_name_set(node)
		_arena_critical_state_cache[sync_id] = state
		_arena_entity_state_sequences[sync_id] = 0
		_arena_entity_lifecycle_sequences[sync_id] = lifecycle_sequence
		_broadcast_arena_entity_created.rpc(
			sync_id,
			entity_path,
			String(node.scene_file_path),
			String(node.name),
			node.global_position,
			node.visible,
			properties,
			0,
			lifecycle_sequence
		)
		_record_network_packet(true, create_payload_bytes)

	for sync_id in _arena_nodes_by_sync_id.keys():
		var node := _get_arena_node(int(sync_id))
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			continue
		_arena_lifecycle_sequence += 1
		var lifecycle_sequence := _arena_lifecycle_sequence
		_arena_entity_lifecycle_sequences[int(sync_id)] = lifecycle_sequence
		_broadcast_arena_entity_removed.rpc(
			int(sync_id),
			lifecycle_sequence
		)
		_record_network_packet(
			true,
			var_to_bytes([int(sync_id), lifecycle_sequence]).size()
		)
		_forget_arena_entity(int(sync_id))


func _forget_arena_entity(sync_id: int) -> void:
	var node := _get_arena_node(sync_id)
	if is_instance_valid(node):
		_arena_sync_id_by_instance.erase(node.get_instance_id())
	_arena_nodes_by_sync_id.erase(sync_id)
	_arena_entity_paths.erase(sync_id)
	_arena_supported_properties.erase(sync_id)
	_arena_critical_state_cache.erase(sync_id)
	_arena_entity_state_sequences.erase(sync_id)
	_arena_entity_movement_sequences.erase(sync_id)
	_arena_movement_targets.erase(sync_id)
	if is_host:
		_arena_entity_lifecycle_sequences.erase(sync_id)


func _get_arena_node(sync_id: int) -> Node2D:
	var candidate: Variant = _arena_nodes_by_sync_id.get(sync_id)
	if not is_instance_valid(candidate) or not candidate is Node2D:
		return null
	return candidate as Node2D


func _property_name_set(node: Object) -> Dictionary:
	var names: Dictionary = {}
	for property in node.get_property_list():
		names[String(property.get("name", ""))] = true
	return names


func _snapshot_properties(node: Node2D, scene: Node) -> Dictionary:
	var properties: Dictionary = {}
	for property_name in [
		"health",
		"max_health",
		"defeated",
		"eliminated",
		"infected",
		"arena_objective_complete",
		"bursting",
		"burst_animation_time",
		"elimination_timer",
		"warning_active",
		"replication_started",
		"replication_remaining",
		"alert_active",
		"restrained",
		"player_assisting",
		"owner_peer_id",
		"network_entity_id",
		"command_mode",
		"defend_position",
		"_defend_order_active",
		"temporary_defense",
		"capture_attack_timer",
		"attack_animation_timer",
		"is_attacking",
		"attack_direction",
		"dying",
		"being_engulfed",
		"dissolved",
		"death_timer",
		"engulf_timer",
		"state",
		"network_scan_active",
		"network_scan_position",
		"_effect_timer",
		"_effect_target",
		"eliminate_timer",
		"_scan_phase",
		"attack_active",
		"engulf_active",
		"engulf_point",
		"has_taken_damage",
		"_death_timer",
		"infected_by_peer_id",
	]:
		if _has_property(node, property_name):
			properties[property_name] = node.get(property_name)
	if _has_property(node, "capture_target"):
		var capture_target_safe_ref: Variant = node.get("capture_target")
		var capture_target: Node2D = null
		if is_instance_valid(capture_target_safe_ref):
			capture_target = capture_target_safe_ref as Node2D
		properties["capture_target_path"] = (
			String(scene.get_path_to(capture_target))
			if is_instance_valid(capture_target)
			and scene.is_ancestor_of(capture_target)
			else ""
		)
	return properties


func _critical_state_for(
	node: Node2D,
	supported_properties: Dictionary,
	scene: Node
) -> Dictionary:
	var state: Dictionary = {}
	for property_name in CRITICAL_ARENA_PROPERTIES:
		if supported_properties.has(property_name):
			state[property_name] = node.get(property_name)
	if supported_properties.has("capture_target"):
		var capture_target_safe_ref: Variant = node.get("capture_target")
		var capture_target: Node2D = null
		if is_instance_valid(capture_target_safe_ref):
			capture_target = capture_target_safe_ref as Node2D
		state["capture_target_path"] = (
			String(scene.get_path_to(capture_target))
			if is_instance_valid(capture_target)
			and scene.is_ancestor_of(capture_target)
			else ""
		)
	return state


func _poll_authoritative_arena_state() -> void:
	if not is_host:
		return
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return
	for sync_id in _arena_nodes_by_sync_id.keys():
		var node := _get_arena_node(int(sync_id))
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var state := _critical_state_for(
			node,
			_arena_supported_properties.get(sync_id, {}),
			scene
		)
		if state == _arena_critical_state_cache.get(sync_id, {}):
			continue
		var sequence := int(_arena_entity_state_sequences.get(sync_id, 0)) + 1
		var state_payload_bytes := var_to_bytes([
			int(sync_id),
			sequence,
			state,
		]).size()
		if state_payload_bytes > ARENA_RELIABLE_EVENT_PACKET_BUDGET:
			push_error(
				"MultiplayerSession: Critical state for entity %d exceeds packet budget."
				% int(sync_id)
			)
			continue
		_arena_entity_state_sequences[sync_id] = sequence
		_arena_critical_state_cache[sync_id] = state.duplicate(true)
		_broadcast_arena_entity_state.rpc(int(sync_id), sequence, state)
		_record_network_packet(true, state_payload_bytes)


func build_arena_movement_batches(
	sync_ids: PackedInt32Array,
	positions: PackedVector2Array,
	sequence: int
) -> Array[Dictionary]:
	var batches: Array[Dictionary] = []
	if sync_ids.size() != positions.size():
		push_error("MultiplayerSession: Movement identifier/position counts differ.")
		return batches
	var batch_ids := PackedInt32Array()
	var batch_positions := PackedVector2Array()
	for index in range(sync_ids.size()):
		batch_ids.append(sync_ids[index])
		batch_positions.append(positions[index])
		var estimated_size := var_to_bytes([
			sequence,
			MAX_ARENA_SNAPSHOT_BATCHES - 1,
			MAX_ARENA_SNAPSHOT_BATCHES,
			batch_ids,
			batch_positions,
		]).size()
		if estimated_size <= ARENA_MOVEMENT_PACKET_BUDGET:
			continue
		batch_ids.remove_at(batch_ids.size() - 1)
		batch_positions.remove_at(batch_positions.size() - 1)
		if batch_ids.is_empty():
			push_error("MultiplayerSession: One movement record exceeds the packet budget.")
			return []
		batches.append({
			"ids": batch_ids,
			"positions": batch_positions,
		})
		batch_ids = PackedInt32Array([sync_ids[index]])
		batch_positions = PackedVector2Array([positions[index]])
		if var_to_bytes([
			sequence,
			MAX_ARENA_SNAPSHOT_BATCHES - 1,
			MAX_ARENA_SNAPSHOT_BATCHES,
			batch_ids,
			batch_positions,
		]).size() > ARENA_MOVEMENT_PACKET_BUDGET:
			push_error("MultiplayerSession: One movement record exceeds the packet budget.")
			return []
	if not batch_ids.is_empty() or batches.is_empty():
		batches.append({"ids": batch_ids, "positions": batch_positions})
	if batches.size() > MAX_ARENA_SNAPSHOT_BATCHES:
		push_error("MultiplayerSession: Arena movement requires too many packets.")
		return []
	for index in range(batches.size()):
		var packet_ids: PackedInt32Array = batches[index]["ids"]
		var packet_positions: PackedVector2Array = batches[index]["positions"]
		var packet_bytes := var_to_bytes([
			sequence,
			index,
			batches.size(),
			packet_ids,
			packet_positions,
		]).size()
		if packet_bytes + ARENA_MOVEMENT_PROTOCOL_RESERVE >= 1392:
			push_error("MultiplayerSession: Movement packet plus reserve exceeds MTU.")
			return []
		batches[index] = {
			"sequence": sequence,
			"batch_index": index,
			"batch_count": batches.size(),
			"ids": packet_ids,
			"positions": packet_positions,
			"payload_bytes": packet_bytes,
		}
	return batches


func _send_arena_movement_update() -> void:
	var sync_ids := PackedInt32Array()
	var positions := PackedVector2Array()
	for sync_id in _arena_nodes_by_sync_id.keys():
		var node := _get_arena_node(int(sync_id))
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var moving_entity: bool = (
			node.is_in_group("immune_cells")
			or node.is_in_group("minions")
			or node.is_in_group("network_minions")
			or (
				_has_property(node, "being_engulfed")
				and node.get("being_engulfed") == true
			)
		)
		if not moving_entity:
			continue
		sync_ids.append(int(sync_id))
		positions.append(node.global_position)
	if sync_ids.is_empty():
		return
	_arena_movement_sequence += 1
	var batches := build_arena_movement_batches(
		sync_ids,
		positions,
		_arena_movement_sequence
	)
	for sync_id in sync_ids:
		_arena_entity_movement_sequences[int(sync_id)] = _arena_movement_sequence
	for batch in batches:
		_broadcast_arena_movement.rpc(
			batch["ids"],
			batch["positions"],
			int(batch["sequence"]),
			int(batch["batch_index"]),
			int(batch["batch_count"])
		)
		_record_network_packet(true, int(batch["payload_bytes"]))


@rpc("authority", "call_remote", "unreliable_ordered", 0)
func _broadcast_arena_movement(
	sync_ids: PackedInt32Array,
	positions: PackedVector2Array,
	sequence: int,
	batch_index: int,
	batch_count: int
) -> void:
	if is_host:
		return
	if (
		sequence <= 0
		or sync_ids.size() != positions.size()
		or batch_count <= 0
		or batch_count > MAX_ARENA_SNAPSHOT_BATCHES
		or batch_index < 0
		or batch_index >= batch_count
	):
		return
	var payload_bytes := var_to_bytes([
		sequence,
		batch_index,
		batch_count,
		sync_ids,
		positions,
	]).size()
	if payload_bytes + ARENA_MOVEMENT_PROTOCOL_RESERVE >= 1392:
		return
	var accepted := false
	for index in range(sync_ids.size()):
		var sync_id := int(sync_ids[index])
		if sequence <= int(_arena_entity_movement_sequences.get(sync_id, 0)):
			continue
		var node := _get_arena_node(sync_id)
		if not is_instance_valid(node):
			continue
		_arena_entity_movement_sequences[sync_id] = sequence
		_arena_movement_targets[sync_id] = positions[index]
		accepted = true
	if accepted:
		_latest_arena_movement_sequence = maxi(
			_latest_arena_movement_sequence,
			sequence
		)
		_last_movement_received_msec = Time.get_ticks_msec()
		_record_network_packet(false, payload_bytes)


func _update_arena_movement_positions(delta: float) -> void:
	if delta <= 0.0:
		return
	var interpolation_weight := 1.0 - exp(
		-REMOTE_POSITION_INTERPOLATION_RATE * delta
	)
	for sync_id in _arena_movement_targets.keys():
		var node := _get_arena_node(int(sync_id))
		if not is_instance_valid(node):
			_arena_movement_targets.erase(sync_id)
			continue
		var target_position: Vector2 = _arena_movement_targets[sync_id]
		var next_position := node.global_position.lerp(target_position, interpolation_weight)
		var arena := get_tree().current_scene
		if not is_host and node.is_in_group("network_minions"):
			if is_instance_valid(arena) and arena.has_method("is_valid_arena_motion"):
				if not arena.call("is_valid_arena_position", target_position):
					continue
				if not arena.call("is_valid_arena_motion", node.global_position, next_position):
					next_position = target_position
		node.global_position = next_position


@rpc("authority", "call_local", "reliable", 2)
func _broadcast_arena_entity_created(
	sync_id: int,
	entity_path: String,
	scene_path: String,
	entity_name: String,
	position: Vector2,
	entity_visible: bool,
	properties: Dictionary,
	state_sequence: int,
	lifecycle_sequence: int = 0
) -> void:
	if is_host:
		return
	var payload_bytes := var_to_bytes([
		sync_id,
		entity_path,
		scene_path,
		entity_name,
		position,
		entity_visible,
		properties,
		state_sequence,
		lifecycle_sequence,
	]).size()
	if payload_bytes > ARENA_RELIABLE_EVENT_PACKET_BUDGET:
		push_error("MultiplayerSession: Received entity creation over packet budget.")
		return
	_record_network_packet(false, payload_bytes)
	var scene := get_tree().current_scene
	if not is_instance_valid(scene) or not scene.is_in_group("multiplayer_arena"):
		return
	if lifecycle_sequence < int(
		_arena_entity_lifecycle_sequences.get(sync_id, 0)
	):
		return
	var existing := _get_arena_node(sync_id)
	var node := existing
	if not is_instance_valid(node):
		node = scene.get_node_or_null(NodePath(entity_path)) as Node2D
	if not is_instance_valid(node) and scene_path == "res://scenes/minion.tscn":
		var network_id := int(properties.get("network_entity_id", 0))
		for minion in get_tree().get_nodes_in_group("network_minions"):
			if (
				is_instance_valid(minion)
				and int(minion.get("network_entity_id")) == network_id
			):
				node = minion as Node2D
				break
		if not is_instance_valid(node):
			var minion_scene := load(scene_path) as PackedScene
			if minion_scene == null:
				push_error("MultiplayerSession: Could not load synchronized minion scene.")
				return
			node = minion_scene.instantiate() as Node2D
			node.name = entity_name
			if _has_property(node, "owner_peer_id"):
				node.set("owner_peer_id", int(properties.get("owner_peer_id", -1)))
			if _has_property(node, "network_entity_id"):
				node.set("network_entity_id", network_id)
			scene.add_child(node)
			node.set_process(node.has_method("process_network_visuals"))
			node.set_physics_process(false)
	if not is_instance_valid(node):
		push_error(
			"MultiplayerSession: Reliable entity creation referenced missing path %s."
			% entity_path
		)
		return
	node.global_position = position
	node.visible = entity_visible
	_apply_arena_entity_properties(node, properties, scene)
	_arena_nodes_by_sync_id[sync_id] = node
	_arena_sync_id_by_instance[node.get_instance_id()] = sync_id
	_arena_entity_paths[sync_id] = entity_path
	_arena_supported_properties[sync_id] = _property_name_set(node)
	_arena_critical_state_cache[sync_id] = _critical_state_for(
		node,
		_arena_supported_properties[sync_id],
		scene
	)
	_arena_entity_state_sequences[sync_id] = state_sequence
	_arena_entity_lifecycle_sequences[sync_id] = lifecycle_sequence
	_known_arena_snapshot_paths[entity_path] = true
	_known_arena_snapshot_ids_by_path[entity_path] = sync_id
	_arena_entity_movement_sequences.erase(sync_id)
	_arena_movement_targets.erase(sync_id)


@rpc("authority", "call_remote", "reliable", 2)
func _broadcast_arena_entity_removed(
	sync_id: int,
	lifecycle_sequence: int = 0
) -> void:
	var node := _get_arena_node(sync_id)
	if not is_host:
		_record_network_packet(
			false,
			var_to_bytes([sync_id, lifecycle_sequence]).size()
		)
		if lifecycle_sequence < int(
			_arena_entity_lifecycle_sequences.get(sync_id, 0)
		):
			return
		var removed_path := String(_arena_entity_paths.get(sync_id, ""))
		if not removed_path.is_empty():
			_known_arena_snapshot_paths[removed_path] = true
			_known_arena_snapshot_ids_by_path[removed_path] = sync_id
		_arena_entity_lifecycle_sequences[sync_id] = lifecycle_sequence
	if is_instance_valid(node) and not is_host:
		node.queue_free()
	_forget_arena_entity(sync_id)


@rpc("authority", "call_remote", "reliable", 2)
func _broadcast_arena_entity_state(
	sync_id: int,
	sequence: int,
	state: Dictionary
) -> void:
	if is_host or sequence <= int(_arena_entity_state_sequences.get(sync_id, -1)):
		return
	var payload_bytes := var_to_bytes([sync_id, sequence, state]).size()
	if payload_bytes > ARENA_RELIABLE_EVENT_PACKET_BUDGET:
		push_error("MultiplayerSession: Received critical state over packet budget.")
		return
	var node := _get_arena_node(sync_id)
	var scene := get_tree().current_scene
	if not is_instance_valid(node) or not is_instance_valid(scene):
		return
	_arena_entity_state_sequences[sync_id] = sequence
	_arena_critical_state_cache[sync_id] = state.duplicate(true)
	_apply_arena_entity_properties(node, state, scene)
	_record_network_packet(
		false,
		var_to_bytes([sync_id, sequence, state]).size()
	)


func _apply_arena_entity_properties(
	node: Node2D,
	properties: Dictionary,
	scene: Node
) -> void:
	for property_name in properties.keys():
		if property_name != "capture_target_path" and _has_property(node, String(property_name)):
			node.set(String(property_name), properties[property_name])
	if node.has_method("apply_network_capture_target"):
		var target_path := String(properties.get("capture_target_path", ""))
		var capture_target := (
			scene.get_node_or_null(NodePath(target_path)) as Node2D
			if not target_path.is_empty()
			else null
		)
		node.apply_network_capture_target(capture_target)
	if node.has_method("_update_replication_countdown"):
		node.call("_update_replication_countdown")
	if bool(properties.get("infected", false)):
		node.remove_from_group("uninfected_host_cells")
	if bool(properties.get("eliminated", false)):
		node.remove_from_group("host_cells")
		node.remove_from_group("uninfected_host_cells")
	if bool(properties.get("defeated", false)):
		for group_name in ["immune_cells", "b_cells", "nkt_cells", "neutrophils", "macrophages", "dendritic_cells"]:
			if node.is_in_group(group_name):
				node.remove_from_group(group_name)

	if (
		bool(properties.get("dying", false))
		or bool(properties.get("being_engulfed", false))
		or bool(properties.get("dissolved", false))
	):
		if node.is_in_group("minions"):
			node.remove_from_group("minions")
	if node.has_method("queue_redraw"):
		node.queue_redraw()


func _collect_arena_snapshot() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return snapshot
	for node in _arena_entity_nodes():
		var instance_id := node.get_instance_id()
		var sync_id := int(_arena_sync_id_by_instance.get(instance_id, 0))
		snapshot.append({
			"sync_id": sync_id,
			"state_sequence": int(
				_arena_entity_state_sequences.get(sync_id, 0)
			),
			"movement_sequence": int(
				_arena_entity_movement_sequences.get(sync_id, 0)
			),
			"path": String(scene.get_path_to(node)),
			"scene": String(node.scene_file_path),
			"name": node.name,
			"position": node.global_position,
			"visible": node.visible,
			"properties": _snapshot_properties(node, scene),
		})
	return snapshot


func build_arena_snapshot_batches(
	snapshot: Array[Dictionary],
	generation: int,
	lifecycle_sequence: int = -1
) -> Array[Dictionary]:
	if lifecycle_sequence < 0:
		lifecycle_sequence = _arena_lifecycle_sequence
	var batches: Array[Dictionary] = []
	var current_entities: Array[Dictionary] = []
	for entity in snapshot:
		current_entities.append(entity)
		var payload_size := var_to_bytes([
			generation,
			MAX_ARENA_SNAPSHOT_BATCHES - 1,
			MAX_ARENA_SNAPSHOT_BATCHES,
			lifecycle_sequence,
			current_entities,
		]).size()
		if payload_size <= ARENA_SNAPSHOT_PACKET_BUDGET:
			continue
		current_entities.pop_back()
		if current_entities.is_empty():
			push_error(
				"MultiplayerSession: One arena entity snapshot exceeds the packet budget."
			)
			return []
		batches.append({"entities": current_entities})
		current_entities = [entity]
		if var_to_bytes([
			generation,
			MAX_ARENA_SNAPSHOT_BATCHES - 1,
			MAX_ARENA_SNAPSHOT_BATCHES,
			lifecycle_sequence,
			current_entities,
		]).size() > ARENA_SNAPSHOT_PACKET_BUDGET:
			push_error(
				"MultiplayerSession: One arena entity snapshot exceeds the packet budget."
			)
			return []
	if not current_entities.is_empty() or batches.is_empty():
		batches.append({"entities": current_entities})
	if batches.size() > MAX_ARENA_SNAPSHOT_BATCHES:
		push_error(
			"MultiplayerSession: Arena snapshot requires more than %d batches."
			% MAX_ARENA_SNAPSHOT_BATCHES
		)
		return []

	for batch_index in range(batches.size()):
		batches[batch_index] = {
			"generation": generation,
			"batch_index": batch_index,
			"batch_count": batches.size(),
			"lifecycle_sequence": lifecycle_sequence,
			"entities": batches[batch_index]["entities"],
		}
	return batches


func measure_arena_snapshot_payloads(
	snapshot_override: Array[Dictionary] = []
) -> Dictionary:
	var snapshot := (
		snapshot_override
		if not snapshot_override.is_empty()
		else _collect_arena_snapshot()
	)
	var batches := build_arena_snapshot_batches(snapshot, 65535)
	var maximum_payload_size: int = 0
	for batch in batches:
		maximum_payload_size = maxi(
			maximum_payload_size,
			var_to_bytes([
				int(batch["generation"]),
				int(batch["batch_index"]),
				int(batch["batch_count"]),
				int(batch["lifecycle_sequence"]),
				batch["entities"],
			]).size()
		)
	var total_entities := 0
	for batch in batches:
		total_entities += (batch["entities"] as Array).size()
	return {
		"entity_count": snapshot.size(),
		"full_payload_bytes": var_to_bytes(snapshot).size(),
		"batch_count": batches.size(),
		"maximum_batch_payload_bytes": maximum_payload_size,
		"protocol_overhead_reserve_bytes": ARENA_SNAPSHOT_PROTOCOL_RESERVE,
		"maximum_estimated_wire_bytes": (
			maximum_payload_size + ARENA_SNAPSHOT_PROTOCOL_RESERVE
		),
		"mtu_bytes": 1392,
		"all_entities_batched": total_entities == snapshot.size(),
	}


func _has_property(node: Object, property_name: String) -> bool:
	for property in node.get_property_list():
		if String(property.get("name", "")) == property_name:
			return true
	return false


func _on_peer_connected(peer_id: int) -> void:
	if not is_host:
		return
	if _match_started:
		var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if peer != null:
			peer.disconnect_peer(peer_id, true)
		return
	if _get_current_peer_ids().size() > MAX_PLAYERS:
		var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if peer != null:
			peer.disconnect_peer(peer_id, true)
		return
	_player_roles[peer_id] = ROLE_VIRUS
	_publish_lobby_roster()


func _on_peer_disconnected(peer_id: int) -> void:
	if is_host and _match_started:
		_remove_player_proxy.rpc(peer_id)
		return
	_forget_player(peer_id)
	_display_names.erase(peer_id)
	_player_roles.erase(peer_id)
	_health_versions.erase(peer_id)
	if is_host:
		_publish_lobby_roster()
		status_changed.emit("%s left the lobby." % get_display_name(peer_id), false)


func _forget_player(peer_id: int) -> void:
	var player_ref: Variant = _player_nodes.get(peer_id)
	var player: Node2D = null
	if is_instance_valid(player_ref):
		player = player_ref as Node2D
	if is_instance_valid(player) and player != _local_player:
		player.queue_free()
	for minion in get_tree().get_nodes_in_group("minions"):
		if (
			not is_instance_valid(minion)
			or int(minion.get("owner_peer_id")) != peer_id
		):
			continue
		if minion.has_method("dissolve"):
			minion.dissolve()
		else:
			minion.queue_free()
	_player_nodes.erase(peer_id)
	_player_roles.erase(peer_id)
	_display_names.erase(peer_id)
	_lobby_peer_ids.erase(peer_id)
	_minion_commands_by_peer.erase(peer_id)
	_remote_inputs.erase(peer_id)
	_remote_input_times.erase(peer_id)
	_remote_input_sequences.erase(peer_id)
	_remote_position_targets.erase(peer_id)
	_player_position_sequences.erase(peer_id)
	_latest_player_position_sequences.erase(peer_id)
	_player_health.erase(peer_id)
	_health_versions.erase(peer_id)
	_tutorial_ready.erase(peer_id)
	_pause_requests.erase(peer_id)
	if _pending_pause_request == peer_id:
		_pending_pause_request = 0
		_pending_pause_request_action = ""
	roster_changed.emit()


func _on_connected_to_server() -> void:
	if not is_session_active:
		return
	_connection_timeout_remaining = 0.0
	_lobby_peer_ids = [1, multiplayer.get_unique_id()]
	_lobby_peer_ids.sort()
	roster_changed.emit()
	status_changed.emit("Connected to host.", false)
	_player_roles[multiplayer.get_unique_id()] = ROLE_DENDRITIC
	_set_display_name.rpc(GameManager.validate_player_name(GameManager.player_name))
	_request_player_role.rpc_id(1, ROLE_DENDRITIC)
	var err := get_tree().change_scene_to_file(LOBBY_SCENE)
	if err != OK:
		status_changed.emit("Could not open the multiplayer lobby (error %d)." % err, true)
		_clear_session()


func _on_connection_failed() -> void:
	if not is_session_active:
		return
	_clear_session()
	status_changed.emit(
		"Connection failed. Verify the PC's LAN IPv4 address, that both devices are on the same "
		+ "network, and that inbound UDP %d is allowed in Windows Firewall." % PORT,
		true
	)


func _on_server_disconnected() -> void:
	if not is_session_active:
		return
	_clear_session()
	_last_connection_error = "The host disconnected. Check that the PC host is still running."
	status_changed.emit(_last_connection_error, true)
	var err := get_tree().change_scene_to_file(MULTIPLAYER_MENU_SCENE)
	if err != OK:
		push_error("MultiplayerSession: Could not return to multiplayer menu (error %d)." % err)


@rpc("authority", "call_local", "reliable")
func _remove_player_proxy(peer_id: int) -> void:
	_forget_player(peer_id)
	_display_names.erase(peer_id)
	_player_roles.erase(peer_id)


@rpc("authority", "call_local", "reliable")
func _set_lobby_roster(peer_ids: PackedInt32Array) -> void:
	_lobby_peer_ids.clear()
	for peer_id in peer_ids:
		_lobby_peer_ids.append(int(peer_id))
	roster_changed.emit()


@rpc("authority", "call_local", "reliable")
func _begin_match(scene_path: String) -> void:
	if scene_path != MULTIPLAYER_ARENA_SCENE or not ResourceLoader.exists(MULTIPLAYER_ARENA_SCENE):
		status_changed.emit("The host selected an unavailable multiplayer arena.", true)
		return
	_match_started = true
	_match_ready = false
	get_tree().paused = true
	var err := get_tree().change_scene_to_file(scene_path)
	if err != OK:
		status_changed.emit("Could not load the match scene (error %d)." % err, true)


@rpc("any_peer", "call_remote", "unreliable_ordered", 0)
func _submit_player_input(
	peer_id: int,
	sequence: int,
	movement_input: Vector2
) -> void:
	if not is_session_active or not is_host or not _match_started:
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or sender_id != peer_id:
		return
	if not _player_nodes.has(sender_id):
		return
	if sequence <= int(_remote_input_sequences.get(sender_id, 0)):
		return
	if bool(get_player_health(sender_id).get("defeated", false)):
		return
	if not is_finite(movement_input.x) or not is_finite(movement_input.y):
		return
	if movement_input.length_squared() > 1.05:
		return

	_remote_inputs[sender_id] = movement_input.limit_length(1.0)
	_remote_input_times[sender_id] = Time.get_ticks_msec()
	_remote_input_sequences[sender_id] = sequence
	_record_network_packet(
		false,
		var_to_bytes([peer_id, sequence, movement_input]).size()
	)


@rpc("authority", "call_local", "unreliable_ordered", 0)
func _broadcast_player_position(
	peer_id: int,
	sequence: int,
	position: Vector2,
	player_visible: bool,
	cell_state: Dictionary
) -> void:
	if is_host:
		return
	if sequence <= int(_latest_player_position_sequences.get(peer_id, 0)):
		return

	var remote_player_ref: Variant = _player_nodes.get(peer_id)
	var remote_player: Node2D = null
	if is_instance_valid(remote_player_ref):
		remote_player = remote_player_ref as Node2D

	if not is_instance_valid(remote_player):
		return
	_latest_player_position_sequences[peer_id] = sequence
	_last_movement_received_msec = Time.get_ticks_msec()
	_record_network_packet(
		false,
		var_to_bytes([
			peer_id,
			sequence,
			position,
			player_visible,
			cell_state,
		]).size()
	)

	if peer_id == multiplayer.get_unique_id():
		_remote_position_targets.erase(peer_id)
		remote_player.global_position = position
	else:
		if not _remote_position_targets.has(peer_id):
			remote_player.global_position = position
		_remote_position_targets[peer_id] = position
	remote_player.visible = player_visible

	if get_player_role(peer_id) == ROLE_VIRUS:
		if remote_player.has_method("apply_network_cell_state"):
			remote_player.apply_network_cell_state(cell_state)


@rpc("any_peer", "call_remote", "reliable")
func _request_player_interaction(peer_id: int) -> void:
	if not is_host or multiplayer.get_remote_sender_id() != peer_id:
		return
	_handle_player_interaction(peer_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_minion_command(command: String) -> void:
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1:
		return
	_handle_minion_command_request(sender_id, command)


func _handle_minion_command_request(peer_id: int, command: String) -> bool:
	if (
		not is_session_active
		or not is_host
		or not _match_started
		or not _match_ready
		or _global_paused
		or not _match_result.is_empty()
		or command not in ["follow", "capture", "defend"]
		or String(_player_roles.get(peer_id, "")) != ROLE_VIRUS
	):
		return false

	var health_state := get_player_health(peer_id)
	if (
		not _player_health.has(peer_id)
		or bool(health_state.get("defeated", false))
		or int(health_state.get("health", 0)) <= 0
	):
		return false

	var player_ref: Variant = _player_nodes.get(peer_id)
	var player: Node2D = null
	if is_instance_valid(player_ref):
		player = player_ref as Node2D
	if (
		not is_instance_valid(player)
		or player.get("is_dead") == true
		or int(player.get("health")) <= 0
	):
		return false

	var capture_target: Node2D = null
	if command == "capture":
		if String(_minion_commands_by_peer.get(peer_id, "")) == "capture":
			capture_target = _get_current_minion_command_target(peer_id)
		if not is_instance_valid(capture_target):
			capture_target = _find_nearest_minion_command_target(player)
		if not is_instance_valid(capture_target):
			return false
	var activates_defend := (
		command == "defend"
		and String(_minion_commands_by_peer.get(peer_id, "")) != "defend"
	)
	_minion_commands_by_peer[peer_id] = command

	var command_mode: int
	match command:
		"follow":
			command_mode = 0
		"capture":
			command_mode = 1
		"defend":
			command_mode = 2

	var assigned_count := 0
	for node in get_tree().get_nodes_in_group("minions"):
		if (
			not is_instance_valid(node)
			or int(node.get("owner_peer_id")) != peer_id
			or node.get("dying") == true
			or node.get("being_engulfed") == true
			or node.get("dissolved") == true
			or not node.has_method("set_command")
		):
			continue

		if command == "capture":
			if node.get("command_mode") != 1 or node.get("capture_target") != capture_target:
				node.set_capture_target(capture_target)
		else:
			if node.get("command_mode") != command_mode:
				node.set_command(command_mode, player.global_position)
		assigned_count += 1

	if activates_defend:
		GameManager.log_gameplay(
			"[Minion Defense] DEFEND activated for owner peer %d; %d living owned minions."
			,
			[peer_id, assigned_count]
		)

	return true


func _get_current_minion_command_target(peer_id: int) -> Node2D:
	for node in get_tree().get_nodes_in_group("minions"):
		if (
			not is_instance_valid(node)
			or int(node.get("owner_peer_id")) != peer_id
			or node.get("command_mode") != 1
		):
			continue
		var target_safe_ref: Variant = node.get("capture_target")
		var target: Node2D = null
		if is_instance_valid(target_safe_ref):
			target = target_safe_ref as Node2D
		if (
			is_instance_valid(target)
			and target.get("defeated") != true
			and target.get("eliminated") != true
			and target.has_method("take_damage")
		):
			return target
	return null


func _find_nearest_minion_command_target(player: Node2D) -> Node2D:
	var nearest: Node2D = null
	var nearest_distance := INF
	for group_name in ["immune_cells", "nkt_cells", "dendritic_players"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if (
				not is_instance_valid(node)
				or not node is Node2D
				or node.get("defeated") == true
				or not node.has_method("take_damage")
			):
				continue

			var candidate := node as Node2D
			var distance := player.global_position.distance_to(candidate.global_position)
			if distance < nearest_distance:
				nearest = candidate
				nearest_distance = distance
	return nearest


func _handle_player_interaction(peer_id: int) -> void:
	if (
		not is_session_active
		or not is_host
		or not _match_started
		or not _match_ready
		or _global_paused
		or not _match_result.is_empty()
		or get_player_role(peer_id) != ROLE_VIRUS
	):
		return
	var player_ref: Variant = _player_nodes.get(peer_id)
	var player: Node2D = null
	if is_instance_valid(player_ref):
		player = player_ref as Node2D
	if not is_instance_valid(player) or player.get("is_dead") == true:
		return
	if player.has_method("perform_authoritative_interaction"):
		player.perform_authoritative_interaction()
	elif player.has_method("perform_context_interaction"):
		player.perform_context_interaction()


@rpc("authority", "call_local", "unreliable_ordered", 1)
func _broadcast_arena_snapshot(
	snapshot: Array[Dictionary],
	generation: int,
	batch_index: int,
	batch_count: int,
	lifecycle_sequence: int = 0
) -> void:
	if is_host:
		return
	if (
		generation <= _latest_applied_snapshot_generation
		or batch_count <= 0
		or batch_count > MAX_ARENA_SNAPSHOT_BATCHES
		or batch_index < 0
		or batch_index >= batch_count
	):
		return
	var payload_bytes := var_to_bytes([
		generation,
		batch_index,
		batch_count,
		lifecycle_sequence,
		snapshot,
	]).size()
	if payload_bytes + ARENA_SNAPSHOT_PROTOCOL_RESERVE >= 1392:
		return
	_record_network_packet(false, payload_bytes)
	_latest_received_snapshot_generation = maxi(
		_latest_received_snapshot_generation,
		generation
	)
	var staging_key := str(generation)
	var staged: Dictionary = _arena_snapshot_staging.get(staging_key, {})
	if staged.is_empty():
		staged = {
			"batch_count": batch_count,
			"lifecycle_sequence": lifecycle_sequence,
			"batches": {},
		}
	elif (
		int(staged.get("batch_count", 0)) != batch_count
		or int(staged.get("lifecycle_sequence", -1)) != lifecycle_sequence
	):
		_arena_snapshot_staging.erase(staging_key)
		return
	var staged_batches: Dictionary = staged["batches"]
	staged_batches[batch_index] = snapshot
	staged["batches"] = staged_batches
	_arena_snapshot_staging[staging_key] = staged
	while _arena_snapshot_staging.size() > 2:
		var oldest_generation := _latest_received_snapshot_generation
		for key in _arena_snapshot_staging.keys():
			oldest_generation = mini(oldest_generation, int(key))
		_arena_snapshot_staging.erase(str(oldest_generation))
	if staged_batches.size() != batch_count:
		return

	var complete_snapshot: Array[Dictionary] = []
	for index in range(batch_count):
		if not staged_batches.has(index):
			return
		for entity in staged_batches[index]:
			complete_snapshot.append(entity)
	if generation < _latest_received_snapshot_generation:
		_arena_snapshot_staging.erase(staging_key)
		return
	_latest_applied_snapshot_generation = generation
	for key in _arena_snapshot_staging.keys():
		if int(key) <= generation:
			_arena_snapshot_staging.erase(key)

	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return
	var current_paths: Dictionary = {}
	for entry in complete_snapshot:
		var entity_path := String(entry.get("path", ""))
		var sync_id := int(entry.get("sync_id", 0))
		if (
			sync_id > 0
			and lifecycle_sequence
			< int(_arena_entity_lifecycle_sequences.get(sync_id, 0))
		):
			current_paths[entity_path] = true
			_known_arena_snapshot_ids_by_path[entity_path] = sync_id
			continue
		var node := scene.get_node_or_null(NodePath(entity_path))
		var properties: Dictionary = entry.get("properties", {})
		if not is_instance_valid(node) and String(entry.get("scene", "")) == "res://scenes/minion.tscn":
			var network_id := int(properties.get("network_entity_id", 0))
			for minion in get_tree().get_nodes_in_group("network_minions"):
				if (
					is_instance_valid(minion)
					and int(minion.get("network_entity_id")) == network_id
				):
					node = minion
					break
		if not is_instance_valid(node) and String(entry.get("scene", "")) == "res://scenes/minion.tscn":
			var minion_scene := load("res://scenes/minion.tscn") as PackedScene
			if minion_scene != null:
				node = minion_scene.instantiate()
				node.name = String(entry.get("name", "Minion"))
				if _has_property(node, "owner_peer_id"):
					node.set("owner_peer_id", int(properties.get("owner_peer_id", -1)))
				if _has_property(node, "network_entity_id"):
					node.set("network_entity_id", int(properties.get("network_entity_id", 0)))
				scene.add_child(node)
				node.set_process(node.has_method("process_network_visuals"))
				node.set_physics_process(false)
		if not is_instance_valid(node) or not node is Node2D:
			node = _instantiate_arena_snapshot_entity(entry, scene)
		if not is_instance_valid(node):
			continue
		var snapshot_movement_sequence := int(
			entry.get("movement_sequence", 0)
		)
		var last_movement_sequence := int(
			_arena_entity_movement_sequences.get(sync_id, 0)
		)
		if (
			sync_id <= 0
			or snapshot_movement_sequence >= last_movement_sequence
		):
			node.global_position = entry.get("position", node.global_position)
			if sync_id > 0:
				_arena_entity_movement_sequences[sync_id] = (
					snapshot_movement_sequence
				)
		var snapshot_state_sequence := int(entry.get("state_sequence", 0))
		var last_state_sequence := int(
			_arena_entity_state_sequences.get(sync_id, 0)
		)
		if sync_id <= 0 or snapshot_state_sequence >= last_state_sequence:
			node.visible = bool(entry.get("visible", true))
			_apply_arena_entity_properties(node, properties, scene)
			if sync_id > 0:
				_arena_entity_state_sequences[sync_id] = snapshot_state_sequence
		if sync_id > 0:
			_arena_nodes_by_sync_id[sync_id] = node
			_arena_sync_id_by_instance[node.get_instance_id()] = sync_id
			_arena_entity_paths[sync_id] = entity_path
			_arena_entity_lifecycle_sequences[sync_id] = lifecycle_sequence
		current_paths[entity_path] = true
		_known_arena_snapshot_ids_by_path[entity_path] = sync_id

	for path in _known_arena_snapshot_paths.keys():
		if current_paths.has(path):
			continue
		var removed_sync_id := int(
			_known_arena_snapshot_ids_by_path.get(path, 0)
		)
		if (
			removed_sync_id > 0
			and lifecycle_sequence
			< int(
				_arena_entity_lifecycle_sequences.get(removed_sync_id, 0)
			)
		):
			current_paths[path] = true
			continue
		var removed_node := scene.get_node_or_null(NodePath(String(path)))
		if is_instance_valid(removed_node):
			removed_node.queue_free()
		if removed_sync_id > 0:
			var removed_sync_node := _get_arena_node(removed_sync_id)
			if is_instance_valid(removed_sync_node):
				_arena_sync_id_by_instance.erase(
					removed_sync_node.get_instance_id()
				)
			_arena_nodes_by_sync_id.erase(removed_sync_id)
			_arena_entity_paths.erase(removed_sync_id)
			_arena_movement_targets.erase(removed_sync_id)
			_arena_entity_movement_sequences.erase(removed_sync_id)
			_arena_entity_state_sequences.erase(removed_sync_id)
		_known_arena_snapshot_ids_by_path.erase(path)
		if removed_sync_id > 0:
			_arena_entity_lifecycle_sequences.erase(removed_sync_id)
	_known_arena_snapshot_paths = current_paths


func _instantiate_arena_snapshot_entity(
	entry: Dictionary,
	scene: Node
) -> Node2D:
	var scene_path := String(entry.get("scene", ""))
	if (
		not scene_path.begins_with("res://scenes/")
		or not ResourceLoader.exists(scene_path)
	):
		return null
	var packed_scene := load(scene_path) as PackedScene
	if packed_scene == null:
		push_error(
			"MultiplayerSession: Could not load recovery entity scene %s."
			% scene_path
		)
		return null
	var node := packed_scene.instantiate() as Node2D
	if not is_instance_valid(node):
		push_error(
			"MultiplayerSession: Recovery scene %s is not a Node2D."
			% scene_path
		)
		return null
	var entity_node_path := NodePath(String(entry.get("path", "")))
	var parent_names := PackedStringArray()
	for index in range(maxi(entity_node_path.get_name_count() - 1, 0)):
		parent_names.append(String(entity_node_path.get_name(index)))
	var parent := (
		scene.get_node_or_null(NodePath("/".join(parent_names)))
		if not parent_names.is_empty()
		else scene
	)
	if not is_instance_valid(parent):
		parent = scene
	node.name = String(entry.get("name", node.name))
	node.set_process(node.has_method("process_network_visuals"))
	node.set_physics_process(false)
	parent.add_child(node)
	return node


@rpc("any_peer", "call_remote", "reliable")
func _set_display_name(display_name: String) -> void:
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = multiplayer.get_unique_id()
	if sender_id < 1 or not _get_current_peer_ids().has(sender_id):
		return
	var validated: String = GameManager.validate_player_name(display_name)
	var previous_name := String(_display_names.get(sender_id, "")).strip_edges()
	if is_host:
		# A later registration must replace a fallback, never let a fallback replace it.
		if previous_name.is_empty() or previous_name == "Player":
			validated = _make_unique_display_name(validated, sender_id)
		else:
			validated = _make_unique_display_name(previous_name, sender_id)
	_display_names[sender_id] = validated
	if is_host:
		print("[Multiplayer] Registered display name peer=%d name='%s' (sender=%d)." % [sender_id, validated, multiplayer.get_remote_sender_id()])
		_broadcast_display_names.rpc(_display_names)
		status_changed.emit("%s joined the lobby." % validated, false)
	roster_changed.emit()


func _make_unique_display_name(base_name: String, peer_id: int) -> String:
	var existing_names: Array[String] = []
	for existing_peer in _display_names.keys():
		if int(existing_peer) == peer_id:
			continue
		var existing_name := String(_display_names.get(existing_peer, "")).strip_edges()
		if not existing_name.is_empty():
			existing_names.append(existing_name)
	var candidate := base_name
	var suffix := 2
	while candidate in existing_names:
		var suffix_text := " #%d" % suffix
		candidate = base_name.substr(0, maxi(1, 16 - suffix_text.length())) + suffix_text
		suffix += 1
	return candidate


@rpc("authority", "call_local", "reliable")
func _broadcast_display_names(names: Dictionary) -> void:
	for peer_id in names.keys():
		var incoming_name := String(names[peer_id]).strip_edges()
		var existing_name := String(_display_names.get(peer_id, "")).strip_edges()
		if incoming_name.is_empty() or incoming_name == "Player" and not existing_name.is_empty() and existing_name != "Player":
			continue
		_display_names[int(peer_id)] = incoming_name
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_player_role(role: String) -> void:
	if not is_host or _match_started:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or not [ROLE_VIRUS, ROLE_DENDRITIC].has(role):
		return
	_player_roles[sender_id] = role
	print("[Multiplayer] Registered role peer=%d role=%s." % [sender_id, role])
	_broadcast_player_roles.rpc(_player_roles)


@rpc("authority", "call_local", "reliable")
func _broadcast_player_roles(roles: Dictionary) -> void:
	for key in roles.keys():
		var peer_id := int(key)
		var role := String(roles[key])
		if role in [ROLE_VIRUS, ROLE_DENDRITIC]:
			_player_roles[peer_id] = role
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _report_tutorial_ready(peer_id: int) -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id != peer_id:
		return
	_tutorial_ready[peer_id] = true
	_evaluate_match_readiness()


func _evaluate_match_readiness() -> void:
	if not is_host:
		return
	var peers := _get_current_peer_ids()
	var all_ready := not peers.is_empty()
	for peer_id in peers:
		if not bool(_tutorial_ready.get(peer_id, false)):
			all_ready = false
			break
	_match_ready = all_ready
	_broadcast_match_readiness.rpc(_match_ready)


@rpc("authority", "call_local", "reliable")
func _broadcast_match_readiness(ready: bool) -> void:
	_match_ready = ready
	get_tree().paused = _global_paused if ready else true
	status_changed.emit("Match ready. Gameplay active." if ready else "Waiting for players.", false)


@rpc("any_peer", "call_remote", "reliable")
func _request_player_alert(peer_id: int) -> void:
	if not is_host or multiplayer.get_remote_sender_id() != peer_id:
		return
	_handle_player_alert_request(peer_id)


func _handle_player_alert_request(peer_id: int) -> void:
	if (
		not is_host
		or _global_paused
		or not _match_ready
		or get_player_role(peer_id) != ROLE_DENDRITIC
	):
		return
	var player_ref: Variant = _player_nodes.get(peer_id)
	var player: Node2D = null
	if is_instance_valid(player_ref):
		player = player_ref as Node2D
	if not is_instance_valid(player) or not player.has_method("activate_player_alert"):
		return
	player.activate_player_alert()


@rpc("authority", "call_local", "reliable")
func _broadcast_player_alert(peer_id: int, cooldown: float) -> void:
	var player_ref: Variant = _player_nodes.get(peer_id)
	var player: Node2D = null
	if is_instance_valid(player_ref):
		player = player_ref as Node2D
	if is_instance_valid(player) and player.has_method("apply_network_alert"):
		player.apply_network_alert(cooldown)


@rpc("authority", "call_local", "reliable")
func _broadcast_match_result(winning_role: String) -> void:
	if winning_role not in [ROLE_VIRUS, ROLE_DENDRITIC] or _match_result != "":
		return
	_match_result = winning_role
	get_tree().paused = true
	match_finished.emit(winning_role)


@rpc("any_peer", "call_remote", "reliable")
func _report_player_health(peer_id: int, health: int, max_health: int, defeated: bool, version: int = 0) -> void:
	push_warning("MultiplayerSession: Ignored client-authored health state from peer %d (version %d)." % [
		multiplayer.get_remote_sender_id(),
		version,
	])


@rpc("authority", "call_local", "reliable")
func _broadcast_player_health(peer_id: int, health: int, max_health: int, defeated: bool, version: int = 0) -> void:
	if version > 0 and version < int(_health_versions.get(peer_id, 0)):
		return
	if version > 0:
		_health_versions[peer_id] = version
	_player_health[peer_id] = {
		"health": maxi(health, 0),
		"max_health": maxi(max_health, 1),
		"defeated": defeated,
	}
	var player_ref: Variant = _player_nodes.get(peer_id)
	var player: Node2D = null
	if is_instance_valid(player_ref):
		player = player_ref as Node2D
	if is_instance_valid(player) and player.has_method("set_network_health_state"):
		player.set_network_health_state(
			maxi(health, 0),
			maxi(max_health, 1),
			defeated
		)
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_global_pause() -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1:
		return
	_pending_pause_request = sender_id
	_pending_pause_request_action = "pause"
	status_changed.emit("%s requested a match pause." % get_display_name(sender_id), false)


@rpc("any_peer", "call_remote", "reliable")
func _request_global_resume() -> void:
	if not is_host:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1:
		return
	_pending_pause_request = sender_id
	_pending_pause_request_action = "resume"
	status_changed.emit("%s requested match resume." % get_display_name(sender_id), false)


@rpc("authority", "call_local", "reliable")
func _apply_global_pause(paused: bool) -> void:
	_global_paused = paused
	get_tree().paused = paused or (is_session_active and not _match_ready)
	global_pause_changed.emit(paused)
	status_changed.emit(
		"MATCH PAUSED" if paused else "MATCH RESUMED",
		false
	)


@rpc("authority", "call_local", "reliable")
func _decline_pause_request(peer_id: int) -> void:
	status_changed.emit("The host declined the pause request.", true)


func sync_objective_progress(current: int, total: int) -> void:
	if not is_session_active or not is_host:
		return
	_receive_objective_progress.rpc(current, total)


@rpc("authority", "call_local", "reliable")
func _receive_objective_progress(current: int, total: int) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if is_instance_valid(hud) and hud.has_method("set_multiplayer_objective_progress"):
		hud.set_multiplayer_objective_progress(current, total)


func sync_cytokine_visual(origin: Vector2, count: int) -> void:
	if not is_session_active or not is_host:
		return
	_receive_cytokine_visual.rpc(origin, clampi(count, 1, 32))


@rpc("authority", "call_remote", "reliable")
func _receive_cytokine_visual(origin: Vector2, count: int) -> void:
	if not is_session_active or is_host:
		return
	var arena := get_tree().current_scene
	if not is_instance_valid(arena) or not arena.is_in_group("multiplayer_arena"):
		return
	var particle_script = load("res://scenes/cytokine_particle.gd")
	var visual_count := network_cytokine_visual_count(count)
	for i in range(visual_count):
		var particle := particle_script.new() as Node2D
		arena.add_child(particle)
		var angle := TAU * float(i) / float(visual_count)
		particle.call("setup_visual", origin, Vector2.RIGHT.rotated(angle))


func network_cytokine_visual_count(count: int, mobile: bool = OS.has_feature("mobile")) -> int:
	return clampi(count, 1, 12 if mobile else 20)


func sync_alert_signal_visual(origin: Vector2, destination: Vector2) -> void:
	if not is_session_active or not is_host:
		return
	_receive_alert_signal_visual.rpc(origin, destination)


@rpc("authority", "call_remote", "reliable")
func _receive_alert_signal_visual(origin: Vector2, destination: Vector2) -> void:
	if not is_session_active or is_host:
		return
	var arena := get_tree().current_scene
	if not is_instance_valid(arena) or not arena.is_in_group("multiplayer_arena"):
		return
	var signal_script = load("res://scenes/alert_signal.gd")
	var signal_node := signal_script.new() as Node2D
	arena.add_child(signal_node)
	signal_node.call("setup", origin, destination)


func sync_antibody_visual(projectile: Area2D, origin: Vector2, direction: Vector2, shot_speed: float) -> void:
	if not is_session_active or not is_host:
		return
	var projectile_id: int = projectile.get_instance_id()
	projectile.set("network_projectile_id", projectile_id)
	_receive_antibody_visual.rpc(projectile_id, origin, direction, shot_speed)


@rpc("authority", "call_remote", "reliable")
func _receive_antibody_visual(projectile_id: int, origin: Vector2, direction: Vector2, shot_speed: float) -> void:
	if not is_session_active or is_host:
		return

	var arena := get_tree().current_scene
	if not is_instance_valid(arena) or not arena.is_in_group("multiplayer_arena"):
		return

	var projectile_scene := load("res://scenes/antibody_projectile.tscn") as PackedScene
	if projectile_scene == null:
		return

	var projectile := projectile_scene.instantiate() as Area2D
	projectile.set("visual_only", true)
	projectile.set("network_projectile_id", projectile_id)
	projectile.monitoring = false
	projectile.monitorable = false
	projectile.collision_layer = 0
	projectile.collision_mask = 0
	arena.add_child(projectile)
	projectile.call("setup_network_visual", origin, direction, shot_speed)


func sync_antibody_removal(projectile_id: int) -> void:
	if not is_session_active or not is_host:
		return

	_receive_antibody_removal.rpc(projectile_id)


@rpc("authority", "call_remote", "reliable")
func _receive_antibody_removal(projectile_id: int) -> void:
	if not is_session_active or is_host:
		return

	for projectile in get_tree().get_nodes_in_group("antibody_projectiles"):
		if not is_instance_valid(projectile):
			continue

		if int(projectile.get("network_projectile_id")) == projectile_id:
			projectile.queue_free()
			return
