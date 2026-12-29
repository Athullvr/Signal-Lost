extends Node

signal changed
signal snapshot_received(tick: int)
signal session_ended(reason: String)
signal remote_left(id: int)
signal hunter_changed(kind: String, snapped: Array)
signal complete_changed(kind: String)
signal discovery_changed

const Environments = preload("res://gameplay/environment_registry.gd")
const Maze = preload("res://gameplay/maze.gd")
const RoundState = preload("res://gameplay/round_state.gd")
const Arena = preload("res://gameplay/arena.gd")
const Protocol = preload("res://networking/protocol.gd")
const Telemetry = preload("res://networking/telemetry.gd")
const LanDiscovery = preload("res://networking/lan_discovery.gd")
const Endpoint = preload("res://networking/endpoint.gd")
const ConnectionDiagnostics = preload("res://networking/connection_diagnostics.gd")
# RPC channels 1-3 (input, snapshot, control) plus SceneMultiplayer's two system channels.
const GAME_CHANNELS := 3
const ENET_CHANNELS := GAME_CHANNELS + 2
const SignalRound = preload("res://gameplay/signal_round.gd")

# Only the historical benchmark opts in to the v1 arena path.
var arena_mode := false
var hunter_mode := false
var complete_mode := false
# Set only by local development fixtures. The production UI never opts in.
var allow_environment_previews := false
var _selected_environment := Environments.DEFAULT
const Hunter = preload("res://gameplay/hunter_round.gd")
var hunter: Hunter
var hunter_ready := false
var hunter_position := Vector2.ZERO
var hunter_rows := {}
var hunter_holds := {}
var hunter_watermark := 0
var interact := false
var flashlight := false
var signal_round: SignalRound
var complete_ready := false
var complete_summary := {}
var map_revision := 0
var map_digest_current := ""
var descriptor_digest := ""
var door_recovery_frozen := false
var _descriptor := {}
var _awaiting_door_ack := {}
var _pending_complete_checkpoint: Array = []
var _future_pose := PackedByteArray()
var _gap_since := -1
var _last_recovery := -1000
var _recovery_requests := {}
var _intent_sequences := {}
var world: Maze
var round_state := RoundState.new()
var initialization_ms := RoundState.INITIALIZATION_MS
var countdown_ms := RoundState.COUNTDOWN_MS
var active_ms := RoundState.ACTIVE_MS

var simulation_hz := 60
var input_hz := 30
var snapshot_hz := 20
# Experiment switch: host and clients must match, or they cannot connect.
var enet_compression := true # complete mode only; lossless
var compact_snapshots := false # complete mode only; host and clients must match
var input_suppression := true # send unchanged input at KEEPALIVE_HZ instead of input_hz
# Well inside the host's 0.25 s intent expiry, with one lost packet to spare.
const KEEPALIVE_HZ := 10
const CHANGE_REPEATS := 2
var _sent_intent := []
var _repeats := 0
var _quiet_slots := 0
var peer: ENetMultiplayerPeer
var hosting := false
var admitted := false
var playing := false
var development := false
var status := "Choose Host or Join."
var local_id := 0
var roster := {}
var positions := {}
var acks := {}
var tick := 0
var moves_enabled := true
var direction := Vector2.ZERO
var sprint := false
var telemetry := Telemetry.new()
var discovery_enabled := false
var discovery: LanDiscovery = LanDiscovery.new()
var _host_port := 31853
var _host_loopback := false
var connection_stage := ConnectionDiagnostics.Stage.IDLE
var last_diagnostic := {}
var _connect_started_ms := 0
var _host_bind_address := ""
var _host_bind_ok := false
var _join_is_tailscale := false
var _last_iface_poll_ms := 0
var _iface_snapshot := PackedStringArray()

var _map_digest := ""
var _awaiting_map := {}
var _name := ""
var _pending := {}
var _intents := {}
var _revision := 0
var _input_sequence := 0
var _snapshot_sequence := 0
var _input_clock := 0
var _snapshot_clock := 0
var _join_deadline := 0

func _ready() -> void:
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(func():
		if peer != null:
			var elapsed := Time.get_ticks_msec() - _connect_started_ms if _connect_started_ms > 0 else 0
			last_diagnostic = ConnectionDiagnostics.build(
				ConnectionDiagnostics.Stage.FAILED,
				ConnectionDiagnostics.Category.TRANSPORT_INIT_FAILED,
				"Connection failed before lobby handshake completed.",
				false,
				elapsed,
				"enet_connection_failed",
				"",
				_join_is_tailscale
			)
			connection_stage = ConnectionDiagnostics.Stage.FAILED
			leave("Connection failed before lobby handshake completed.", true))
	multiplayer.server_disconnected.connect(func():
		if peer != null:
			last_diagnostic = ConnectionDiagnostics.build(
				ConnectionDiagnostics.Stage.FAILED,
				ConnectionDiagnostics.Category.UNEXPECTED_DISCONNECT,
				"Host disconnected.",
				true,
				0,
				"server_disconnected"
			)
			connection_stage = ConnectionDiagnostics.Stage.FAILED
			leave("Host disconnected.", true))
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	changed.connect(_sync_discovery)

func _exit_tree() -> void:
	discovery.shutdown()

func host_game(player_name: String, bind_address: String, port: int, allow_small: bool) -> bool:
	if peer != null or not _valid_settings(player_name, bind_address, port):
		return false
	var next := ENetMultiplayerPeer.new()
	next.set_bind_ip(bind_address)
	# Leave create_server's channel argument unset: Godot 4.7.2 forwards it to ENet as the
	# inbound bandwidth (5 B/s), not as a channel limit. channel_limit() sets the limit.
	var error := next.create_server(port, Protocol.CAPACITY - 1)
	if error != OK:
		var msg := "Cannot host on %s:%d (%s). Check the bind address or choose a free port." % [bind_address, port, error_string(error)]
		connection_stage = ConnectionDiagnostics.Stage.FAILED
		_host_bind_ok = false
		last_diagnostic = ConnectionDiagnostics.build(
			ConnectionDiagnostics.Stage.FAILED,
			ConnectionDiagnostics.Category.HOST_BIND_FAILED,
			msg,
			true,
			0,
			"create_server -> %s" % error_string(error)
		)
		_error(msg)
		return false
	next.host.channel_limit(ENET_CHANNELS)
	_reset()
	if enet_compression and complete_mode:
		next.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	hosting = true
	admitted = true
	development = allow_small
	local_id = 1
	roster[1] = player_name.strip_edges()
	_host_port = port
	_host_bind_address = bind_address
	_host_bind_ok = true
	_host_loopback = bind_address.begins_with("127.") or bind_address == "::1"
	_iface_snapshot = IP.get_local_addresses()
	connection_stage = ConnectionDiagnostics.Stage.CONNECTED
	last_diagnostic = {}
	status = "Hosting on UDP port %d." % port
	peer = next
	multiplayer.multiplayer_peer = peer
	if discovery_enabled and not allow_small and not _host_loopback:
		discovery.enabled = true
		if not discovery.start_host(_discovery_metadata()) and not discovery.host_error().is_empty():
			last_diagnostic = ConnectionDiagnostics.build(
				ConnectionDiagnostics.Stage.CONNECTED,
				ConnectionDiagnostics.Category.DISCOVERY_BIND_FAILED,
				discovery.host_error(),
				true,
				0,
				"discovery_bind(%d)" % discovery.discovery_port
			)
	changed.emit()
	return true

