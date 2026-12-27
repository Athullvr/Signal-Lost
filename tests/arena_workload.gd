extends Node

const Session = preload("res://networking/session.gd")
const Navigation = preload("res://gameplay/hunter_navigation.gd")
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
var _hunter_marks := {}
var _hunter_checkpoints := {}
var _complete_checkpoints := {}
var _hunter_nav: Navigation
var _hunter_start_direction := Vector2.ZERO
var _rescue_tick := 0
var _first_hold_tick := -1
var _early_end := false
var _audit_intervals := false
var _audit_restaged := false
var _audit_next_usec := 0
var _audit_windows: Array[Dictionary] = []
var _audit_events: Array[Dictionary] = []
var _audit_motion := {"sampling_ticks": 0, "idle_ticks": 0, "moving_actor_ticks": 0,
	"sprint_actor_ticks": 0, "simultaneous_ticks": 0, "pursuit_ticks": 0}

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
	_audit_intervals = _host and bool(_config.get("audit_intervals", false))
	_deadline = Time.get_ticks_msec() + int((_config.warmup + _config.duration + 35) * 1000)
	Engine.max_fps = 60
	session.arena_mode = arguments[0] == "arena-bench"
	session.complete_mode = arguments[0] == "complete-bench"
	session.hunter_mode = arguments[0] in ["hunter-bench", "complete-bench"]
	if session.hunter_mode:
		session.hunter_changed.connect(_on_hunter_event)
	if session.complete_mode:
		session.complete_changed.connect(_on_complete_event)
	if not session.arena_mode:
		session.countdown_ms = int(_config.countdown_ms)
		session.active_ms = int(_config.active_ms)
	session.simulation_hz = int(_config.simulation_hz)
	session.input_hz = int(_config.input_hz)
	session.snapshot_hz = int(_config.snapshot_hz)
	session.enet_compression = bool(_config.get("enet_compression", session.enet_compression))
	session.compact_snapshots = bool(_config.get("compact_snapshots", session.compact_snapshots))
	session.input_suppression = bool(_config.get("input_suppression", session.input_suppression))
	Engine.physics_ticks_per_second = session.simulation_hz
	# Opt-in preview environment; every peer must allow it.
	var environment := OS.get_environment("SIGNAL_ENVIRONMENT").to_int()
	if environment != 0:
		session.allow_environment_previews = true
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
		var guest_port := int(_config.guest_ports[_slot - 1]) if _config.has("guest_ports") else int(_config.port)
		ok = session.join_game("Bench %d" % _slot, "127.0.0.1", guest_port)
	if not ok:
		_fail(session.status)
	elif _host and environment != 0 and not session.select_environment(environment):
		_fail("environment selection refused")

