extends SceneTree

# Phase 05E acceptance driver: one process, four real ENet peers (separate
# multiplayer roots), one full round per environment without restarting.
# STAGED: the host teleports players onto pads, beside the hunter and onto the
# exit, and timings are shortened. Intents travel from each client; capture,
# rescue, station work, shortcut edits, extraction and outcomes are production code.
#   godot --path . --script tools/environment_rounds.gd -- --development

const Main = preload("res://ui/main.tscn")
const Session = preload("res://networking/session.gd")
const RoundState = preload("res://gameplay/round_state.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const Maze = preload("res://gameplay/maze.gd")
const OUT := "benchmarks/results/phase05e5-screenshots" # ignored: lobby shots show the LAN address
const NAMES := ["Host", "Guest", "Wwwwwwwwwwwwwwwwwwwwwwww", "Bartholomew Longname 003"]

var mains: Array = [] # full presentation: host, one guest
var peers: Array = [] # all four sessions, host first
var failed := 0
var graphical := DisplayServer.get_name() != "headless"

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	failed += int(not ok)
	print("PASS " if ok else "FAIL ", label)

func _wait(condition: Callable, seconds: float, label: String) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call():
		if Time.get_ticks_msec() > until:
			_check(false, "timeout: " + label)
			return false
		await physics_frame
	return true

func _sleep(seconds: float) -> void:
	await create_timer(seconds).timeout

func _shot(label: String) -> void:
	if not graphical:
		return
	await _sleep(0.6)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	print("SHOT ", label, " viewport=", image.get_size(), " window=", root.size,
		" mode=", root.mode, " err=", image.save_png("%s/%s.png" % [OUT, label]))

func _all(predicate: Callable) -> bool:
	return peers.all(predicate)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	auto_accept_quit = false
	for index in range(4):
		var holder := Node.new()
		holder.name = "peer%d" % index
		root.add_child(holder)
		set_multiplayer(SceneMultiplayer.new(), holder.get_path())
		if index < 2:
			var main := Main.instantiate()
			main.name = "Main"
			holder.add_child(main)
			main._scripted = true # keyboard polling must not overwrite driven intent
			mains.append(main)
			peers.append(main.session)
		else:
			var stub := Node.new()
			stub.name = "Main"
			holder.add_child(stub)
			var session := Session.new()
			session.name = "Session"
			session.complete_mode = true
			session.hunter_mode = true
			session.allow_environment_previews = true
			stub.add_child(session)
			peers.append(session)
	if graphical:
		# Two app instances share this window; only the host may pace it, or the guest
		# turns VSync back on and an unpresented window stalls both.
		mains[1].session.changed.disconnect(mains[1]._apply_host_pacing)
		root.focus_entered.disconnect(mains[1]._apply_host_pacing)
		root.focus_exited.disconnect(mains[1]._apply_host_pacing)
		mains[1]._view.visible = false
		mains[1]._interface.get_parent().visible = false
	var host: Session = peers[0]
	host.countdown_ms = 600
	_check(host.host_game(NAMES[0], "127.0.0.1", 31961, false), "host opens a four-player lobby")
	for index in range(1, 4):
		_check(peers[index].join_game(NAMES[index], "127.0.0.1", 31961), "join %d" % index)
		await _wait(func(): return peers[index].admitted, 6, "admission %d" % index)
	if not await _wait(func(): return host.can_start(), 6, "full roster"):
		quit(1)
		return
	await _interface_checks()
	for environment: int in [0, 1, 2, 0]:
		await _round(environment)
	for session: Session in peers.slice(1):
		session.leave()
	host.leave()
	await _sleep(0.3)
	print("ENVIRONMENT ROUNDS failed=", failed)
	for main in mains:
		main._audio.shutdown()
	quit(0 if failed == 0 else 1)

func _interface_checks() -> void:
	if not graphical:
		return
	var panel = mains[0]._interface.environment_select
	_check(_all(func(s): return s.roster.size() == 4), "long names admitted")
	await _shot("01-lobby-native-windowed")
	root.mode = Window.MODE_FULLSCREEN
	await _sleep(1.0)
	await _shot("02-lobby-fullscreen")
	root.mode = Window.MODE_WINDOWED
	await _sleep(0.6)
	var original := root.size
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(640, 800)]:
		root.size = size
		root.content_scale_size = size
		await _sleep(0.4)
		await _shot("03-lobby-%dx%d" % [size.x, size.y])
	root.size = original
	root.content_scale_size = Vector2i(880, 675)
	# Keyboard: walk focus with ui_down from the first card, then accept.
	panel.cards[0].grab_focus()
	var reached := {0: true}
	for step in range(3):
		await _key("ui_down")
		for id: int in panel.cards:
			if panel.cards[id].has_focus():
				reached[id] = true
	_check(reached.size() == 3, "arrow keys reach all three cards (%d)" % reached.size())
	panel.cards[1].grab_focus()
	await _key("ui_accept")
	await _sleep(0.2)
	_check(peers[0].environment_id() == 1 and _all(func(s): return s.environment_id() == 1), "keyboard selection reaches guests")
	var guest_panel = mains[1]._interface.environment_select
	_check(guest_panel.cards.values().all(func(c): return c.disabled), "guest controls disabled")
	_check(not peers[1].select_environment(2), "guest cannot select")