func join_endpoint(player_name: String, raw_endpoint: String, default_port := 31853, separate_port := -1) -> bool:
	connection_stage = ConnectionDiagnostics.Stage.VALIDATING_ENDPOINT
	var parsed := Endpoint.parse(raw_endpoint, default_port, separate_port)
	if not parsed.ok:
		var err := str(parsed.error)
		connection_stage = ConnectionDiagnostics.Stage.FAILED
		last_diagnostic = ConnectionDiagnostics.build(
			ConnectionDiagnostics.Stage.FAILED,
			ConnectionDiagnostics.classify_parser_error(err),
			err,
			true,
			0,
			"endpoint_parse"
		)
		_error(err)
		return false
	return join_game(player_name, str(parsed.ip), int(parsed.port))

func join_game(player_name: String, address: String, port: int) -> bool:
	if peer != null:
		return false
	connection_stage = ConnectionDiagnostics.Stage.VALIDATING_ENDPOINT
	if not _valid_settings(player_name, address, port):
		return false
	discovery.stop_scan()
	var next := ENetMultiplayerPeer.new()
	var started_ms := Time.get_ticks_msec()
	var error := next.create_client(address, port, GAME_CHANNELS)
	if error != OK:
		var msg := "Cannot connect to %s:%d (%s)." % [address, port, error_string(error)]
		connection_stage = ConnectionDiagnostics.Stage.FAILED
		last_diagnostic = ConnectionDiagnostics.build(
			ConnectionDiagnostics.Stage.FAILED,
			ConnectionDiagnostics.Category.TRANSPORT_INIT_FAILED,
			msg,
			true,
			Time.get_ticks_msec() - started_ms,
			"create_client -> %s" % error_string(error)
		)
		_error(msg)
		return false
	if enet_compression and complete_mode:
		next.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	_reset()
	_name = player_name.strip_edges()
	_connect_started_ms = started_ms
	_join_is_tailscale = address.begins_with("100.")
	_iface_snapshot = IP.get_local_addresses()
	connection_stage = ConnectionDiagnostics.Stage.CONNECTING_TRANSPORT
	last_diagnostic = {}
	status = "Connecting to %s:%d…" % [address, port]
	_join_deadline = Time.get_ticks_msec() + 6000
	peer = next
	multiplayer.multiplayer_peer = peer
	changed.emit()
	return true

func protocol_label() -> String:
	var ver := _wire_version()
	if compact_snapshots:
		return "Protocol v%d (Compact candidate)" % ver
	if not enet_compression and not input_suppression:
		return "Protocol v%d (Reference)" % ver
	return "Protocol v%d (Lossless default)" % ver

func _valid_settings(player_name: String, address: String, port: int) -> bool:
	var clean_name := player_name.strip_edges()
	var clean_addr := address.strip_edges()
	if not valid_name(clean_name):
		var msg := "Enter a 1–24 character player name, an IP address, and a port from 1 to 65535."
		connection_stage = ConnectionDiagnostics.Stage.FAILED
		last_diagnostic = ConnectionDiagnostics.build(ConnectionDiagnostics.Stage.FAILED, ConnectionDiagnostics.Category.INVALID_ENDPOINT, msg, true)
		_error(msg)
		return false
	if not clean_addr.is_valid_ip_address():
		var msg := "Enter a valid host IP address (IPv4/IPv6, e.g. 192.168.1.24) and UDP port 1 to 65535."
		connection_stage = ConnectionDiagnostics.Stage.FAILED
		last_diagnostic = ConnectionDiagnostics.build(ConnectionDiagnostics.Stage.FAILED, ConnectionDiagnostics.Category.INVALID_ENDPOINT, msg, true)
		_error(msg)
		return false
	if port < 1 or port > 65535:
		var msg := "Enter a 1–24 character name, an IP address, and a UDP port from 1 to 65535."
		connection_stage = ConnectionDiagnostics.Stage.FAILED
		last_diagnostic = ConnectionDiagnostics.build(ConnectionDiagnostics.Stage.FAILED, ConnectionDiagnostics.Category.INVALID_ENDPOINT, msg, true)
		_error(msg)
		return false
	return true

static func valid_name(value: String) -> bool:
	if value.is_empty() or value.length() > 24:
		return false
	for index in range(value.length()):
		if value.unicode_at(index) < 32 or value.unicode_at(index) == 127:
			return false
	return true

func _reset() -> void:
	_selected_environment = Environments.DEFAULT
	round_state = RoundState.new()
	_clear_round()
	roster.clear()
	_pending.clear()
	hosting = false
	admitted = false
	development = false
	local_id = 0
	_revision = 0
	_join_deadline = 0
	_host_bind_ok = false
	_host_bind_address = ""

func leave(reason := "Disconnected.", failed := false) -> void:
	if failed:
		telemetry.errors.append(reason)
	elif reason == "Connection canceled.":
		connection_stage = ConnectionDiagnostics.Stage.CANCELLED
		last_diagnostic = ConnectionDiagnostics.build(
			ConnectionDiagnostics.Stage.CANCELLED,
			ConnectionDiagnostics.Category.USER_CANCELLED,
			reason,
			true,
			Time.get_ticks_msec() - _connect_started_ms if _connect_started_ms > 0 else 0
		)
	else:
		connection_stage = ConnectionDiagnostics.Stage.IDLE
		last_diagnostic = {}
	discovery.shutdown()
	var old := peer
	peer = null
	if old != null:
		multiplayer.multiplayer_peer = null
		old.close()
	_reset()
	_connect_started_ms = 0
	status = reason
	changed.emit()
	session_ended.emit(reason)

func minimum_players() -> int:
	return 1 if development else 2

func can_start() -> bool:
	return hosting and not playing and round_state.phase == RoundState.Phase.LOBBY and _pending.is_empty() \
		and roster.size() >= minimum_players() and roster.size() <= Protocol.CAPACITY

func environment_id() -> int:
	return int(world.config.theme) if world != null else _selected_environment

func select_environment(id: int) -> bool:
	if not hosting or not complete_mode or arena_mode or round_state.phase != RoundState.Phase.LOBBY \
			or not _environment_available(id):
		return false
	if _selected_environment != id:
		_selected_environment = id
		# Lobby only and on change: the choice itself, never any asset or geometry.
		_broadcast_control(["environment", id])
		changed.emit()
	return true

# Guests mirror the host's lobby choice. World init stays authoritative.
func _accept_environment(message: Array) -> void:
	if (not admitted or not complete_mode or round_state.phase != RoundState.Phase.LOBBY
			or message.size() != 2 or not message[1] is int or Environments.profile(message[1]) == null):
		return
	_selected_environment = message[1]
	changed.emit()

func _environment_available(id: int) -> bool:
	return id == Environments.DEFAULT or (complete_mode and Environments.allows(id, allow_environment_previews))

