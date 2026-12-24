extends Node

signal changed
signal snapshot_received(tick: int)
signal session_ended(reason: String)
signal remote_left(id: int)

const Maze = preload("res://gameplay/maze.gd")
const RoundState = preload("res://gameplay/round_state.gd")
const Arena = preload("res://gameplay/arena.gd")
const Protocol = preload("res://networking/protocol.gd")
const Telemetry = preload("res://networking/telemetry.gd")

# Only the historical benchmark opts in to the v1 arena path.
var arena_mode := false
var world: Maze
var round_state := RoundState.new()
var initialization_ms := RoundState.INITIALIZATION_MS
var countdown_ms := RoundState.COUNTDOWN_MS
var active_ms := RoundState.ACTIVE_MS

var simulation_hz := 60
var input_hz := 30
var snapshot_hz := 20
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
			leave("Connection failed. Check the address, port, and whether the lobby is open or full.", true))
	multiplayer.server_disconnected.connect(func():
		if peer != null:
			leave("Host disconnected.", true))
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)

func host_game(player_name: String, bind_address: String, port: int, allow_small: bool) -> bool:
	if peer != null or not _valid_settings(player_name, bind_address, port):
		return false
	var next := ENetMultiplayerPeer.new()
	next.set_bind_ip(bind_address)
	var error := next.create_server(port, Protocol.CAPACITY - 1, 3)
	if error != OK:
		_error("Cannot host on %s:%d (%s). Check the bind address or choose a free port." % [bind_address, port, error_string(error)])
		return false
	_reset()
	hosting = true
	admitted = true
	development = allow_small
	local_id = 1
	roster[1] = player_name.strip_edges()
	status = "Hosting on UDP port %d." % port
	peer = next
	multiplayer.multiplayer_peer = peer
	changed.emit()
	return true

func join_game(player_name: String, address: String, port: int) -> bool:
	if peer != null or not _valid_settings(player_name, address, port):
		return false
	var next := ENetMultiplayerPeer.new()
	var error := next.create_client(address, port, 3)
	if error != OK:
		_error("Cannot connect to %s:%d (%s)." % [address, port, error_string(error)])
		return false
	_reset()
	_name = player_name.strip_edges()
	status = "Connecting to %s:%d…" % [address, port]
	_join_deadline = Time.get_ticks_msec() + 6000
	peer = next
	multiplayer.multiplayer_peer = peer
	changed.emit()
	return true

func _valid_settings(player_name: String, address: String, port: int) -> bool:
	if not valid_name(player_name.strip_edges()) or not address.strip_edges().is_valid_ip_address() or port < 1 or port > 65535:
		_error("Enter a 1–24 character name, an IP address, and a port from 1 to 65535.")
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

func leave(reason := "Disconnected.", failed := false) -> void:
	if failed:
		telemetry.errors.append(reason)
	var old := peer
	peer = null
	if old != null:
		multiplayer.multiplayer_peer = null
		old.close()
	_reset()
	status = reason
	changed.emit()
	session_ended.emit(reason)

func can_start() -> bool:
	return hosting and not playing and round_state.phase == RoundState.Phase.LOBBY and _pending.is_empty() \
		and roster.size() >= (1 if development else 4) and roster.size() <= Protocol.CAPACITY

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
	world = null
	_map_digest = ""
	_awaiting_map.clear()
	positions.clear()
	acks.clear()
	_intents.clear()
	playing = false
	tick = 0
	_input_sequence = 0
	_snapshot_sequence = 0
	_input_clock = 0
	_snapshot_clock = 0
	direction = Vector2.ZERO
	sprint = false
	moves_enabled = true

func _start_world(map_seed: int) -> bool:
	var settings := Maze.defaults(roster.size())
	world = Maze.generate(map_seed, Maze.VERSION, settings)
	if world == null:
		_error("No valid laboratory layout was generated. Try starting again.")
		return false
	var id := round_state.id + 1
	if not round_state.begin(id, Time.get_ticks_msec(), initialization_ms):
		_clear_round()
		_error("Round identifier exhausted. Reopen the lobby.")
		return false
	_map_digest = world.digest()
	var assignments := {}
	var ids := roster.keys()
	ids.sort()
	for slot in range(ids.size()):
		var player: int = ids[slot]
		assignments[player] = world.spawns[slot]
		positions[player] = world.center(world.spawns[slot])
		if player != 1:
			_awaiting_map[player] = true
	_lock_roster(true)
	status = "Verifying laboratory layout…"
	_broadcast_control(["world", id, Maze.VERSION, map_seed, settings, _map_digest, assignments])
	changed.emit()
	_try_countdown(Time.get_ticks_msec())
	return true

