extends Node

signal changed
signal snapshot_received(tick: int)
signal session_ended(reason: String)
signal remote_left(id: int)

const Arena = preload("res://gameplay/arena.gd")
const Protocol = preload("res://networking/protocol.gd")
const Telemetry = preload("res://networking/telemetry.gd")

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
	roster.clear()
	positions.clear()
	acks.clear()
	_pending.clear()
	_intents.clear()
	hosting = false
	admitted = false
	playing = false
	development = false
	local_id = 0
	direction = Vector2.ZERO
	sprint = false
	moves_enabled = true
	tick = 0
	_revision = 0
	_input_sequence = 0
	_snapshot_sequence = 0
	_input_clock = 0
	_snapshot_clock = 0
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
	return hosting and not playing and _pending.is_empty() and roster.size() >= (1 if development else 4) and roster.size() <= Protocol.CAPACITY

func start_game() -> bool:
	if not can_start():
		return false
	var ids := roster.keys()
	ids.sort()
	for index in range(ids.size()):
		positions[ids[index]] = Arena.spawn(index)
	playing = true
	status = "Arena running."
	peer.refuse_new_connections = true
	_publish_roster()
	return true

func _process(_delta: float) -> void:
	if peer == null:
		return
	var now := Time.get_ticks_msec()
	if not admitted and now >= _join_deadline:
		leave("Join timed out. Check the host IP, UDP port, and whether the lobby is open.", true)
		return
	if hosting:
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
			var data := Protocol.input_packet(_input_sequence, direction.limit_length(), sprint)
			if rpc_id(1, &"_receive_input", data) == OK:
				telemetry.account("upload", data.size())
				if telemetry.active:
					telemetry.input_count += 1

func _server_tick() -> void:
	var started := Time.get_ticks_usec() if telemetry.active else 0
	tick += 1
	_input_sequence += 1
	_accept_intent(1, Protocol.input_packet(_input_sequence, direction.limit_length(), sprint))
	if moves_enabled:
		for id in positions:
			var intent: Dictionary = _intents.get(id, {})
			if not intent.is_empty() and tick - int(intent.tick) <= ceili(simulation_hz * 0.25):
				positions[id] = Arena.move(positions[id], intent.direction, intent.sprint, 1.0 / simulation_hz)
				acks[id] = intent.sequence
	_snapshot_clock += snapshot_hz
	if _snapshot_clock >= simulation_hz:
		_snapshot_clock -= simulation_hz
		_snapshot_sequence += 1
		if roster.size() > 1:
			var data := Protocol.snapshot_packet(_revision, tick, _snapshot_sequence, positions, acks)
			if rpc(&"_snapshot", data) == OK:
				telemetry.account("upload", data.size() * (roster.size() - 1))
				if telemetry.active:
					telemetry.snapshot_count += 1
		snapshot_received.emit(tick)
	if started > 0:
		telemetry.tick_ms.append((Time.get_ticks_usec() - started) / 1000.0)

func _accept_intent(id: int, data: PackedByteArray) -> bool:
	if not hosting or not playing or not positions.has(id):
		return false
	var previous: Dictionary = _intents.get(id, {})
	var intent := Protocol.read_input(data, previous.get("sequence", 0))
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
	var state := Protocol.read_snapshot(data, _revision, _snapshot_sequence, tick, roster)
	if state.is_empty():
		return
	tick = state.tick
	_snapshot_sequence = state.sequence
	positions = state.positions
	acks = state.acks
	if telemetry.active:
		telemetry.snapshot_count += 1
	snapshot_received.emit(tick)

func _connected() -> void:
	local_id = multiplayer.get_unique_id()
	_send_control(1, ["hello", Protocol.VERSION, _name])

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
		_publish_roster()
		remote_left.emit(id)
	else:
		changed.emit()

func _publish_roster() -> void:
	_revision += 1
	var state := ["state", _revision, playing, roster, positions, tick, simulation_hz, snapshot_hz, input_hz]
	for id in roster:
		if id != 1:
			_send_control(id, state)
	changed.emit()

func _send_control(id: int, message: Array) -> void:
	var data := var_to_bytes(message)
	if rpc_id(id, &"_control", data) == OK:
		telemetry.account("upload", data.size())

@rpc("any_peer", "call_remote", "reliable", 3)
func _control(data: PackedByteArray) -> void:
	var sender := multiplayer.get_remote_sender_id()
	telemetry.account("download", data.size())
	if data.size() > 4096 or (hosting and (not _pending.has(sender) or data.size() > 256)) or (not hosting and sender != 1):
		return
	var message: Variant = bytes_to_var(data)
	if not message is Array or message.is_empty():
		return
	if hosting:
		_admit(sender, message)
	elif message[0] == "reject" and message.size() == 2:
		leave(str(message[1]), true)
	elif message[0] == "state" and message.size() == 9 and int(message[1]) > _revision:
		_revision = message[1]
		playing = message[2]
		roster = message[3]
		positions = message[4]
		tick = message[5]
		simulation_hz = message[6]
		snapshot_hz = message[7]
		input_hz = message[8]
		Engine.physics_ticks_per_second = simulation_hz
		admitted = roster.has(local_id)
		status = "Arena running." if playing else "Joined lobby."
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
	if message.size() != 3 or message[0] != "hello" or message[1] != Protocol.VERSION:
		return "Protocol mismatch. Run the same project build as the host."
	if playing:
		return "The arena has already started. Ask the host to open a new lobby."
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