func _on_changed() -> void:
	if not session.arena_mode:
		var phase := session.round_state.phase
		if phase != _world_phase:
			_world_phase = phase
			match phase:
				Session.RoundState.Phase.COUNTDOWN:
					if session.complete_mode and session.round_state.id == 1:
						_hunter_nav = Navigation.new(session.world)
						if _host:
							session.hunter.grace_ticks = 9 * session.simulation_hz if _config.get("movement_probe", false) else 0
							session.hunter.rescue_ms = int(_config.hunter_rescue_ms)
							session.signal_round.configure_timings(
								int(_config.get("terminal_seconds", 2)),
								int(_config.get("relay_seconds", 6)),
								int(_config.get("exit_hold_ms", 400)),
								int(_config.get("door_open_ms", 1500)),
								int(_config.get("door_close_ms", 6000)),
								[2000, 7000],
								int(_config.get("blackout_duration_ms", 1200)),
								int(_config.get("battery_max_ms", 120000)))
					elif session.hunter_mode and session.round_state.id == 1:
						_hunter_nav = Navigation.new(session.world)
						if _host:
							session.hunter.grace_ticks = 0
							session.hunter.rescue_ms = int(_config.hunter_rescue_ms)
					print("WORLD map round=", session.round_state.id, " digest=", session.world.digest())
				Session.RoundState.Phase.ACTIVE:
					if session.complete_mode and session.round_state.id == 1 and _host:
						_stage_complete_encounter()
						if _config.get("keep_host_alive", false):
							# Keep one staged actor active until the real match clock expires.
							session.hunter.rows[1][3] = Time.get_ticks_msec() + session.active_ms
							print("AUDIT extended host immunity for staged endurance")
					elif session.hunter_mode and session.round_state.id == 1 and _host:
						_stage_hunter_encounter()
					if session.round_state.id == 2:
						if session.hunter_mode and (session.hunter_watermark != 0 or not session.hunter_holds.is_empty()):
							_fail("hunter state leaked into round two")
						if session.complete_mode and (session.map_revision != 0 or session.signal_round.fragments != 0):
							_fail("complete state leaked into round two")
						print("WORLD active round=2")
				Session.RoundState.Phase.ROUND_ENDED:
					if session.complete_mode:
						var outcome_name := _outcome_name(session.round_state.outcome)
						print("WORLD ended round=", session.round_state.id, " outcome=", outcome_name)
						if session.round_state.id == 1 and _audit_intervals:
							_audit_finish()
						if session.round_state.id == 1 and not _finished:
							var expiry_audit := bool(_config.get("measure_through_expiry", false))
							_early_end = not expiry_audit or session.round_state.outcome != Session.RoundState.Outcome.TIME_EXPIRED
							if _sample.is_empty() and session.telemetry.active:
								_sample = session.telemetry.finish(session.peer)
							if not _sample.is_empty():
								_record_checkpoint(session.tick)
								_write_sample(session.tick)
					else:
						if session.round_state.outcome != Session.RoundState.Outcome.TIME_EXPIRED or not _finished:
							_fail("procedural round ended before measurement or without expiry")
						print("WORLD expired round=", session.round_state.id)
						if session.round_state.id == 1 and _audit_intervals:
							_audit_finish()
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
	if not _started:
		return
	if _finished:
		if _config.get("defer_extraction", false) and session.playing and session.round_state.id == 1:
			_drive_complete_scenario()
		return
	if session.complete_mode:
		_drive_complete_scenario()
		if _audit_intervals and session.telemetry.active:
			_audit_motion_tick()
		return
	if session.hunter_mode:
		_drive_hunter_scenario()
		if _audit_intervals and session.telemetry.active:
			_audit_motion_tick()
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
	if _audit_intervals and session.telemetry.active and session.round_state.id == 1:
		var stamp := Time.get_ticks_usec()
		if stamp >= _audit_next_usec:
			_audit_take_sample()
			_audit_next_usec = stamp + 1_000_000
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
	# Keep measuring until the authentic round clock expires. Sample convergence
	# just before expiry, while peers still apply normal movement snapshots.
	if _config.get("measure_through_expiry", false):
		if Time.get_ticks_usec() - session.telemetry.started_usec >= 475_000_000:
			_record_checkpoint(tick)
		return
	if tick >= _end_tick() and _sample.is_empty():
		if _audit_intervals:
			_audit_take_sample()
		_sample = session.telemetry.finish(session.peer)
	var wait_rescue := session.hunter_mode and not session.complete_mode
	if tick > _end_tick() and (not wait_rescue or _rescue_tick > 0):
		_record_checkpoint(tick)
	var convergence_end := _end_tick() if not wait_rescue else maxi(_rescue_tick, _end_tick())
	if tick >= convergence_end + session.simulation_hz and (not wait_rescue or _rescue_tick > 0):
		_write_sample(tick)

func _record_checkpoint(tick: int) -> void:
	if session.complete_mode and session.signal_round != null:
		_complete_checkpoints[str(tick)] = [
			session.map_revision, session.world.digest(), session.signal_round.completed_mask,
			session.signal_round.fragments, session.signal_round.exit_unlocked,
		]
	if session.hunter_mode:
		if not session.valid_position(session.hunter_position):
			_fail("invalid hunter pose")
			return
		var ledger := {}
		for id in session.hunter_rows:
			var row: Array = session.hunter_rows[id]
			ledger[str(id)] = [row[0], row[1], row[4]]
		_hunter_checkpoints[str(tick)] = [session.hunter_watermark,
			[session.hunter_position.x, session.hunter_position.y], ledger]
	var comparable := {}
	for id in session.positions:
		var position: Vector2 = session.positions[id]
		comparable[str(id)] = [position.x, position.y]
	_checkpoints[str(tick)] = comparable

func _outcome_name(outcome: int) -> String:
	match outcome:
		Session.RoundState.Outcome.VICTORY:
			return "VICTORY"
		Session.RoundState.Outcome.PARTIAL_ESCAPE:
			return "PARTIAL_ESCAPE"
		Session.RoundState.Outcome.DEFEAT:
			return "DEFEAT"
		Session.RoundState.Outcome.TIME_EXPIRED:
			return "TIME_EXPIRED"
	return "NONE"

func _end_tick() -> int:
	return roundi((_config.warmup + _config.duration) * session.simulation_hz)

