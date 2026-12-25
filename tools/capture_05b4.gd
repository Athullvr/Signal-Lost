extends SceneTree

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const Session = preload("res://networking/session.gd")
const ArenaView = preload("res://ui/arena_view.gd")

const OUT_DIR := "docs/screenshots/phase-05b4-screenshots"

var _session: Session
var _view: ArenaView
var _step := 0
var _wait := 0
var _frames: Array[float] = []
var _last_usec := 0
var _measuring := false

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	RenderingServer.set_default_clear_color(Color("#080B0D"))
	_session = Session.new()
	_session.complete_mode = true
	_session.hunter_mode = true
	_session.hosting = true
	_session.development = true
	_session.local_id = 1
	_session.roster = {1: "Host", 2: "Crew"}
	_session.world = Maze.generate(2026, Maze.VERSION, Maze.defaults(4))
	var desc := SignalRound.build_descriptor(_session.world)
	_session.signal_round = SignalRound.new(_session.world, _session.roster, 60, 1, desc, _session.world.digest(), 0)
	_session.hunter = Hunter.new(_session.world, _session.roster, 60)
	_session.hunter_ready = true
	_session.complete_ready = true
	_session.round_state.begin(1, 0, 1000)
	_session.round_state.transition(1, Session.RoundState.Phase.COUNTDOWN, 0, 600, Session.RoundState.Outcome.NONE)
	_session.round_state.transition(1, Session.RoundState.Phase.ACTIVE, 600, 480000, Session.RoundState.Outcome.NONE)
	_session.playing = true
	_session.positions = {1: _session.world.center(_session.world.spawns[0]), 2: _session.world.center(_session.world.spawns[1])}
	_session.hunter_position = _session.world.center(_session.world.hunters[0])
	_session.hunter_rows = {1: [Hunter.Status.ACTIVE, -1, 0, 0, ""], 2: [Hunter.Status.ACTIVE, -1, 0, 0, ""]}
	_session.signal_round.lamps[1].on = true
	_session.signal_round.lamps[1].charge_ms = 120000
	_session.signal_round.lamps[1].anchor_ms = Time.get_ticks_msec()
	root.add_child(_session)
	_session.set_physics_process(false)
	_session.set_process(false)
	_view = ArenaView.new()
	_view.session = _session
	root.add_child(_view)

func _place(p1: Vector2, p2: Vector2, hp: Vector2, facing: Vector2, lamp_on := true) -> void:
	_session.positions[1] = p1
	_session.positions[2] = p2
	_session.hunter_position = hp
	_session.direction = facing
	_view._local_facing = facing
	_session.signal_round.lamps[1].on = lamp_on
	_session.signal_round.lamps[1].anchor_ms = Time.get_ticks_msec()
	_view.accept_snapshot(_session.tick + 1)
	_view._hunter_from = hp
	_view._hunter_to = hp
	_view._from.clear()
	_session.tick += 1

