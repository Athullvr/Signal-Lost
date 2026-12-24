extends Node

const Session = preload("res://networking/session.gd")
const DIRECTIONS := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]

var session: Session
var arguments: PackedStringArray
var _config: Dictionary
var _host := false
var _slot := 0
var _output := ""
var _started := false
var _finished := false
var _planned_leave := false
var _starting_positions := {}
var _moved := {}
var _checkpoints := {}
var _sample := {}
var _measuring := false
var _deadline := 0
var _seen_snapshots := 0
var _last_frame_usec := 0
var _world_phase := -1
var _second_started := false

func _ready() -> void:
	process_physics_priority = -10
	if arguments.size() != 4:
		_fail("expected arena-bench or procedural-bench CONFIG SLOT OUTPUT")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(arguments[1]))
	if not parsed is Dictionary:
		_fail("invalid benchmark configuration")
		return
	_config = parsed
	_slot = arguments[2].to_int()
	_host = _slot == 0
	_output = arguments[3]
	_deadline = Time.get_ticks_msec() + int((_config.warmup + _config.duration + 35) * 1000)
	Engine.max_fps = 60
	session.arena_mode = arguments[0] == "arena-bench"
	if not session.arena_mode:
		session.countdown_ms = int(_config.countdown_ms)
		session.active_ms = int(_config.active_ms)
	session.simulation_hz = int(_config.simulation_hz)
	session.input_hz = int(_config.input_hz)
	session.snapshot_hz = int(_config.snapshot_hz)
	Engine.physics_ticks_per_second = session.simulation_hz
	session.changed.connect(_on_changed)
	session.snapshot_received.connect(_on_snapshot)
	session.remote_left.connect(func(id: int): print("ARENA client_left id=", id, " roster=", session.roster.size()))
	session.session_ended.connect(_on_ended)
	var ok := false
	if _host:
		ok = session.host_game("Bench 0", "127.0.0.1", int(_config.port), true)
		if ok:
			print("ARENA ready port=", _config.port)
	else:
		ok = session.join_game("Bench %d" % _slot, "127.0.0.1", int(_config.port))
	if not ok:
		_fail(session.status)

func _on_changed() -> void:
	if not session.arena_mode:
		var phase := session.round_state.phase
		if phase != _world_phase:
			_world_phase = phase
			match phase:
				Session.RoundState.Phase.COUNTDOWN:
					print("WORLD map round=", session.round_state.id, " digest=", session.world.digest())
				Session.RoundState.Phase.ACTIVE:
					if session.round_state.id == 2:
						print("WORLD active round=2")
				Session.RoundState.Phase.ROUND_ENDED:
					if session.round_state.outcome != Session.RoundState.Outcome.TIME_EXPIRED or not _finished:
						_fail("procedural round ended before measurement or without expiry")
					print("WORLD expired round=", session.round_state.id)
				Session.RoundState.Phase.LOBBY:
					if session.round_state.id == 1 and session.world == null and session.positions.is_empty():
						print("WORLD reset round=1")
	if _finished and session.playing:
		print("ARENA final_roster count=", session.roster.size())
	if session.admitted and not session.playing:
		print("ARENA roster count=", session.roster.size())
	if session.playing and not _started:
		if session.roster.size() != int(_config.players) or session.positions.size() != session.roster.size():
			_fail("initial roster or spawn count mismatch")
			return
		var distinct := {}
		for id in session.positions:
			var point: Vector2 = session.positions[id]
			if not session.valid_position(point) or distinct.has(point):
				_fail("invalid or duplicate spawn")
				return
			distinct[point] = true
		_started = true
		_starting_positions = session.positions.duplicate()
		print("ARENA started roster=", session.roster.size())
		if _config.warmup == 0:
			session.telemetry.begin(session.peer)

func _physics_process(_delta: float) -> void:
	if not _started or _finished:
		return
	var phase_seconds := float(session.tick) / session.simulation_hz
	var segment := 0 if phase_seconds < 2.25 else 1 + floori((phase_seconds - 2.25) / 0.8)
	# Seed fixes the common first direction; every actor then follows the same
	# timed direction schedule with an individual sprint phase.
	var direction_index := posmod(segment + int(_config.seed), DIRECTIONS.size())
	if segment == 0:
		direction_index = 0
	var moving: bool = _config.workload == "mixed" and phase_seconds >= 0.25 and segment % 8 != 7
	session.direction = DIRECTIONS[direction_index] if moving else Vector2.ZERO
	session.sprint = (_slot + segment) % 3 != 2
	if _host and session.tick >= _end_tick():
		session.moves_enabled = false