func start_game(map_seed: int = -1) -> bool:
	if not can_start():
		return false
	if not arena_mode:
		return _start_world(randi() if map_seed == -1 else map_seed)
	var ids := roster.keys()
	ids.sort()
	for index in range(ids.size()):
		positions[ids[index]] = Arena.spawn(index)
	playing = true
	status = "Arena running."
	peer.refuse_new_connections = true
	_publish_roster()
	return true

func _clear_round() -> void:
	hunter = null
	hunter_ready = false
	hunter_position = Vector2.ZERO
	hunter_rows.clear()
	hunter_holds.clear()
	hunter_watermark = 0
	interact = false
	flashlight = false
	signal_round = null
	complete_ready = false
	complete_summary.clear()
	map_revision = 0
	map_digest_current = ""
	descriptor_digest = ""
	door_recovery_frozen = false
	_descriptor.clear()
	_awaiting_door_ack.clear()
	_pending_complete_checkpoint.clear()
	_future_pose.clear()
	_gap_since = -1
	_last_recovery = -1000
	_recovery_requests.clear()
	_intent_sequences.clear()
	world = null
	_map_digest = ""
	_awaiting_map.clear()
	positions.clear()
	acks.clear()
	_intents.clear()
	playing = false
	tick = 0
	_input_sequence = 0
	_sent_intent = []
	_snapshot_sequence = 0
	_input_clock = 0
	_snapshot_clock = 0
	direction = Vector2.ZERO
	sprint = false
	moves_enabled = true

func _start_world(map_seed: int) -> bool:
	if not _environment_available(_selected_environment):
		_error("The selected environment is unavailable.")
		return false
	var settings := Maze.defaults(roster.size(), _selected_environment)
	world = Maze.generate(map_seed, Maze.VERSION, settings)
	if world == null:
		_error("No valid environment layout was generated. Try starting again.")
		return false
	var id := round_state.id + 1
	if not round_state.begin(id, Time.get_ticks_msec(), initialization_ms):
		_clear_round()
		_error("Round identifier exhausted. Reopen the lobby.")
		return false
	_map_digest = world.digest()
	map_digest_current = _map_digest
	map_revision = 0
	var world_msg := ["world", id, Maze.VERSION, map_seed, settings, _map_digest, {}]
	if complete_mode:
		_descriptor = SignalRound.build_descriptor(world)
		if not SignalRound.validate_descriptor(world, _descriptor):
			_clear_round()
			_error("Environment descriptor validation failed. Try starting again.")
			return false
		descriptor_digest = SignalRound.descriptor_digest(_descriptor, _map_digest)
		world_msg.append(SignalRound.pack_descriptor(_descriptor))
	var assignments := {}
	var ids := roster.keys()
	ids.sort()
	for slot in range(ids.size()):
		var player: int = ids[slot]
		assignments[player] = world.spawns[slot]
		positions[player] = world.center(world.spawns[slot])
		if player != 1:
			_awaiting_map[player] = true
	world_msg[6] = assignments
	_lock_roster(true)
	status = "Verifying environment layout…"
	_broadcast_control(world_msg)
	changed.emit()
	_try_countdown(Time.get_ticks_msec())
	return true

func _lock_roster(locked: bool) -> void:
	if peer != null:
		peer.refuse_new_connections = locked

func _try_countdown(now_ms: int) -> void:
	if round_state.phase == RoundState.Phase.WORLD_INITIALIZATION and _awaiting_map.is_empty():
		if complete_mode:
			hunter = Hunter.new(world, roster, simulation_hz)
			signal_round = SignalRound.new(world, roster, simulation_hz, round_state.id, _descriptor, _map_digest, now_ms)
			hunter_ready = true
			complete_ready = true
			_sync_hunter_host(now_ms)
			_broadcast_control(_complete_checkpoint(now_ms, true))
		elif hunter_mode:
			hunter = Hunter.new(world, roster, simulation_hz)
			hunter_ready = true
			_sync_hunter_host(now_ms)
			_broadcast_control(_hunter_checkpoint(now_ms))
		_host_phase(RoundState.Phase.COUNTDOWN, now_ms, countdown_ms, "Round starts shortly.")

func _advance_round(now_ms: int) -> void:
	if not hosting or arena_mode or round_state.remaining_ms(now_ms) > 0:
		return
	match round_state.phase:
		RoundState.Phase.WORLD_INITIALIZATION:
			_return_round("Map verification timed out.", now_ms)
		RoundState.Phase.COUNTDOWN:
			if signal_round != null:
				signal_round.start_active(now_ms)
			_host_phase(RoundState.Phase.ACTIVE, now_ms, active_ms, "Explore and recover the signal.")
			if playing:
				_publish_roster()
		RoundState.Phase.ACTIVE:
			finish_round(RoundState.Outcome.TIME_EXPIRED, "Time expired.", now_ms)

func finish_round(result: RoundState.Outcome, reason: String, now_ms: int = Time.get_ticks_msec()) -> bool:
	if not hosting or round_state.phase != RoundState.Phase.ACTIVE:
		return false
	var final_result := result
	if hunter != null:
		if result == RoundState.Outcome.TIME_EXPIRED:
			hunter.expire_round(now_ms)
			if signal_round != null:
				for id: int in signal_round.lamps:
					signal_round.force_lamp_off(id, now_ms, tick, true)
				signal_round.gate_holds.clear()
		if signal_round != null:
			var escaped := 0
			for row: Array in hunter.rows.values():
				if row[0] == Hunter.Status.ESCAPED:
					escaped += 1
			if result == RoundState.Outcome.TIME_EXPIRED:
				final_result = RoundState.Outcome.PARTIAL_ESCAPE if escaped > 0 else RoundState.Outcome.TIME_EXPIRED
			else:
				final_result = hunter.outcome() if hunter.outcome() != RoundState.Outcome.NONE else result
			signal_round.blackout_active = false
			signal_round.blackout_end_ms = 0
			complete_summary = signal_round.build_summary(hunter, final_result, reason, now_ms)
			hunter_watermark += 1
			_sync_hunter_host(now_ms)
			_broadcast_control(_complete_checkpoint(now_ms, true, complete_summary))
		else:
			hunter_watermark += 1
			_sync_hunter_host(now_ms)
			_broadcast_control(_hunter_checkpoint(now_ms))
	if not _host_phase(RoundState.Phase.ROUND_ENDED, now_ms, 0, reason, final_result):
		return false
	_publish_roster()
	return true

func return_to_lobby() -> bool:
	if not hosting or round_state.phase != RoundState.Phase.ROUND_ENDED:
		return false
	_return_round("Returned to lobby.", Time.get_ticks_msec())
	return true

func _return_round(reason: String, now_ms: int) -> void:
	if _host_phase(RoundState.Phase.RETURN_TO_LOBBY, now_ms, 0, reason):
		_host_phase(RoundState.Phase.LOBBY, now_ms, 0, reason)
		_lock_roster(false)
		_publish_roster()

func _host_phase(next: RoundState.Phase, now_ms: int, duration: int, reason: String,
		result: RoundState.Outcome = RoundState.Outcome.NONE) -> bool:
	if not round_state.transition(round_state.id, next, now_ms, duration, result):
		return false
	_broadcast_control(["phase", round_state.id, next, duration, result, reason])
	_apply_phase(reason)
	return true

func _apply_phase(reason: String) -> void:
	status = reason
	playing = round_state.phase == RoundState.Phase.ACTIVE
	if round_state.phase == RoundState.Phase.RETURN_TO_LOBBY:
		_clear_round()
	changed.emit()