func _write_sample(tick: int) -> void:
	var expected_moved := session.roster.size() if _config.workload == "mixed" else 0
	if _sample.is_empty() or (not session.hunter_mode and _moved.size() != expected_moved) or _seen_snapshots < 2:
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
	if session.hunter_mode:
		if not session.complete_mode and not (_hunter_marks.has("capture") and _hunter_marks.has("hold_cancel") and _hunter_marks.has("rescue")):
			_fail("missing capture, hold interruption or rescue")
			return
		if not session.complete_mode and _host and not session.hunter.transitions.has(Session.Hunter.Mode.PURSUE):
			_fail("hunter did not pursue")
			return
		_sample["hunter_checkpoints"] = _hunter_checkpoints
		_sample["hunter_events"] = _hunter_marks
	if session.complete_mode:
		_sample["map_revision"] = session.map_revision
		_sample["complete_checkpoints"] = _complete_checkpoints
		_sample["fragments"] = session.signal_round.fragments if session.signal_round != null else 0
		_sample["exit_unlocked"] = session.signal_round.exit_unlocked if session.signal_round != null else false
		_sample["complete_watermark"] = session.hunter_watermark
		_sample["early_end"] = _early_end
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
	if _audit_intervals and session.playing and session.complete_mode:
		# The primary sample is already serialized. Keep a separate extraction
		# segment to observe reliable events after the convergence checkpoint.
		session.telemetry.active = true
		_audit_next_usec = 0
		_audit_take_sample()

func _command(name: String) -> String:
	return _output.path_join(name)

func _on_ended(reason: String) -> void:
	var planned_host_shutdown := not _host and reason == "Host disconnected." \
		and FileAccess.file_exists(_command("close-0"))
	if _finished and (_planned_leave or planned_host_shutdown):
		print("ARENA exit slot=", _slot, " reason=", reason)
		get_tree().quit(0)
	else:
		_fail(reason)

func _fail(reason: String) -> void:
	printerr("ARENA failure: ", reason)
	set_process(false)
	set_physics_process(false)
	get_tree().quit(1)

# Benchmark-only staging on the generated map. Contact, perception, held intent
# and all lifecycle transitions still execute in the production host tick.
func _stage_hunter_encounter() -> void:
	var cell := _hunter_nav.cell(session.hunter.position)
	for step in DIRECTIONS:
		var tile := session.world.coordinates(cell) + Vector2i(step)
		if session.world.floor_at(tile):
			var point := session.world.center(session.world.index(tile))
			if not session.positions.values().has(point):
				session.positions[1] = point
				_hunter_start_direction = -step
				_stage_rescuer()
				return
	_fail("no approach to hunter spawn")

func _stage_rescuer() -> void:
	var site := session.hunter._holding_site(session.positions)
	if site < 0:
		return
	var rescuer := 0
	for id: int in session.roster:
		if session.roster[id] == "Bench 1":
			rescuer = id
	if not rescuer:
		return
	var map := session.world
	for step in Navigation.Maze.DIRECTIONS:
		var tile := map.coordinates(site) + step
		if map.floor_at(tile):
			var point := map.center(map.index(tile))
			if not session.positions.values().has(point):
				session.positions[rescuer] = point
				return

func _on_hunter_event(kind: String, snapped: Array) -> void:
	if session.round_state.id != 1 or kind == "checkpoint":
		return
	if _audit_intervals:
		_audit_events.append({"tick": session.tick, "hunter_event": kind})
	if kind in ["capture", "hold_begin", "hold_cancel", "rescue", "escape"]:
		print("HUNTER event=", kind, " sequence=", session.hunter_watermark, " tick=", session.tick)
	if kind == "capture" and snapped.has(1):
		_hunter_marks[kind] = session.hunter_watermark
	elif kind == "hold_cancel" and _hunter_marks.has("capture"):
		_hunter_marks[kind] = session.hunter_watermark
	elif kind == "rescue" and snapped.has(1):
		_hunter_marks[kind] = session.hunter_watermark
		_rescue_tick = session.tick

func _drive_hunter_scenario() -> void:
	session.direction = Vector2.ZERO
	session.interact = false
	session.sprint = true
	if _host and session.tick < 7:
		session.direction = _hunter_start_direction
	if _slot != 1 or not session.positions.has(1) or not session.positions.has(session.local_id):
		return
	if session.hunter_rows.get(1, [0])[0] != Session.Hunter.Status.CAPTURED:
		return
	var at: Vector2 = session.positions[session.local_id]
	var destination: Vector2 = session.positions[1]
	if at.distance_to(destination) <= 35.0 and _hunter_nav.visible(at, destination):
		if _first_hold_tick < 0 and session.hunter_holds.has(session.local_id):
			_first_hold_tick = session.tick
		session.interact = _first_hold_tick < 0 or session.tick >= _first_hold_tick + session.simulation_hz / 2.0
		return
	var goal := _hunter_nav.cell(destination)
	if _hunter_nav.goal != goal:
		_hunter_nav.refresh(at)
		if not _hunter_nav.route(goal):
			return
	var next := _hunter_nav.move(at, 220.0, 1.0 / session.simulation_hz, destination, 7.0)
	session.direction = (next - at).normalized()