func _lock_roster(locked: bool) -> void:
	if peer != null:
		peer.refuse_new_connections = locked

func _try_countdown(now_ms: int) -> void:
	if round_state.phase == RoundState.Phase.WORLD_INITIALIZATION and _awaiting_map.is_empty():
		_host_phase(RoundState.Phase.COUNTDOWN, now_ms, countdown_ms, "Round starts shortly.")

func _advance_round(now_ms: int) -> void:
	if not hosting or arena_mode or round_state.remaining_ms(now_ms) > 0:
		return
	match round_state.phase:
		RoundState.Phase.WORLD_INITIALIZATION:
			_return_round("Map verification timed out.", now_ms)
		RoundState.Phase.COUNTDOWN:
			_host_phase(RoundState.Phase.ACTIVE, now_ms, active_ms, "Explore the laboratory.")
			if playing:
				_publish_roster()
		RoundState.Phase.ACTIVE:
			finish_round(RoundState.Outcome.TIME_EXPIRED, "Time expired.", now_ms)

func finish_round(result: RoundState.Outcome, reason: String, now_ms: int = Time.get_ticks_msec()) -> bool:
	if not hosting or round_state.phase != RoundState.Phase.ACTIVE:
		return false
	if not _host_phase(RoundState.Phase.ROUND_ENDED, now_ms, 0, reason, result):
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
	if (not admitted or message.size() != 7 or not message[1] is int
			or not round_state.begin(message[1], Time.get_ticks_msec(), initialization_ms)):
		return
	status = "Reconstructing laboratory…"
	if message[2] is int and message[3] is int and message[4] is Dictionary:
		world = Maze.generate(message[3], message[2], message[4])
	var error := ""
	if world == null:
		error = "Invalid or incompatible map configuration."
	elif not message[5] is String or world.digest() != message[5]:
		error = "Map digest mismatch."
	elif not message[6] is Dictionary or not _apply_assignments(message[6]):
		error = "Invalid player spawn assignments."
	if not error.is_empty():
		world = null
		status = error
	_send_control(1, ["map_ready", round_state.id, message[5] if error.is_empty() else "", error])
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
	if round_state.remaining_ms(now_ms) == 0:
		_return_round("Map verification timed out.", now_ms)
	elif message[2] != _map_digest or message[3] != "":
		var reason := "Peer failed map verification."
		if message[3] in ["Invalid or incompatible map configuration.", "Invalid player spawn assignments.", "Map digest mismatch."]:
			reason = message[3]
		_return_round(reason, now_ms)
	else:
		_awaiting_map.erase(sender)
		_try_countdown(now_ms)

func _accept_phase(message: Array) -> void:
	if (message.size() != 6 or not message[1] is int or not message[2] is int
			or not message[3] is int or not message[4] is int or not message[5] is String):
		return
	if message[2] in [RoundState.Phase.COUNTDOWN, RoundState.Phase.ACTIVE] and world == null:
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
	if peer == null:
		return
	var now := Time.get_ticks_msec()
	if not admitted and now >= _join_deadline:
		leave("Join timed out. Check the host IP, UDP port, and whether the lobby is open.", true)
		return
	if hosting:
		_advance_round(now)
		for id in _pending.keys():
			if now >= _pending[id]:
				_pending.erase(id)
				peer.disconnect_peer(id, true)
				changed.emit()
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
			_input_sequence += 1
			var data := _input_packet()
			if rpc_id(1, &"_receive_input", data) == OK:
				telemetry.account("upload", data.size())
				if telemetry.active:
					telemetry.input_count += 1