func _accept_world(message: Array) -> void:
	var expected_size := 8 if complete_mode else 7
	if (not admitted or message.size() != expected_size or not message[1] is int
			or not round_state.begin(message[1], Time.get_ticks_msec(), initialization_ms)):
		return
	status = "Reconstructing environment…"
	var error := ""
	var ack_digest := ""
	if message[2] is int and message[3] is int and message[4] is Dictionary:
		var id: Variant = message[4].get("theme")
		if id is int and not _environment_available(id):
			error = "Unsupported environment. Confirm both players use a compatible build."
		else:
			world = Maze.generate(message[3], message[2], message[4])
	if world == null:
		if error.is_empty():
			error = "Invalid or incompatible map configuration."
	elif not message[5] is String or world.digest() != message[5]:
		error = "Map digest mismatch."
	elif not message[6] is Dictionary or not _apply_assignments(message[6]):
		error = "Invalid player spawn assignments."
	elif complete_mode:
		var desc := SignalRound.unpack_descriptor(world, message[7])
		if desc.is_empty():
			error = "Invalid laboratory descriptor."
		else:
			_descriptor = desc
			_map_digest = message[5]
			map_digest_current = _map_digest
			map_revision = 0
			descriptor_digest = SignalRound.descriptor_digest(desc, _map_digest)
			ack_digest = descriptor_digest
	else:
		ack_digest = message[5]
	if not error.is_empty():
		world = null
		status = error
	else:
		_selected_environment = int(world.config.theme)
	_send_control(1, ["map_ready", round_state.id, ack_digest if error.is_empty() else "", error])
	changed.emit()

func _apply_assignments(assignments: Dictionary) -> bool:
	if assignments.size() != roster.size() or world.spawns.size() != roster.size():
		return false
	var seen := {}
	for id in roster:
		var cell: Variant = assignments.get(id)
		if not cell is int or not world.spawns.has(cell) or seen.has(cell):
			return false
		seen[cell] = true
	for id in roster:
		positions[id] = world.center(assignments[id])
	return true

func _accept_map_ack(sender: int, message: Array, now_ms: int) -> void:
	if (round_state.phase != RoundState.Phase.WORLD_INITIALIZATION or not _awaiting_map.has(sender)
			or message.size() != 4 or not message[1] is int or message[1] != round_state.id):
		return
	var expected_digest := descriptor_digest if complete_mode else _map_digest
	if round_state.remaining_ms(now_ms) == 0:
		_return_round("Map verification timed out.", now_ms)
	elif message[2] != expected_digest or message[3] != "":
		var reason := "Peer failed map verification."
		if message[3] in ["Invalid or incompatible map configuration.", "Invalid player spawn assignments.", "Map digest mismatch.", "Invalid laboratory descriptor.", "Unsupported environment. Confirm both players use a compatible build."]:
			reason = message[3]
		_return_round(reason, now_ms)
	else:
		_awaiting_map.erase(sender)
		_try_countdown(now_ms)

func _accept_phase(message: Array) -> void:
	if (message.size() != 6 or not message[1] is int or not message[2] is int
			or not message[3] is int or not message[4] is int or not message[5] is String):
		return
	if message[2] in [RoundState.Phase.COUNTDOWN, RoundState.Phase.ACTIVE] and (world == null or (complete_mode and not complete_ready) or (hunter_mode and not hunter_ready)):
		return
	var now := Time.get_ticks_msec()
	# Estimate the send time with the existing ENet RTT. The host alone transitions phases.
	if message[3] > 0 and peer != null:
		var host_connection := peer.get_peer(1)
		if host_connection != null:
			var rtt := host_connection.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
			now -= clampi(roundi(rtt * 0.5), 0, 500)
	if round_state.transition(message[1], message[2], now, message[3], message[4]):
		_apply_phase(message[5])

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if discovery_enabled:
		discovery.enabled = true
		if hosting and discovery.host_active():
			discovery.poll_host(now)
		elif peer == null and discovery.scanning():
			if discovery.poll_scan(now):
				discovery_changed.emit()
	if peer == null:
		return
	if not admitted and now >= _join_deadline:
		var elapsed := now - _connect_started_ms if _connect_started_ms > 0 else 6000
		last_diagnostic = ConnectionDiagnostics.build(
			ConnectionDiagnostics.Stage.FAILED,
			ConnectionDiagnostics.Category.CONNECTION_TIMEOUT,
			"Join timed out — no reply from host within 6 s.",
			false,
			elapsed,
			"join_deadline_expired",
			"",
			_join_is_tailscale
		)
		connection_stage = ConnectionDiagnostics.Stage.FAILED
		leave("Join timed out — no reply from host. Confirm the host IP, UDP port, lobby state, or firewall rules.", true)
		return
	if now - _last_iface_poll_ms >= 2000 and (hosting or not admitted):
		_last_iface_poll_ms = now
		var current_ifaces := IP.get_local_addresses()
		if not _iface_snapshot.is_empty() and current_ifaces != _iface_snapshot:
			_iface_snapshot = current_ifaces
			last_diagnostic = ConnectionDiagnostics.build(
				connection_stage,
				ConnectionDiagnostics.Category.INTERFACE_CHANGED,
				"Local network interfaces changed.",
				true,
				0,
				"ip_list_changed"
			)
			changed.emit()
	if hosting:
		_advance_round(now)
		for id in _pending.keys():
			if now >= _pending[id]:
				_pending.erase(id)
				peer.disconnect_peer(id, true)
				changed.emit()
		if signal_round != null and playing:
			for id: int in _awaiting_door_ack.keys():
				var track: Dictionary = _awaiting_door_ack[id]
				var age := now - int(track.sent_ms)
				if age >= SignalRound.DOOR_ACK_TIMEOUT_MS:
					_awaiting_door_ack.erase(id)
					if peer != null and roster.has(id):
						peer.disconnect_peer(id, true)
				elif age >= SignalRound.DOOR_ACK_RESEND_MS and not track.resent:
					track.resent = true
					_send_control(id, _complete_checkpoint(now, false))
	if not hosting and (playing or round_state.phase == RoundState.Phase.ROUND_ENDED) and _gap_since >= 0 and now - _gap_since >= 250 and now - _last_recovery >= 1000:
		_last_recovery = now
		if telemetry.active:
			telemetry.complete_recovery_requests += 1
		if complete_mode:
			_send_control(1, ["complete_recover", round_state.id, hunter_watermark, map_revision])
		else:
			_send_control(1, ["hunter_recover", round_state.id])
	var remote_ids: Array[int] = []
	if telemetry.active:
		if hosting:
			for id in roster:
				if id != local_id:
					remote_ids.append(id)
		elif admitted:
			remote_ids.append(1)
		telemetry.sample_peers(peer, remote_ids)

func _physics_process(_delta: float) -> void:
	if not playing:
		return
	if hosting:
		_server_tick()
	else:
		_input_clock += input_hz
		if _input_clock >= simulation_hz:
			_input_clock -= simulation_hz
			var intent := [direction, sprint, hunter_mode and interact, complete_mode and flashlight]
			var changed_intent := intent != _sent_intent
			if not _input_due(changed_intent):
				return
			_sent_intent = intent
			_input_sequence += 1
			var data := _input_packet()
			if rpc_id(1, &"_receive_input", data) == OK:
				telemetry.account("upload", data.size())
				if telemetry.active:
					telemetry.input_count += 1
					telemetry.input_sent(_input_sequence, changed_intent)

