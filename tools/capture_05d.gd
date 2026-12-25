extends SceneTree

# Stages real session state through the normal ArenaView at a fixed 1280x720 and
# saves gameplay-zoom screenshots, then samples frame timing with and without 05D.

const Maze = preload("res://gameplay/maze.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const Session = preload("res://networking/session.gd")
const ArenaView = preload("res://ui/arena_view.gd")
const Sectors = preload("res://ui/lab_sectors.gd")

const OUT := "docs/screenshots/phase-05-acceptance-screenshots"
const SIZE := Vector2i(1280, 720)

var _session: Session
var _view: ArenaView
var _viewport: SubViewport

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	# A compositor close request must not truncate the capture set silently.
	auto_accept_quit = false
	root.close_requested.connect(func(): print("NOTE ignored window close request"))
	RenderingServer.set_default_clear_color(Color("#080B0D"))
	_session = Session.new()
	_session.complete_mode = true
	_session.hunter_mode = true
	_session.hosting = true
	_session.local_id = 1
	_session.roster = {1: "Host", 2: "Crew"}
	_session.world = Maze.generate(7, Maze.VERSION, Maze.defaults(7))
	var descriptor := SignalRound.build_descriptor(_session.world)
	_session.signal_round = SignalRound.new(_session.world, _session.roster, 60, 1, descriptor, _session.world.digest(), 0)
	_session.hunter = Hunter.new(_session.world, _session.roster, 60)
	_session.hunter_ready = true
	_session.complete_ready = true
	_session.round_state.begin(1, 0, 1000)
	_session.round_state.transition(1, Session.RoundState.Phase.COUNTDOWN, 0, 600, Session.RoundState.Outcome.NONE)
	_session.round_state.transition(1, Session.RoundState.Phase.ACTIVE, 600, 480000, Session.RoundState.Outcome.NONE)
	_session.playing = true
	_session.hunter_position = Vector2(-4096, -4096) # keep the hunter out of staged shots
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
	var digest := _session.world.digest()

	for shot: Array in [[Sectors.Sector.RESEARCH, "01-research"], [Sectors.Sector.CONTAINMENT, "02-containment"],
			[Sectors.Sector.ELECTRICAL, "03-electrical"], [Sectors.Sector.MEDICAL, "09-medical"],
			[Sectors.Sector.STORAGE, "10-storage"]]:
		_stage_room(shot[0])
		await _settle(2.0)
		if shot[0] == Sectors.Sector.ELECTRICAL:
			await _await_spark()
		_save(shot[1])

	var map := _session.world
	var sr := _session.signal_round
	# Flashlight particles: longest open run from any room cell.
	_stage_corridor()
	await _settle(2.0)
	_save("04-flashlight-particles")

	var relay: Dictionary = sr.stations[sr.stations.size() - 1]
	for station: Dictionary in [relay, sr.stations[0]]:
		sr.station_state[station.id] = SignalRound.StationState.WORKING
		sr.station_rate[station.id] = 3
		sr.station_work[station.id] = sr.station_target[station.id] / 2
	var pad := map.center(sr.stations[0].pads[0])
	var beside := _neighbor(sr.stations[0].pads[0])
	_place(beside, map.center(sr.stations[0].pads[0]), (pad - beside).normalized())
	_view._laboratory.refresh_markers()
	await _settle(0.5)
	while fposmod(_view._effects._time, 0.8) > 0.14:
		await process_frame
	await RenderingServer.frame_post_draw
	_save("05-machinery")
	var relay_pad := map.center(relay.pads[0])
	var relay_side := _neighbor(relay.pads[0])
	_place(relay_side, relay_pad, (relay_pad - relay_side).normalized())
	await _settle(0.6)
	_save("05b-relay")

	sr.completed_mask = 1
	sr.station_state[0] = SignalRound.StationState.COMPLETE
	_view._laboratory.refresh_markers()
	await _settle(0.3)
	_save("11-fragment-complete")

	sr.blackout_active = true
	sr.blackout_end_ms = Time.get_ticks_msec() + 20000
	_stage_room(Sectors.Sector.ELECTRICAL)
	await _settle(1.8)
	_save("06-blackout")
	sr.blackout_active = false

	sr.completed_mask = 7
	sr.fragments = 3
	sr.exit_unlocked = true
	var gate := map.center(map.exit_cell)
	var near_gate := _neighbor(map.exit_cell)
	_place(near_gate, near_gate, (gate - near_gate).normalized())
	_view._laboratory.refresh_markers()
	await _settle(0.45)
	_save("07-extraction-unlocked")
	await _settle(1.5)
	_session.hunter_rows[1] = [Hunter.Status.ESCAPED, -1, 0, 0, ""]
	await _settle(0.25)
	_save("07b-extraction-transition")
	_session.hunter_rows[1] = [Hunter.Status.ACTIVE, -1, 0, 0, ""]
	await _settle(2.0)

	print("VENTS ", _view._laboratory.sectors.vents.size())
	_stage_emitter(_view._laboratory.sectors.vents[0])
	await _settle(2.5)
	_save("12-steam")
	_stage_emitter(_view._laboratory.sectors.sparks[0])
	await _settle(0.5)
	await _await_spark()
	_save("13-damaged-sparks")

	_view.set_low_lighting(true)
	_stage_room(Sectors.Sector.CONTAINMENT)
	await _settle(1.6)
	_save("08-low-mode")
	_view.set_low_lighting(false)

	print("DIGEST unchanged=", map.digest() == digest)
	await _measure()
	quit(0)

func _neighbor(cell: int) -> Vector2:
	for step in Maze.DIRECTIONS:
		var point := _session.world.coordinates(cell) + step
		if _session.world.floor_at(point):
			return _session.world.center(_session.world.index(point))
	return _session.world.center(cell)

func _place(local: Vector2, crew: Vector2, facing: Vector2) -> void:
	var lamp: Dictionary = _session.signal_round.lamps[1]
	lamp.on = true
	lamp.charge_ms = 120000
	lamp.anchor_ms = Time.get_ticks_msec()
	_session.positions = {1: local, 2: crew}
	_session.direction = facing
	_view._local_facing = facing
	_session.tick += 1
	_view.accept_snapshot(_session.tick)
	_view._from.clear()

# Stand where the flashlight cone covers the most cosmetic props of that sector.
func _stage_room(sector: int) -> void:
	var map := _session.world
	var layout := _view._laboratory.sectors if _view._laboratory.sectors != null else Sectors.build(map, _session.signal_round)
	var sight := preload("res://gameplay/hunter_navigation.gd").new(map)
	var best := -1.0
	var from := Vector2.ZERO
	var facing := Vector2.UP
	for room: Dictionary in layout.rooms:
		if room.sector != sector:
			continue
		for cell: int in room.cells:
			for i in range(16):
				var direction := Vector2.from_angle(i * TAU / 16.0)
				var score := 0.0
				for prop: Dictionary in layout.props:
					var offset := map.center(prop.cell) - map.center(cell)
					if offset.length() < 190.0 and offset.length() > 30.0 and offset.normalized().dot(direction) > 0.84 \
							and sight.visible(map.center(cell), map.center(prop.cell)):
						score += 2.0 if prop.row == sector else 0.3
				if score > best:
					best = score
					from = map.center(cell)
					facing = direction
	_place(from, from + facing.orthogonal() * 26.0 if map.valid_position(from + facing.orthogonal() * 26.0) else from, facing)

# Stand on the farthest clear cell (up to 130 px) with sight of an emitter.
func _stage_emitter(target: Vector2) -> void:
	var map := _session.world
	var sight := preload("res://gameplay/hunter_navigation.gd").new(map)
	var from := target
	var best := -1.0
	for cell in range(map.tiles.size()):
		var distance := map.center(cell).distance_to(target)
		if map.tiles[cell] == 1 and distance > best and distance < 130.0 and sight.visible(map.center(cell), target):
			best = distance
			from = map.center(cell)
	_place(from, from, (target - from).normalized())

func _stage_corridor() -> void:
	var map := _session.world
	var best := 0
	var from := Vector2.ZERO
	var facing := Vector2.RIGHT
	for cell in range(map.tiles.size()):
		if map.tiles[cell] != 1:
			continue
		for step in [Vector2i.RIGHT, Vector2i.LEFT]:
			var run := 0
			while run < 5 and map.floor_at(map.coordinates(cell) + step * (run + 1)):
				run += 1
			if run > best:
				best = run
				from = map.center(cell)
				facing = Vector2(step)
	_place(from, from, facing)

# Wait for a burst from the emitter nearest the staged viewer.
func _await_spark() -> void:
	var layout := _view._laboratory.sectors
	var nearest := -1
	for i in range(layout.sparks.size()):
		if nearest < 0 or layout.sparks[i].distance_squared_to(_session.positions[1]) < layout.sparks[nearest].distance_squared_to(_session.positions[1]):
			nearest = i
	if nearest < 0:
		return
	var period := 3.2 + float(nearest % 4) * 0.9
	while true:
		var age := fposmod(_view._effects._time + float(nearest) * 1.37, period)
		if age > 0.05 and age < 0.15:
			break
		await process_frame
	await RenderingServer.frame_post_draw

func _settle(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame
	await RenderingServer.frame_post_draw

func _save(label: String) -> void:
	var image := _viewport.get_texture().get_image()
	print("SAVED ", label, " ", image.get_size(), " err=", image.save_png(OUT.path_join(label + ".png")))

func _measure() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(_viewport.get_viewport_rid(), true)
	_session.signal_round.completed_mask = 0
	_session.signal_round.station_state[0] = SignalRound.StationState.WORKING
	_stage_room(Sectors.Sector.CONTAINMENT)
	var atlas: Texture2D = _view._laboratory._sector_atlas
	# Alternate A/B twice to expose drift.
	for pass_index in range(4):
		var enabled := pass_index % 2 == 0
		_view._effects.visible = enabled
		_view._laboratory._sector_atlas = atlas if enabled else null
		_view._laboratory._detail_layer.queue_redraw()
		await _settle(1.0)
		var frames: Array[float] = []
		var gpu: Array[float] = []
		var cpu: Array[float] = []
		var last := Time.get_ticks_usec()
		while frames.size() < 600:
			await process_frame
			var now := Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			last = now
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_viewport.get_viewport_rid()))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(_viewport.get_viewport_rid()))
		for series: Array[float] in [frames, gpu, cpu]:
			series.sort()
		print("PERF 05d=%s n=600 frame p50=%.3f p95=%.3f p99=%.3f | gpu p50=%.3f p95=%.3f | cpu p50=%.3f p95=%.3f | draws=%d vsync=%d max_fps=%d size=%s" % [
			"on" if enabled else "off", frames[300], frames[570], frames[594], gpu[300], gpu[570], cpu[300], cpu[570],
			RenderingServer.viewport_get_render_info(_viewport.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			DisplayServer.window_get_vsync_mode(), Engine.max_fps, _viewport.size])
