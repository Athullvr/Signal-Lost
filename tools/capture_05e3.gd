extends "res://tools/capture_05d.gd"

# Staged Hollow Woods screenshots: real session state through the normal ArenaView at
# 1280x720 and gameplay zoom. No HUD; positions and states are set by hand.

const Environments = preload("res://gameplay/environment_registry.gd")
const WoodsSectors = preload("res://ui/woods_sectors.gd")

func _run() -> void:
	var out := "docs/screenshots/phase-05e3-screenshots"
	DirAccess.make_dir_recursive_absolute(out)
	auto_accept_quit = false
	_session = Session.new()
	_session.complete_mode = true
	_session.hunter_mode = true
	_session.hosting = true
	_session.local_id = 1
	_session.roster = {1: "Host", 2: "Crew"}
	var seed := _best_seed()
	_session.world = Maze.generate(seed, Maze.VERSION, Maze.defaults(7, Environments.Id.WOODS))
	print("SEED ", seed)
	_session.signal_round = SignalRound.new(_session.world, _session.roster, 60, 1,
		SignalRound.build_descriptor(_session.world), _session.world.digest(), 0)
	_session.hunter = Hunter.new(_session.world, _session.roster, 60)
	_session.hunter_ready = true
	_session.complete_ready = true
	_session.round_state.begin(1, 0, 1000)
	_session.round_state.transition(1, Session.RoundState.Phase.COUNTDOWN, 0, 600, Session.RoundState.Outcome.NONE)
	_session.round_state.transition(1, Session.RoundState.Phase.ACTIVE, 600, 480000, Session.RoundState.Outcome.NONE)
	_session.playing = true
	_session.hunter_position = Vector2(-4096, -4096)
	_session.hunter_rows = {1: [Hunter.Status.ACTIVE, -1, 0, 0, ""], 2: [Hunter.Status.ACTIVE, -1, 0, 0, ""]}
	_session.positions = {1: _session.world.center(_session.world.spawns[0]), 2: _session.world.center(_session.world.spawns[1])}
	root.add_child(_session)
	_session.set_physics_process(false)
	_session.set_process(false)
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = ArenaView.new()
	_view.session = _session
	_viewport.add_child(_view)
	var map := _session.world
	var sr := _session.signal_round
	var digest := map.digest()

	for shot: Array in [[0, "01-dense-woodland"], [1, "03-abandoned-cabin"], [2, "04-field-station"],
			[3, "05-rocky-clearing"], [4, "12-checkpoint-clearing"]]:
		_stage_room(shot[0])
		await _settle(1.8)
		_shot(out, shot[1])
	_stage_corridor()
	await _settle(1.8)
	_shot(out, "02-winding-path")

	sr.station_state[0] = SignalRound.StationState.WORKING
	sr.station_rate[0] = 1
	sr.station_work[0] = sr.station_target[0] / 2
	var relay: Dictionary = sr.stations.back()
	sr.station_state[relay.id] = SignalRound.StationState.WORKING
	sr.station_rate[relay.id] = 3
	sr.station_work[relay.id] = sr.station_target[relay.id] / 3
	var pad := map.center(sr.stations[0].pads[0])
	var beside := _neighbor(sr.stations[0].pads[0])
	_place(beside, pad, (pad - beside).normalized())
	_view._laboratory.refresh_markers()
	await _settle(1.0)
	_shot(out, "06-active-terminal")
	var relay_pad := map.center(relay.pads[0])
	var relay_side := _neighbor(relay.pads[0])
	_place(relay_side, relay_pad, (relay_pad - relay_side).normalized())
	await _settle(0.8)
	_shot(out, "06b-active-relay")

	_stage_emitter(_view._laboratory.sectors.mist[0])
	await _settle(2.0)
	_shot(out, "07-flashlight-mist")

	sr.blackout_active = true
	sr.blackout_end_ms = Time.get_ticks_msec() + 20000
	_stage_room(2)
	await _settle(1.5)
	_shot(out, "09-emergency-blackout")
	sr.blackout_active = false

	var gate := map.center(map.exit_cell)
	var near_gate := _neighbor(map.exit_cell)
	_place(near_gate, near_gate, (gate - near_gate).normalized())
	_view._laboratory.refresh_markers()
	await _settle(1.0)
	_shot(out, "10a-evacuation-gate-locked")
	sr.completed_mask = 127
	sr.fragments = sr.required_fragments
	sr.exit_unlocked = true
	_view._laboratory.refresh_markers()
	await _settle(0.5)
	_shot(out, "10-evacuation-gate-open")

	# Hunter visibility: in the beam, then the same pose with the lamp off.
	_stage_corridor()
	var from: Vector2 = _session.positions[1]
	var facing: Vector2 = _view._local_facing
	_session.hunter_position = from + facing * 130.0
	_view._hunter_from = _session.hunter_position
	_view._hunter_to = _session.hunter_position
	_view._has_hunter = true
	await _settle(0.8)
	var lit: bool = _view._actors._hunter_sprite.visible
	_shot(out, "08-hunter-visible")
	sr.lamps[1].on = false
	await _settle(0.5)
	print("HUNTER lit=", lit, " dark=", _view._actors._hunter_sprite.visible)
	_shot(out, "08b-hunter-hidden-lamp-off")
	_session.hunter_position = Vector2(-4096, -4096)
	_view._hunter_from = _session.hunter_position
	_view._hunter_to = _session.hunter_position

	if sr.door_cell >= 0:
		var a := map.center(sr.door_endpoints[0])
		var b := map.center(sr.door_endpoints[1])
		_place(a, a, (b - a).normalized())
		await _settle(1.2)
		_shot(out, "13-barrier-closed")
		map.tiles[sr.door_cell] = 1
		sr.door_value = 1
		sr.map_revision = 1
		_session.map_revision = 1
		_view._laboratory.show_map(map, 1, sr)
		_view._sync_lighting_grid(map)
		_place(a, a, (b - a).normalized())
		await _settle(1.2)
		_shot(out, "14-barrier-open")
		map.tiles[sr.door_cell] = 0
		print("SHUTTER digest restored=", map.digest() == digest)

	_view.set_low_lighting(true)
	_stage_room(2)
	await _settle(1.5)
	_shot(out, "11-low-graphics")
	_view.set_low_lighting(false)

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_stage_room(2)
	RenderingServer.viewport_set_measure_render_time(_viewport.get_viewport_rid(), true)
	await _settle(1.0)
	var frames: Array[float] = []
	var gpu: Array[float] = []
	var last := Time.get_ticks_usec()
	while frames.size() < 900:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_viewport.get_viewport_rid()))
	frames.sort()
	gpu.sort()
	print("PERF woods n=900 frame p50=%.3f p95=%.3f p99=%.3f gpu p50=%.3f p95=%.3f draws=%d size=%s vsync=off max_fps=0 balanced" % [
		frames[450], frames[855], frames[891], gpu[450], gpu[855],
		RenderingServer.viewport_get_render_info(_viewport.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_viewport.size])
	quit(0)

# First seed whose 7-player bunker shows all five identities and has a shutter.
func _best_seed() -> int:
	for seed in range(2000):
		var map: Maze = Maze.generate(seed, Maze.VERSION, Maze.defaults(7, Environments.Id.WOODS))
		if map == null:
			continue
		var descriptor := SignalRound.build_descriptor(map)
		var state := SignalRound.new(map, {1: "a"}, 60, 1, descriptor, map.digest(), 0)
		var seen := {}
		for room: Dictionary in WoodsSectors.build_woods(map, state).rooms:
			seen[room.sector] = true
		if seen.size() == 5 and state.door_cell >= 0:
			return seed
	return 7

func _shot(out: String, label: String) -> void:
	var image := _viewport.get_texture().get_image()
	print("SAVED ", label, " err=", image.save_png(out.path_join(label + ".png")))