# A change is sent at once and repeated to cover loss; otherwise only keepalives.
func _input_due(changed_intent: bool) -> bool:
	if not input_suppression or not complete_mode:
		return true
	if changed_intent:
		_repeats = CHANGE_REPEATS
	elif _repeats > 0:
		_repeats -= 1
	elif _quiet_slots + 1 < maxi(1, input_hz / KEEPALIVE_HZ):
		_quiet_slots += 1
		return false
	_quiet_slots = 0
	return true

func flush_stop_intent() -> void:
	direction = Vector2.ZERO
	sprint = false
	interact = false
	if not playing or hosting or peer == null:
		return
	var intent := [Vector2.ZERO, false, false, complete_mode and flashlight]
	if intent == _sent_intent:
		return
	_sent_intent = intent
	_repeats = CHANGE_REPEATS
	_quiet_slots = 0
	_input_sequence += 1
	var data := _input_packet()
	if rpc_id(1, &"_receive_input", data) == OK:
		telemetry.account("upload", data.size())
		if telemetry.active:
			telemetry.input_count += 1
			telemetry.input_sent(_input_sequence, true)

func _server_tick() -> void:
	var now := Time.get_ticks_msec()
	if hunter != null and round_state.remaining_ms(now) == 0:
		_advance_round(now)
		return
	var started := Time.get_ticks_usec() if telemetry.active else 0
	tick += 1
	_input_sequence += 1
	_accept_intent(1, _input_packet())
	var held := {}
	var exit_eligible_at_start := {}
	var newly_escaped: Array[int] = []
	if signal_round != null and signal_round.exit_unlocked:
		for id in positions:
			if hunter.active(id) and signal_round.exit_in_range(id, positions, hunter.nav):
				exit_eligible_at_start[id] = true
	if moves_enabled:
		for id in positions:
			var intent: Dictionary = _intents.get(id, {})
			if not intent.is_empty() and tick - int(intent.tick) <= ceili(simulation_hz * 0.25):
				if hunter != null:
					if not hunter.active(id):
						continue
					if intent.interact:
						held[id] = true
				var before: Vector2 = positions[id]
				if world == null:
					positions[id] = Arena.move(positions[id], intent.direction, intent.sprint, 1.0 / simulation_hz)
				else:
					positions[id] = world.move(positions[id], intent.direction, intent.sprint, 1.0 / simulation_hz)
				if telemetry.active and id != 1 and acks.get(id, 0) != intent.sequence:
					telemetry.host_applied(id, intent.sequence)
				acks[id] = intent.sequence
				if hunter != null and intent.sprint:
					hunter.sprint_step(id, positions[id], before.distance_to(positions[id]), tick)
				if signal_round != null:
					signal_round.update_lamp(id, bool(intent.get("lamp", false)), hunter.active(id), now, tick)
	if hunter != null:
		if signal_round != null:
			var pre_active := {}
			var rescue_held := {}
			var task_held := {}
			for id in hunter.rows:
				if hunter.active(id):
					pre_active[id] = true
			for id in held:
				if hunter.holds.has(id) or hunter.rescue_candidate(id, positions) != 0:
					rescue_held[id] = true
				else:
					task_held[id] = true
			_step_hunter(rescue_held, now)
			# Exclude newly rescued, newly captured, and rescue-reserved players from tasks/exit.
			var valid_task_held := {}
			for id in task_held:
				if pre_active.has(id) and hunter.active(id):
					valid_task_held[id] = true
			newly_escaped = signal_round.resolve_interactions(hunter, positions, valid_task_held, exit_eligible_at_start, tick, now)
			for esc_id: int in newly_escaped:
				if hunter.active(esc_id):
					hunter.rows[esc_id] = [Hunter.Status.ESCAPED, -1, 0, 0, "Extracted."]
					hunter._cancel_for(esc_id)
					hunter._update_sanctuary()
					if hunter.target == esc_id:
						hunter.target = 0
						hunter._set_mode(Hunter.Mode.SEARCH)
					hunter._record("escape", [esc_id])
					signal_round.cancel_player_claims(esc_id, now, tick)
					_intents.erase(esc_id)
			# Clear claims/intent/lamps for any player who just became non-active (capture/expire).
			for id in pre_active:
				if not hunter.active(id) and not newly_escaped.has(id):
					signal_round.cancel_player_claims(id, now, tick)
					_intents.erase(id)
			signal_round.update_blackout(now, tick)
			for id in signal_round.lamps:
				if hunter.active(id):
					signal_round.update_lamp(id, bool(signal_round.lamps[id].on), true, now, tick)
			var attempts_before := signal_round.door_attempts
			var door_commit := signal_round.try_door_mutation(hunter, positions, tick, now)
			if telemetry.active and signal_round.door_attempts > attempts_before:
				telemetry.door_attempts = signal_round.door_attempts
				telemetry.door_rejections = signal_round.door_rejections
				telemetry.door_validation_us = signal_round.door_validation_us.duplicate()
			if not door_commit.is_empty():
				map_revision = signal_round.map_revision
				map_digest_current = signal_round.map_digest
				for peer_id in roster:
					if peer_id != 1:
						_awaiting_door_ack[peer_id] = {"rev": map_revision, "digest": map_digest_current, "sent_ms": now, "resent": false}
			_flush_hunter_events(now)
			_flush_complete_deltas(now)
		else:
			_step_hunter(held, now)
		var outcome := hunter.outcome()
		if outcome != RoundState.Outcome.NONE:
			var reason := "All crew escaped." if outcome == RoundState.Outcome.VICTORY else (
				"Partial escape." if outcome == RoundState.Outcome.PARTIAL_ESCAPE else "No crew remain available for rescue.")
			finish_round(outcome, reason, now)
			return
	_snapshot_clock += snapshot_hz
	if _snapshot_clock >= simulation_hz:
		_snapshot_clock -= simulation_hz
		_snapshot_sequence += 1
		if roster.size() > 1:
			var data := Protocol.snapshot_packet(_revision, tick, _snapshot_sequence, positions, acks)
			if hunter != null:
				data = Protocol.append_hunter(data, hunter_position, hunter_watermark)
			if world != null:
				data = Protocol.stamp_round(data, round_state.id)
			if compact_snapshots and complete_mode:
				data = Protocol.compact_snapshot(round_state.id, _revision, tick, hunter_watermark,
					hunter_position, positions, acks, valid_position)
			if rpc(&"_snapshot", data) == OK:
				telemetry.account("upload", data.size() * (roster.size() - 1))
				if hunter != null and telemetry.active:
					telemetry.hunter_snapshot_bytes += Protocol.HUNTER_BYTES * (roster.size() - 1)
				if telemetry.active:
					telemetry.snapshot_count += 1
					telemetry.host_sent(tick)
		snapshot_received.emit(tick)
	if started > 0:
		telemetry.tick_ms.append((Time.get_ticks_usec() - started) / 1000.0)