func _process(_delta: float) -> bool:
	if _measuring:
		var now := Time.get_ticks_usec()
		if _last_usec > 0:
			_frames.append((now - _last_usec) / 1000.0)
		_last_usec = now
		if _frames.size() >= 360:
			_frames.sort()
			print("PERF_05B4 n=%d p50=%.3f p95=%.3f p99=%.3f max=%.3f" % [
				_frames.size(), _frames[179], _frames[341], _frames[356], _frames[-1]])
			print("CAPTURE_05B4 DONE")
			quit(0)
			return true
		return false
	_wait += 1
	if _wait < 6:
		return false
	_wait = 0
	var map := _session.world
	var sr := _session.signal_round
	var t0 := map.center(sr.stations[0].pads[0])
	var r0 := map.center(sr.stations[2].pads[0])
	var r1 := map.center(sr.stations[2].pads[1])
	var gate := map.center(map.exit_cell)
	var ep0 := map.center(sr.door_endpoints[0])
	var ep1 := map.center(sr.door_endpoints[1])
	match _step:
		0:
			_session.set_physics_process(false)
			_session.set_process(false)
			# 1. Survivor in normally illuminated corridor + terminal + visible hunter slice
			_place(t0 + Vector2(36, 0), t0 + Vector2(84, 0), t0 + Vector2(140, 0), Vector2.RIGHT, true)
			sr.station_state[0] = SignalRound.StationState.WORKING
			sr.station_work[0] = 180
			_view._laboratory.refresh_markers()
		1:
			_save("01-survivor-terminal-working.png")
			# 2. Visible hunter in open shortcut doorway
			map.tiles[sr.door_cell] = 1
			sr.door_value = 1
			sr.map_revision = 1
			_session.map_revision = 1
			_place(ep0, t0, ep1, (ep1 - ep0).normalized(), true)
			_view._laboratory.show_map(map, 1, sr)
			_view._sync_lighting_grid(map)
		2:
			_save("02-hunter-visible-open-door.png")
			# 3. Hunter hidden behind closed shortcut door
			map.tiles[sr.door_cell] = 0
			sr.door_value = 0
			sr.map_revision = 2
			_session.map_revision = 2
			_place(ep0, t0, ep1, (ep1 - ep0).normalized(), true)
			_view._laboratory.show_map(map, 2, sr)
			_view._sync_lighting_grid(map)
		3:
			_save("03-hunter-hidden-closed-door.png")
			# 4. Captured survivor & rescue presentation (place rescuer on valid neighbor floor)
			var r_floor := r0 + Vector2(48, 0)
			for step in Maze.DIRECTIONS:
				var nb := map.coordinates(sr.stations[2].pads[0]) + step
				if map.floor_at(nb):
					r_floor = map.center(map.index(nb))
					break
			_session.hunter_rows[2] = [Hunter.Status.CAPTURED, sr.stations[2].pads[0], Time.get_ticks_msec() + 34000, 0, ""]
			_place(r_floor, r0, t0 + Vector2(300, 0), (r0 - r_floor).normalized(), true)
		4:
			_save("04-captured-rescue.png")
			# 5. Cooperative relay interaction (2 operators, rate 3)
			_session.hunter_rows[2] = [Hunter.Status.ACTIVE, -1, 0, 0, ""]
			sr.station_state[2] = SignalRound.StationState.WORKING
			sr.station_rate[2] = 3
			sr.station_work[2] = 540
			_place(r0, r1, t0 + Vector2(300, 0), (r1 - r0).normalized(), true)
			_view._laboratory.refresh_markers()
		5:
			_save("05-coop-relay.png")
			# 6. Locked exit bulkhead (stand on valid adjacent floor cell)
			var g_floor := gate
			for step in Maze.DIRECTIONS:
				var nb := map.coordinates(map.exit_cell) + step
				if map.floor_at(nb):
					g_floor = map.center(map.index(nb))
					break
			sr.exit_unlocked = false
			_place(g_floor, t0, t0 + Vector2(300, 0), (gate - g_floor).normalized(), true)
			_view._laboratory.refresh_markers()
		6:
			_save("06-exit-locked.png")
			# 7. Unlocked exit bulkhead
			var g_floor2 := gate
			for step in Maze.DIRECTIONS:
				var nb := map.coordinates(map.exit_cell) + step
				if map.floor_at(nb):
					g_floor2 = map.center(map.index(nb))
					break
			sr.exit_unlocked = true
			sr.completed_mask = 7
			sr.fragments = 3
			_place(g_floor2, t0, t0 + Vector2(300, 0), (gate - g_floor2).normalized(), true)
			_view._laboratory.refresh_markers()
		7:
			_save("07-exit-unlocked.png")
			# 8. Blackout with survivor + lamp on + nearby terminal
			sr.blackout_active = true
			sr.blackout_end_ms = Time.get_ticks_msec() + 8000
			_place(t0 + Vector2(32, 0), t0 + Vector2(72, 0), t0 + Vector2(300, 0), Vector2.LEFT, true)
			for _i in range(18):
				_view._lighting.update_view(_session.positions[1], Vector2.LEFT, sr, 1, true, Time.get_ticks_msec(), 0.02, Vector2.ZERO)
		8:
			_save("08-blackout-active.png")
			_measuring = true
			_last_usec = Time.get_ticks_usec()
			return false
	_step += 1
	return false

func _save(filename: String) -> void:
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		printerr("Empty image for ", filename)
		return
	var path := OUT_DIR.path_join(filename)
	img.save_png(path)
	print("SAVED ", path, " size=", img.get_width(), "x", img.get_height())