func _process(_delta: float) -> void:
	if Time.get_ticks_msec() >= _deadline:
		_fail("workload deadline expired")
		return
	if _host and session.can_start() and session.roster.size() == int(_config.players):
		if not _started and FileAccess.file_exists(_command("start")):
			if not session.start_game(-1 if session.arena_mode else int(_config.seed)):
				_fail(session.status)
		elif _finished and not session.arena_mode and not _second_started and FileAccess.file_exists(_command("restart")):
			_second_started = true
			session.active_ms = Session.RoundState.ACTIVE_MS
			if not session.start_game((int(_config.seed) + 1) & 0xffffffff):
				_fail(session.status)
	if _host and _finished and session.round_state.id == 1 and FileAccess.file_exists(_command("return")):
		session.return_to_lobby()
	if DisplayServer.get_name() != "headless":
		var now := Time.get_ticks_usec()
		if session.telemetry.active and _last_frame_usec != 0:
			session.telemetry.frame_ms.append((now - _last_frame_usec) / 1000.0)
		_last_frame_usec = now
	if _finished and not _planned_leave and FileAccess.file_exists(_command("close-%d" % _slot)):
		_planned_leave = true
		session.leave("benchmark complete")

func _on_snapshot(tick: int) -> void:
	if not _started or _finished:
		return
	_seen_snapshots += 1
	if session.roster.size() != int(_config.players) or session.positions.size() != session.roster.size():
		_fail("unexpected roster change during workload")
		return
	for id in session.positions:
		var point: Vector2 = session.positions[id]
		if not session.valid_position(point):
			_fail("invalid authoritative position")
			return
		if point.distance_to(_starting_positions[id]) > 1.0:
			_moved[id] = true
	var warmup_tick := roundi(_config.warmup * session.simulation_hz)
	if tick >= warmup_tick and not _measuring:
		_measuring = true
		if not session.telemetry.active:
			session.telemetry.begin(session.peer)
	if tick >= _end_tick() and _sample.is_empty():
		_sample = session.telemetry.finish(session.peer)
	if tick > _end_tick():
		var comparable := {}
		for id in session.positions:
			var position: Vector2 = session.positions[id]
			comparable[str(id)] = [position.x, position.y]
		_checkpoints[str(tick)] = comparable
	if tick >= _end_tick() + session.simulation_hz:
		_write_sample(tick)

func _end_tick() -> int:
	return roundi((_config.warmup + _config.duration) * session.simulation_hz)

func _write_sample(tick: int) -> void:
	var expected_moved := session.roster.size() if _config.workload == "mixed" else 0
	if _sample.is_empty() or _moved.size() != expected_moved or _seen_snapshots < 2:
		_fail("missing measurement or unexpected actor movement")
		return
	if int(session.acks.get(session.local_id, 0)) <= 0:
		_fail("no processed input acknowledgement")
		return
	_sample["role"] = "host" if _host else "client"
	_sample["peer_id"] = session.local_id
	_sample["slot"] = _slot
	_sample["roster"] = session.roster
	_sample["end_tick"] = tick
	_sample["checkpoints"] = _checkpoints
	_sample["display"] = DisplayServer.get_name()
	var temporary := _output.path_join("peer-%d.json.tmp" % _slot)
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		_fail("could not write raw telemetry")
		return
	file.store_string(JSON.stringify(_sample))
	file.close()
	if DirAccess.rename_absolute(temporary, _output.path_join("peer-%d.json" % _slot)) != OK:
		_fail("could not publish raw telemetry")
		return
	_finished = true
	print("ARENA measured slot=", _slot, " tick=", tick)

func _command(name: String) -> String:
	return _output.path_join(name)

func _on_ended(reason: String) -> void:
	if _finished and (_planned_leave or (not _host and reason == "Host disconnected.")):
		print("ARENA exit slot=", _slot, " reason=", reason)
		get_tree().quit(0)
	else:
		_fail(reason)

func _fail(reason: String) -> void:
	printerr("ARENA failure: ", reason)
	set_process(false)
	set_physics_process(false)
	get_tree().quit(1)