func _input_packet() -> PackedByteArray:
	var data := Protocol.input_packet(_input_sequence, direction.limit_length(), sprint, hunter_mode and interact, complete_mode and flashlight)
	return Protocol.stamp_round(data, round_state.id) if world != null else data

func valid_position(point: Vector2) -> bool:
	return Arena.valid_position(point) if world == null else world.valid_position(point)

func _accept_intent(id: int, data: PackedByteArray) -> bool:
	if not hosting or not playing or not positions.has(id):
		return false
	var previous: Dictionary = _intents.get(id, {})
	var payload := Protocol.read_round(data, round_state.id) if world != null else data
	var intent := Protocol.read_input(payload, _intent_sequences.get(id, previous.get("sequence", 0)), hunter_mode, complete_mode)
	if intent.is_empty():
		return false
	if hunter_mode:
		_intent_sequences[id] = intent.sequence
	intent.tick = tick
	_intents[id] = intent
	return true

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_input(data: PackedByteArray) -> void:
	if hosting:
		telemetry.account("download", data.size())
		var sender := multiplayer.get_remote_sender_id()
		if _accept_intent(sender, data) and telemetry.active:
			telemetry.input_count += 1
			telemetry.host_received(sender, _intents[sender].sequence)

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _snapshot(data: PackedByteArray) -> void:
	if not playing:
		return
	telemetry.account("download", data.size())
	if compact_snapshots and complete_mode:
		data = Protocol.expand_snapshot(data, round_state.id, roster, hunter_watermark)
		if data.is_empty():
			return
	_apply_snapshot(data)

func _apply_snapshot(data: PackedByteArray) -> void:
	if hunter_mode:
		var packet := Protocol.read_round(data, round_state.id)
		if packet.size() < Protocol.SNAPSHOT_HEADER + Protocol.HUNTER_BYTES or packet.size() > Protocol.SNAPSHOT_HEADER + Protocol.HUNTER_BYTES + Protocol.CAPACITY * Protocol.ACTOR_BYTES:
			return
		var revision := packet.decode_u32(0)
		var at_tick := packet.decode_u32(4)
		var watermark := packet.decode_u32(packet.size() - 4)
		if revision < _revision or at_tick <= tick or watermark < hunter_watermark:
			return
		if revision > _revision or watermark > hunter_watermark:
			if _future_pose.is_empty() or at_tick > _future_pose.decode_u32(8):
				_future_pose = data
			if _gap_since < 0:
				_gap_since = Time.get_ticks_msec()
			return
	var state := _decode_snapshot(data)
	if state.is_empty():
		return
	tick = state.tick
	_snapshot_sequence = state.sequence
	positions = state.positions
	acks = state.acks
	if hunter_mode:
		hunter_position = state.hunter
		if telemetry.active:
			telemetry.hunter_snapshot_bytes += Protocol.HUNTER_BYTES
	if telemetry.active:
		telemetry.snapshot_count += 1
		telemetry.input_acked(int(acks.get(local_id, 0)), tick)
	snapshot_received.emit(tick)

func _retry_pose() -> void:
	if _future_pose.is_empty():
		return
	var pending := _future_pose
	_future_pose = PackedByteArray()
	_gap_since = -1
	_apply_snapshot(pending)

func _decode_snapshot(data: PackedByteArray) -> Dictionary:
	var payload := Protocol.read_round(data, round_state.id) if world != null else data
	if not hunter_mode:
		return Protocol.read_snapshot(payload, _revision, _snapshot_sequence, tick, roster, valid_position)
	var offset := payload.size() - Protocol.HUNTER_BYTES
	if offset < Protocol.SNAPSHOT_HEADER or payload.decode_u32(offset + 8) != hunter_watermark:
		return {}
	var point := Vector2(payload.decode_float(offset), payload.decode_float(offset + 4))
	if not valid_position(point):
		return {}
	var state := Protocol.read_snapshot(payload.slice(0, offset), _revision, _snapshot_sequence, tick, roster, valid_position)
	if not state.is_empty():
		state.hunter = point
	return state

func _wire_version() -> int:
	if arena_mode:
		return Protocol.ARENA_VERSION
	if complete_mode:
		return (Protocol.COMPLETE_VERSION if enet_compression else Protocol.REFERENCE_COMPLETE_VERSION) \
			+ (Protocol.COMPACT_VERSION_OFFSET if compact_snapshots else 0)
	return Protocol.HUNTER_VERSION if hunter_mode else Protocol.VERSION

func _connected() -> void:
	local_id = multiplayer.get_unique_id()
	connection_stage = ConnectionDiagnostics.Stage.NEGOTIATING_COMPATIBILITY
	status = "Negotiating compatibility…"
	changed.emit()
	_send_control(1, ["hello", _wire_version(), _name])
	connection_stage = ConnectionDiagnostics.Stage.WAITING_ADMISSION
	status = "Waiting for lobby admission…"
	changed.emit()

func _peer_connected(id: int) -> void:
	if hosting:
		_pending[id] = Time.get_ticks_msec() + 4000
		changed.emit()

func _peer_disconnected(id: int) -> void:
	if not hosting:
		return
	_pending.erase(id)
	if roster.erase(id):
		positions.erase(id)
		acks.erase(id)
		_intents.erase(id)
		_awaiting_door_ack.erase(id)
		telemetry.disconnections.append(id)
		if hunter != null and playing:
			var now := Time.get_ticks_msec()
			if round_state.remaining_ms(now) == 0:
				_advance_round(now)
			else:
				if signal_round != null:
					signal_round.cancel_player_claims(id, now, tick)
				hunter.depart(id, now)
				_flush_hunter_events(now)
				if signal_round != null:
					_flush_complete_deltas(now)
		if round_state.phase in [RoundState.Phase.WORLD_INITIALIZATION, RoundState.Phase.COUNTDOWN]:
			_return_round("A player disconnected before the round started.", Time.get_ticks_msec())
		else:
			_publish_roster()
		remote_left.emit(id)
	else:
		changed.emit()

func _publish_roster() -> void:
	_revision += 1
	_broadcast_control(_roster_message())
	changed.emit()

func _roster_message() -> Array:
	return ["state", _revision, playing, roster, positions, tick, simulation_hz, snapshot_hz, input_hz]

func _broadcast_control(state: Array) -> void:
	for id in roster:
		if id != 1:
			_send_control(id, state)

func _send_control(id: int, message: Array) -> void:
	var data := var_to_bytes(message)
	if rpc_id(id, &"_control", data) == OK:
		telemetry.account("upload", data.size())

@rpc("any_peer", "call_remote", "reliable", 3)
func _control(data: PackedByteArray) -> void:
	var sender := multiplayer.get_remote_sender_id()
	telemetry.account("download", data.size())
	if data.size() > 4096 or (hosting and data.size() > 256) or (not hosting and sender != 1):
		return
	var message: Variant = bytes_to_var(data)
	if not message is Array or message.is_empty():
		return
	_handle_control_message(sender, message)