func _on_complete_event(kind: String) -> void:
	if session.round_state.id == 1 and kind != "checkpoint":
		if _audit_intervals:
			_audit_events.append({"tick": session.tick, "complete_event": kind})
		print("COMPLETE event=", kind, " sequence=", session.hunter_watermark, " rev=", session.map_revision, " frags=", session.signal_round.fragments if session.signal_round != null else 0)

func _stage_complete_encounter() -> void:
	# Stage players near their assigned stations/pads on the generated map.
	# No completion, rescue or escape state is injected.
	var sr := session.signal_round
	if sr == null:
		return
	var ids := session.roster.keys()
	ids.sort()
	var st_count := sr.stations.size()
	for i in range(ids.size()):
		var peer_id: int = ids[i]
		if i < st_count:
			var pads: PackedInt32Array = sr.stations[i].pads
			session.positions[peer_id] = session.world.center(pads[0])
		elif i == st_count and sr.stations[st_count - 1].is_relay:
			var pads: PackedInt32Array = sr.stations[st_count - 1].pads
			session.positions[peer_id] = session.world.center(pads[1])

func _drive_complete_scenario() -> void:
	session.direction = Vector2.ZERO
	session.interact = false
	session.sprint = false
	if session.signal_round == null or not session.positions.has(session.local_id):
		return
	if _config.get("movement_probe", false) and session.tick < 9 * session.simulation_hz:
		# Stage stable idle, constant walk intent, then repeated sprint turns.
		if session.tick >= 3 * session.simulation_hz:
			session.direction = Vector2.RIGHT
		if session.tick >= 6 * session.simulation_hz:
			session.sprint = true
			session.direction = DIRECTIONS[int(session.tick / 30.0) % DIRECTIONS.size()]
		return
	if _host and _config.get("movement_probe", false) and not _audit_restaged:
		_audit_restaged = true
		_stage_complete_encounter()
	var sr := session.signal_round
	# Toggle flashlight during blackout window.
	session.flashlight = sr.blackout_active or (session.tick >= 120 and session.tick < 240)
	var row: Array = session.hunter_rows.get(session.local_id, [0])
	if row[0] != Session.Hunter.Status.ACTIVE:
		return
	# If exit unlocked, move to exit and hold E to extract.
	if sr.exit_unlocked:
		var gate := session.world.center(session.world.exit_cell)
		var at: Vector2 = session.positions[session.local_id]
		if at.distance_to(gate) <= 35.0:
			# Keep the extraction interaction out of the measurement and checkpoint windows.
			session.interact = not _config.get("defer_extraction", false) or _finished
			return
		var goal := _hunter_nav.cell(gate)
		if _hunter_nav.goal != goal:
			_hunter_nav.refresh(at)
			_hunter_nav.route(goal)
		var next := _hunter_nav.move(at, 125.0, 1.0 / session.simulation_hz, gate, 7.0)
		session.direction = (next - at).normalized()
		return
	# Otherwise hold E when on a station pad.
	var at: Vector2 = session.positions[session.local_id]
	for st: Dictionary in sr.stations:
		if (sr.completed_mask & (1 << int(st.id))) != 0:
			continue
		for pad: int in st.pads:
			if at.distance_to(session.world.center(pad)) <= 35.0:
				session.interact = true
				return



func _audit_motion_tick() -> void:
	var moving := 0
	for id in session._intents:
		var intent: Dictionary = session._intents[id]
		if session.hunter.active(id) and session.tick - int(intent.tick) <= ceili(session.simulation_hz * 0.25):
			var direction: Vector2 = intent.direction
			if not direction.is_zero_approx():
				moving += 1
				_audit_motion.sprint_actor_ticks += int(intent.sprint)
	_audit_motion.sampling_ticks += 1
	_audit_motion.moving_actor_ticks += moving
	_audit_motion.idle_ticks += int(moving == 0)
	_audit_motion.simultaneous_ticks += int(moving >= 2)
	_audit_motion.pursuit_ticks += int(session.hunter.mode == Session.Hunter.Mode.PURSUE)

func _audit_take_sample() -> void:
	var telemetry := session.telemetry
	if not telemetry.active or session.peer == null:
		return
	# Read the normal pop-and-accumulate counters at the bin boundary; the
	# regular telemetry poll still samples transport RTT independently.
	telemetry._read_transport(session.peer, true)
	_audit_windows.append({
		"tick": session.tick,
		"elapsed_s": (Time.get_ticks_usec() - telemetry.started_usec) / 1e6,
		"enet": telemetry.transport.duplicate(), "app": telemetry.application.duplicate(),
		"packets": telemetry.packets.duplicate(), "motion": _audit_motion.duplicate(),
		"phase": "extraction" if _finished else "primary",
	})

func _audit_finish() -> void:
	_audit_take_sample()
	var file := FileAccess.open(_output.path_join("intervals-host.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"samples": _audit_windows, "events": _audit_events}))