func _server_tick() -> void:
	var started := Time.get_ticks_usec() if telemetry.active else 0
	tick += 1
	_input_sequence += 1
	_accept_intent(1, _input_packet())
	if moves_enabled:
		for id in positions:
			var intent: Dictionary = _intents.get(id, {})
			if not intent.is_empty() and tick - int(intent.tick) <= ceili(simulation_hz * 0.25):
				if world == null:
					positions[id] = Arena.move(positions[id], intent.direction, intent.sprint, 1.0 / simulation_hz)
				else:
					positions[id] = world.move(positions[id], intent.direction, intent.sprint, 1.0 / simulation_hz)
				acks[id] = intent.sequence
	_snapshot_clock += snapshot_hz
	if _snapshot_clock >= simulation_hz:
		_snapshot_clock -= simulation_hz
		_snapshot_sequence += 1
		if roster.size() > 1:
			var data := Protocol.snapshot_packet(_revision, tick, _snapshot_sequence, positions, acks)
			if world != null:
				data = Protocol.stamp_round(data, round_state.id)
			if rpc(&"_snapshot", data) == OK:
				telemetry.account("upload", data.size() * (roster.size() - 1))
				if telemetry.active:
					telemetry.snapshot_count += 1
		snapshot_received.emit(tick)
	if started > 0:
		telemetry.tick_ms.append((Time.get_ticks_usec() - started) / 1000.0)

func _input_packet() -> PackedByteArray:
	var data := Protocol.input_packet(_input_sequence, direction.limit_length(), sprint)
	return Protocol.stamp_round(data, round_state.id) if world != null else data

func valid_position(point: Vector2) -> bool:
	return Arena.valid_position(point) if world == null else world.valid_position(point)

func _accept_intent(id: int, data: PackedByteArray) -> bool:
	if not hosting or not playing or not positions.has(id):
		return false
	var previous: Dictionary = _intents.get(id, {})
	var payload := Protocol.read_round(data, round_state.id) if world != null else data
	var intent := Protocol.read_input(payload, previous.get("sequence", 0))
	if intent.is_empty():
		return false
	intent.tick = tick
	_intents[id] = intent
	return true

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_input(data: PackedByteArray) -> void:
	if hosting:
		telemetry.account("download", data.size())
		if _accept_intent(multiplayer.get_remote_sender_id(), data) and telemetry.active:
			telemetry.input_count += 1

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _snapshot(data: PackedByteArray) -> void:
	if not playing:
		return
	telemetry.account("download", data.size())
	var state := _decode_snapshot(data)
	if state.is_empty():
		return
	tick = state.tick
	_snapshot_sequence = state.sequence
	positions = state.positions
	acks = state.acks
	if telemetry.active:
		telemetry.snapshot_count += 1
	snapshot_received.emit(tick)

func _decode_snapshot(data: PackedByteArray) -> Dictionary:
	var payload := Protocol.read_round(data, round_state.id) if world != null else data
	return Protocol.read_snapshot(payload, _revision, _snapshot_sequence, tick, roster, valid_position)

func _wire_version() -> int:
	return Protocol.ARENA_VERSION if arena_mode else Protocol.VERSION

func _connected() -> void:
	local_id = multiplayer.get_unique_id()
	_send_control(1, ["hello", _wire_version(), _name])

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
		telemetry.disconnections.append(id)
		if round_state.phase in [RoundState.Phase.WORLD_INITIALIZATION, RoundState.Phase.COUNTDOWN]:
			_return_round("A player disconnected before the round started.", Time.get_ticks_msec())
		else:
			_publish_roster()
		remote_left.emit(id)
	else:
		changed.emit()

func _publish_roster() -> void:
	_revision += 1
	var state := ["state", _revision, playing, roster, positions, tick, simulation_hz, snapshot_hz, input_hz]
	_broadcast_control(state)
	changed.emit()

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
		elif not arena_mode and roster.has(sender) and message[0] == "map_ready":
			_accept_map_ack(sender, message, Time.get_ticks_msec())
	elif not arena_mode and message[0] == "world":
		_accept_world(message)
	elif not arena_mode and message[0] == "phase":
		_accept_phase(message)
	elif message[0] == "reject" and message.size() == 2:
		leave(str(message[1]), true)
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
		if arena_mode:
			status = "Arena running." if playing else "Joined lobby."
		elif status.begins_with("Connecting"):
			status = "Joined lobby."
		changed.emit()
		if playing:
			snapshot_received.emit(tick)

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