func _handle_control_message(sender: int, message: Array) -> void:
	if hosting:
		if _pending.has(sender):
			_admit(sender, message)
		elif signal_round != null and (playing or round_state.phase == RoundState.Phase.ROUND_ENDED) and roster.has(sender) and message[0] == "complete_recover" and message.size() == 4 and message[1] == round_state.id:
			var now := Time.get_ticks_msec()
			if now - int(_recovery_requests.get(sender, -1000)) >= 1000:
				_recovery_requests[sender] = now
				_send_control(sender, _roster_message())
				_send_control(sender, _complete_checkpoint(now, false, complete_summary if round_state.phase == RoundState.Phase.ROUND_ENDED else {}))
		elif signal_round != null and playing and roster.has(sender) and message[0] == "door_ack" and message.size() == 2 and message[1] is PackedByteArray:
			_accept_door_ack(sender, message[1], Time.get_ticks_msec())
		elif hunter != null and playing and roster.has(sender) and message == ["hunter_recover", round_state.id]:
			var now := Time.get_ticks_msec()
			if now - int(_recovery_requests.get(sender, -1000)) >= 1000:
				_recovery_requests[sender] = now
				_send_control(sender, _hunter_checkpoint(now))
				_send_control(sender, _roster_message())
		elif not arena_mode and roster.has(sender) and message[0] == "map_ready":
			_accept_map_ack(sender, message, Time.get_ticks_msec())
	elif message[0] is String and message[0] == "environment":
		_accept_environment(message)
	elif complete_mode and message[0] in ["complete_state", "complete_delta"]:
		_receive_complete_control(message)
	elif hunter_mode and message[0] in ["hunter_state", "hunter_event"]:
		_receive_hunter_control(message)
	elif not arena_mode and message[0] == "world":
		_accept_world(message)
	elif not arena_mode and message[0] == "phase":
		_accept_phase(message)
	elif message[0] == "reject" and message.size() == 2:
		var reason := str(message[1])
		connection_stage = ConnectionDiagnostics.Stage.FAILED
		last_diagnostic = ConnectionDiagnostics.build(
			ConnectionDiagnostics.Stage.FAILED,
			ConnectionDiagnostics.classify_rejection(reason),
			reason,
			true,
			Time.get_ticks_msec() - _connect_started_ms if _connect_started_ms > 0 else 0,
			"host_reject"
		)
		leave(reason, true)
	elif message[0] == "state" and message.size() == 9 and int(message[1]) > _revision:
		_revision = message[1]
		if arena_mode:
			playing = message[2]
		roster = message[3]
		positions = message[4]
		tick = message[5]
		simulation_hz = message[6]
		snapshot_hz = message[7]
		input_hz = message[8]
		Engine.physics_ticks_per_second = simulation_hz
		admitted = roster.has(local_id)
		if admitted:
			connection_stage = ConnectionDiagnostics.Stage.CONNECTED
			last_diagnostic = {}
		if arena_mode:
			status = "Arena running." if playing else "Joined lobby."
		elif status.begins_with("Connecting") or status.begins_with("Negotiating") or status.begins_with("Waiting"):
			status = "Joined lobby."
		changed.emit()
		if not _pending_complete_checkpoint.is_empty():
			var staged := _pending_complete_checkpoint
			_pending_complete_checkpoint = []
			_receive_complete_control(staged)
		if playing:
			snapshot_received.emit(tick)
			_retry_pose()

func _admit(id: int, message: Array) -> void:
	var reason := _admission_error(message)
	if not reason.is_empty():
		_send_control(id, ["reject", reason])
		var connection := peer.get_peer(id)
		if connection != null:
			connection.peer_disconnect_later()
		return
	_pending.erase(id)
	roster[id] = message[2]
	_publish_roster()
	# The default needs no message, so Facility lobbies send what they always did.
	if _selected_environment != Environments.DEFAULT:
		_send_control(id, ["environment", _selected_environment])

func _admission_error(message: Array) -> String:
	if message.size() != 3 or message[0] != "hello" or message[1] != _wire_version():
		return "Protocol mismatch. Run the same project build as the host."
	if playing or round_state.phase != RoundState.Phase.LOBBY:
		return "A round is in progress. Join when the host returns to the lobby."
	if roster.size() >= Protocol.CAPACITY:
		return "The lobby is full."
	if not message[2] is String or not valid_name(message[2]):
		return "Invalid player name."
	for player_name: String in roster.values():
		if player_name.nocasecmp_to(message[2]) == 0:
			return "That name is already in use. Choose another name."
	return ""

func _error(message: String) -> void:
	status = message
	telemetry.errors.append(message)
	changed.emit()

func _step_hunter(held: Dictionary, now: int) -> void:
	var started := Time.get_ticks_usec() if telemetry.active else 0
	var builds := hunter.nav.builds
	var replans := hunter.replans
	hunter.profile = telemetry.active
	hunter.step(positions, held, tick, now)
	_flush_hunter_events(now)
	if telemetry.active:
		telemetry.hunter_us.append(Time.get_ticks_usec() - started)
		telemetry.hunter_sight_us.append(hunter.sight_us)
		telemetry.hunter_decision_us.append(hunter.decision_us)
		telemetry.hunter_path_us.append(hunter.path_us)
		telemetry.hunter_builds += hunter.nav.builds - builds
		telemetry.hunter_replans += hunter.replans - replans

func _sync_hunter_host(_now: int) -> void:
	hunter_position = hunter.position
	hunter_rows = hunter.rows
	hunter_holds = hunter.holds
	# Host rows and holds already carry local monotonic deadlines.
	if telemetry.active:
		telemetry.hunter_transitions = hunter.transitions.duplicate()

func _flush_hunter_events(now: int) -> void:
	_sync_hunter_host(now)
	for event in hunter.events:
		hunter_watermark += 1
		for id in event.snaps:
			_intents.erase(id)
		_broadcast_control(["hunter_event", round_state.id, hunter_watermark, tick,
			event.kind, event.rows, event.holds, event.snaps])
		if telemetry.active:
			telemetry.hunter_events[event.kind] = int(telemetry.hunter_events.get(event.kind, 0)) + 1
		hunter_changed.emit(event.kind, event.snaps.keys())
	hunter.events.clear()

func _hunter_checkpoint(now: int) -> Array:
	return ["hunter_state", round_state.id, hunter_watermark, tick, hunter.position,
		hunter.presentation_rows(now, hunter.rows.keys()), hunter.presentation_holds(now), positions]

func _complete_checkpoint(now: int, include_names: bool, summary: Dictionary = {}) -> Array:
	return ["complete_state", round_state.id, hunter_watermark, tick, hunter.position,
		hunter.presentation_rows(now, hunter.rows.keys()), hunter.presentation_holds(now), positions,
		signal_round.checkpoint_payload(hunter, now, include_names, summary), _revision]

func _flush_complete_deltas(now: int) -> void:
	for delta_item in signal_round.pending_deltas:
		hunter_watermark += 1
		var pkt := Protocol.delta_packet(round_state.id, hunter_watermark, int(delta_item.tick), int(delta_item.kind), delta_item.body)
		var msg := ["complete_delta", pkt]
		_broadcast_control(msg)
		if telemetry.active:
			var label := "delta_%d" % int(delta_item.kind)
			telemetry.record_complete_event(label, var_to_bytes(msg).size())
		complete_changed.emit("delta_%d" % int(delta_item.kind))
	signal_round.pending_deltas.clear()