func _key(action: String) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame

func _idle() -> void:
	for session: Session in peers:
		session.direction = Vector2.ZERO
		session.interact = false
		session.sprint = false

func _round(environment: int) -> void:
	var host: Session = peers[0]
	var tag := "env%d" % environment
	print("ROUND environment=", environment)
	_check(host.select_environment(environment), tag + " selected")
	await _wait(func(): return _all(func(s): return s.environment_id() == environment), 4, tag + " lobby agreement")
	_check(host.start_game(2026), tag + " start")
	if not await _wait(func(): return host.round_state.phase == RoundState.Phase.COUNTDOWN, 6, tag + " countdown"):
		return
	var sr = host.signal_round
	var hunter = host.hunter
	var never := 1 << 30
	hunter.grace_ticks = never
	hunter.rescue_ms = 900
	var blackouts: Array[int] = [2000]
	sr.configure_timings(2, 3, 400, 1500, 8000, blackouts, 1200)
	if not await _wait(func(): return _all(func(s): return s.playing), 6, tag + " active"):
		return
	var map: Maze = host.world
	_check(_all(func(s): return s.world != null and s.world.seed == 2026 and s.world.digest() == map.digest() \
		and s.environment_id() == environment), tag + " seed, environment and digest agree")
	var spawns := {}
	for id in host.positions:
		spawns[map.index(Vector2i((host.positions[id] / Maze.CELL_SIZE).floor()))] = true
		_check(map.valid_position(host.positions[id]), tag + " valid spawn %d" % id)
	_check(spawns.size() == 4, tag + " spawns distinct")

	# Independent movement from each client's own intent, then collision.
	var before := host.positions.duplicate()
	for session: Session in peers:
		var at: Vector2 = host.positions[session.local_id]
		for step in Maze.DIRECTIONS:
			if map.valid_position(at + Vector2(step) * 30.0):
				session.direction = Vector2(step)
				break
	await _sleep(0.5)
	_check(peers.all(func(s): return host.positions[s.local_id].distance_to(before[s.local_id]) > 15.0), tag + " each player moved")
	var inside := true
	for session: Session in peers:
		session.direction = Vector2(-1, -1).normalized()
		session.sprint = true
	for frame in range(120):
		await physics_frame
		for id in host.positions:
			inside = inside and map.valid_position(host.positions[id])
	_check(inside, tag + " collision holds against walls")
	_idle()
	await _sleep(0.6)
	_check(_all(func(s): return host.positions.keys().all(func(id): return s.positions.has(id) \
		and s.positions[id].distance_to(host.positions[id]) < 0.01)), tag + " positions converge")

	# Shortcut (timer driven) and blackout.
	if sr.door_cell >= 0:
		if await _wait(func(): return host.map_revision >= 1, 12, tag + " shortcut opens"):
			await _wait(func(): return _all(func(s): return s.map_revision == host.map_revision), 4, tag + " revision reaches guests")
			_check(_all(func(s): return s.world.digest() == host.world.digest()), tag + " shortcut digest agrees at revision %d" % host.map_revision)
	else:
		print("NOTE ", tag, " has no eligible shortcut on this seed")

	# Terminals and relay, each worked by its own player.
	var crew: Array = host.positions.keys()
	crew.sort()
	var next := 0
	for station: Dictionary in sr.stations:
		for pad: int in station.pads:
			var id: int = crew[next % crew.size()]
			next += 1
			host.positions[id] = map.center(pad)
			for session: Session in peers:
				if session.local_id == id:
					session.interact = true
	var relays: int = sr.stations.filter(func(s): return s.is_relay).size()
	var total: int = sr.stations.size()
	await _wait(func(): return sr.fragments >= sr.required_fragments and sr.exit_unlocked, 14, tag + " stations complete")
	_idle()
	_check(sr.fragments >= sr.required_fragments, tag + " terminals %d and relay %d completed" % [total - relays, relays])
	await _wait(func(): return _all(func(s): return s.signal_round != null \
		and s.signal_round.fragments == sr.fragments and s.signal_round.exit_unlocked), 4, tag + " fragments reach guests")

	# Capture by the production hunter, then a held rescue by another player.
	var victim: int = peers[2].local_id
	var rescuer: int = peers[3].local_id
	var start: Vector2 = hunter.position
	hunter.grace_ticks = 0
	var cell := Vector2i((hunter.position / Maze.CELL_SIZE).floor())
	for step in Maze.DIRECTIONS:
		if map.floor_at(cell + step):
			host.positions[victim] = map.center(map.index(cell + step))
			break
	var captured := await _wait(func(): return hunter.rows[victim][0] == Hunter.Status.CAPTURED, 12, tag + " hunter detects and captures")
	print("HUNTER ", tag, " transitions=", hunter.transitions, " moved=", hunter.position.distance_to(start))
	hunter.grace_ticks = never
	if captured:
		_check(true, tag + " capture by production hunter")
		await _wait(func(): return _all(func(s): return s.hunter_rows.has(victim) \
			and s.hunter_rows[victim][0] == Hunter.Status.CAPTURED), 4, tag + " capture reaches guests")
		host.positions[rescuer] = host.positions[victim]
		peers[3].interact = true
		var rescued := await _wait(func(): return hunter.rows[victim][0] == Hunter.Status.ACTIVE, 8, tag + " rescue")
		_idle()
		_check(rescued, tag + " held rescue completes")
		await _wait(func(): return _all(func(s): return s.hunter_rows[victim][0] == Hunter.Status.ACTIVE), 4, tag + " rescue reaches guests")

	# Extraction.
	await _shot("%02d-round-env%d" % [10 + environment, environment])
	for session: Session in peers:
		host.positions[session.local_id] = map.center(map.exit_cell)
		session.interact = true
	await _wait(func(): return _all(func(s): return s.round_state.phase == RoundState.Phase.ROUND_ENDED), 10, tag + " round ends")
	_idle()
	_check(_all(func(s): return s.round_state.outcome == RoundState.Outcome.VICTORY),
		tag + " extraction: every peer reports outcome %d" % host.round_state.outcome)
	_check(int(host.complete_summary.get("escaped", 0)) == 4, tag + " four escaped")
	for main in mains:
		var view = main._view._laboratory
		if graphical:
			_check(view._profile.atlas == view.Presentation.profile(environment).atlas \
				and view._canopy.visible == (environment == 2) \
				and main._audio._environment == environment, tag + " presentation matches")

	_check(host.return_to_lobby(), tag + " return to lobby")
	await _wait(func(): return _all(func(s): return s.round_state.phase == RoundState.Phase.LOBBY and s.world == null), 4, tag + " everyone in lobby")
	await _sleep(0.3)
	_check(_all(func(s): return s.environment_id() == environment), tag + " selection kept")
	for main in mains:
		if graphical:
			_check(not main._audio._ambience_hum.playing \
				and not main._audio._machinery_pool.any(func(v): return v.playing) \
				and not main._audio._spatial_pool.any(func(v): return v.playing) \
				and not main._view._laboratory._canopy.visible, tag + " lobby has no stale audio or canopy")
	print("RESOURCES ", tag, " nodes=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		" orphans=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		" objects=", Performance.get_monitor(Performance.OBJECT_COUNT),
		" resources=", Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		" video_mem=", Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