func _accept_door_ack(sender: int, data: PackedByteArray, now_ms: int) -> void:
	var ack := Protocol.read_door_ack(data)
	if ack.is_empty() or ack.round_id != round_state.id:
		return
	if not _awaiting_door_ack.has(sender):
		return
	var track: Dictionary = _awaiting_door_ack[sender]
	if ack.map_revision != int(track.rev) or ack.digest != str(track.digest):
		return
	if telemetry.active:
		telemetry.door_ack_delays_ms.append(maxi(0, now_ms - int(track.sent_ms)))
	_awaiting_door_ack.erase(sender)

func _receive_complete_control(message: Array) -> void:
	if world == null or _descriptor.is_empty():
		return
	var now := Time.get_ticks_msec()
	if message[0] == "complete_state":
		if message.size() != 10 or message[1] != round_state.id or not message[8] is Dictionary:
			return
		var sequence: int = message[2]
		var event_tick: int = message[3]
		var ckpt_rev: int = int(message[9])
		if ckpt_rev > _revision:
			_pending_complete_checkpoint = message
			return
		if complete_ready and (sequence < hunter_watermark or (event_tick < tick)):
			return
		if signal_round == null:
			signal_round = SignalRound.new(world, roster, simulation_hz, round_state.id, _descriptor, _map_digest, now)
		if not signal_round.apply_checkpoint(message[8], now):
			door_recovery_frozen = true
			if _gap_since < 0:
				_gap_since = now
			return
		map_revision = signal_round.map_revision
		map_digest_current = signal_round.map_digest
		hunter_ready = true
		complete_ready = true
		door_recovery_frozen = false
		hunter_rows.clear()
		hunter_position = message[4]
		for id in message[5]:
			var row: Array = message[5][id].duplicate()
			row[2] += now
			row[3] += now
			hunter_rows[id] = row
		hunter_holds.clear()
		for id in message[6]:
			hunter_holds[id] = [message[6][id][0], message[6][id][1] + now]
		var snapped: Array = []
		for id in message[7]:
			if roster.has(id):
				positions[id] = message[7][id]
				snapped.append(id)
		if message[8].has("sm"):
			complete_summary = message[8]["sm"]
		hunter_watermark = sequence
		tick = maxi(tick, event_tick)
		_gap_since = -1
		if not hosting and map_revision > 0:
			_send_control(1, ["door_ack", Protocol.door_ack_packet(round_state.id, map_revision, map_digest_current)])
		hunter_changed.emit("checkpoint", snapped)
		complete_changed.emit("checkpoint")
		_retry_pose()
	elif message[0] == "complete_delta":
		if message.size() != 2 or not message[1] is PackedByteArray:
			return
		var decoded := Protocol.read_delta(message[1])
		if decoded.is_empty() or decoded.round_id != round_state.id:
			return
		var sequence: int = decoded.sequence
		var event_tick: int = decoded.tick
		if sequence <= hunter_watermark:
			return
		if not complete_ready or sequence != hunter_watermark + 1 or signal_round == null:
			door_recovery_frozen = true
			if _gap_since < 0:
				_gap_since = now
			return
		var err := signal_round.apply_delta_body(decoded.kind, decoded.body, now)
		if not err.is_empty():
			door_recovery_frozen = true
			if _gap_since < 0:
				_gap_since = now
			return
		hunter_watermark = sequence
		tick = maxi(tick, event_tick)
		_gap_since = -1
		if decoded.kind == SignalRound.DeltaKind.DOOR:
			map_revision = signal_round.map_revision
			map_digest_current = signal_round.map_digest
			if not hosting:
				_send_control(1, ["door_ack", Protocol.door_ack_packet(round_state.id, map_revision, map_digest_current)])
		complete_changed.emit("delta_%d" % int(decoded.kind))
		_retry_pose()

func _receive_hunter_control(message: Array) -> void:
	if world == null or message.size() != 8 or message[1] != round_state.id:
		return
	var full: bool = message[0] == "hunter_state"
	var sequence: int = message[2]
	var event_tick: int = message[3]
	if full:
		if sequence < hunter_watermark or (hunter_ready and event_tick < tick):
			return
	elif sequence <= hunter_watermark:
		return
	elif not hunter_ready or sequence != hunter_watermark + 1:
		if _gap_since < 0:
			_gap_since = Time.get_ticks_msec()
		return
	var now := Time.get_ticks_msec()
	if full:
		hunter_ready = true
		hunter_rows.clear()
		hunter_position = message[4]
	for id in message[5]:
		var row: Array = message[5][id].duplicate()
		row[2] += now
		row[3] += now
		hunter_rows[id] = row
	hunter_holds.clear()
	for id in message[6]:
		hunter_holds[id] = [message[6][id][0], message[6][id][1] + now]
	var snapped: Array = []
	for id in message[7]:
		if roster.has(id):
			positions[id] = message[7][id]
			snapped.append(id)
	hunter_watermark = sequence
	tick = maxi(tick, event_tick)
	_gap_since = -1
	hunter_changed.emit("checkpoint" if full else str(message[4]), snapped)
	_retry_pose()

func set_discovery_scanning(active: bool) -> void:
	if not discovery_enabled:
		return
	discovery.enabled = true
	if active and peer == null:
		if not discovery.scanning():
			discovery.start_scan(Time.get_ticks_msec())
	else:
		discovery.stop_scan()

func refresh_discovery() -> void:
	if discovery_enabled and discovery.scanning():
		discovery.refresh_scan(Time.get_ticks_msec())

func discovered_sessions() -> Array[Dictionary]:
	return discovery.sessions()

func _sync_discovery() -> void:
	if hosting and discovery.host_active():
		discovery.update_host(_discovery_metadata())

func _discovery_metadata() -> Dictionary:
	var state := LanDiscovery.LobbyState.OPEN
	if playing or round_state.phase != RoundState.Phase.LOBBY:
		state = LanDiscovery.LobbyState.IN_GAME
	elif roster.size() >= Protocol.CAPACITY:
		state = LanDiscovery.LobbyState.FULL
	return {
		"host_name": str(roster.get(1, "Host")),
		"port": _host_port,
		"wire_version": _wire_version(),
		"environment": environment_id(),
		"players": roster.size(),
		"capacity": Protocol.CAPACITY,
		"state": state,
	}

func host_diagnostics() -> Dictionary:
	return {
		"port": _host_port,
		"bind_address": _host_bind_address,
		"bind_ok": _host_bind_ok,
		"loopback": _host_loopback,
		"discovery_active": discovery.host_active(),
		"discovery_error": discovery.host_error(),
		"lobby_state": "In Round" if (playing or round_state.phase != RoundState.Phase.LOBBY) else ("Full" if roster.size() >= Protocol.CAPACITY else "Open"),
	}

func export_diagnostics(include_endpoint := false, optional_endpoint := "") -> String:
	var diag := last_diagnostic if not last_diagnostic.is_empty() else ConnectionDiagnostics.build(
		connection_stage,
		ConnectionDiagnostics.Category.NONE,
		status,
		true
	)
	var ver := str(ProjectSettings.get_setting("application/config/version", "0.9.1"))
	var h_info := host_diagnostics() if hosting else {}
	return ConnectionDiagnostics.format_report(diag, ver, _wire_version(), h_info, include_endpoint, optional_endpoint)
