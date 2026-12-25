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
var options := OS.get_cmdline_user_args()
var compact := options.has("--compact-snapshots")
var force_recovery := options.has("--force-recovery")
var force_door_recovery := options.has("--force-door-recovery")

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
	if not graphical or options.has("--no-screenshots"):
		return
	await _sleep(0.6)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	print("SHOT ", label, " viewport=", image.get_size(), " window=", root.size,
		" mode=", root.mode, " err=", image.save_png("%s/%s.png" % [OUT, label]))

func _all(predicate: Callable) -> bool:
	return peers.all(predicate)

func _run() -> void:
	if graphical and not options.has("--no-screenshots"):
		DirAccess.make_dir_recursive_absolute(OUT)
	auto_accept_quit = false
	Engine.max_fps = 60
	for index in range(4):
		var holder := Node.new()
		holder.name = "peer%d" % index
		root.add_child(holder)
		set_multiplayer(SceneMultiplayer.new(), holder.get_path())
		if graphical and index < 2:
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
		peers.back().compact_snapshots = compact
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
	var host_port := 31961
	var guest_ports := [host_port, host_port, host_port]
	for opt_idx in range(options.size() - 1):
		if options[opt_idx] == "--port":
			host_port = int(options[opt_idx + 1])
			guest_ports = [host_port, host_port, host_port]
		elif options[opt_idx] == "--guest-ports":
			var parts := options[opt_idx + 1].split(",")
			if parts.size() >= 3:
				guest_ports = [int(parts[0]), int(parts[1]), int(parts[2])]
	if not host.host_game(NAMES[0], "127.0.0.1", host_port, false):
		_check(false, "host opens a four-player lobby")
		quit(1)
		return
	_check(true, "host opens a four-player lobby (wire %d)" % host._wire_version())
	for index in range(1, 4):
		_check(peers[index].join_game(NAMES[index], "127.0.0.1", guest_ports[index - 1]), "join %d" % index)
		await _wait(func(): return peers[index].admitted, 6, "admission %d" % index)
	if not await _wait(func(): return host.can_start(), 6, "full roster"):
		quit(1)
		return
	if not options.has("--skip-interface"):
		await _interface_checks()
	for environment: int in [0, 1, 2, 0]:
		await _round(environment)
		if failed or force_door_recovery:
			break
	for session: Session in peers.slice(1):
		session.leave()
	host.leave()
	for main in mains:
		main._audio.shutdown()
	await _sleep(0.3)
	print("ENVIRONMENT ROUNDS failed=", failed)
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
	var recovery_guest: Session = peers[1]
	var recovery_count := [0]
	var count_checkpoint := func(kind: String):
		if kind == "checkpoint":
			recovery_count[0] += 1
	# The isolated fault falsifies the client's local door precondition. The real
	# reliable delta, gap detector, request, checkpoint and correction run normally.
	if force_door_recovery:
		if sr.door_cell < 0:
			_check(false, tag + " requires an eligible shortcut for the door fault")
			return
		recovery_guest.complete_changed.connect(count_checkpoint)
		recovery_guest.signal_round.door_value = 1 - recovery_guest.signal_round.door_value
		var repaired := await _verify_recovery(host, recovery_guest, recovery_count, tag + " door")
		if repaired:
			var pending: bool = host._awaiting_door_ack.has(recovery_guest.local_id)
			_check(not pending, tag + " checkpoint also clears pending door acknowledgment")
			if pending:
				await _wait(func(): return recovery_guest.peer == null or host.roster.size() < 4, 6, tag + " observes door ack timeout")
				print("DOOR_ACK_TIMEOUT roster=", host.roster.size(), " guest_status=", recovery_guest.status)
		return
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
	await _sleep(0.3)
	var stop_tick := host.tick
	var snap_ticks := {}
	var watchers := []
	for p_idx in range(peers.size()):
		var s: Session = peers[p_idx]
		snap_ticks[p_idx] = 0
		var cb := func(t: int): snap_ticks[p_idx] = maxi(int(snap_ticks[p_idx]), t)
		s.snapshot_received.connect(cb)
		watchers.append([s, cb])
	await _wait(func(): return range(1, peers.size()).all(func(i): return int(snap_ticks[i]) >= stop_tick), 4.0, tag + " post-idle snapshot")
	for pair in watchers:
		pair[0].snapshot_received.disconnect(pair[1])
	var converged := _all(func(s): return host.positions.keys().all(func(id): return s.positions.has(id) \
		and s.positions[id].distance_to(host.positions[id]) <= (0.045 if compact else 0.01)))
	if not converged:
		for p_idx in range(peers.size()):
			var s: Session = peers[p_idx]
			for id in host.positions:
				var gp: Vector2 = s.positions.get(id, Vector2(-1, -1))
				var d: float = gp.distance_to(host.positions[id])
				if d > (0.045 if compact else 0.01):
					print("CONV_FAIL p=%d id=%d stop=%d h_tick=%d p_tick=%d p_snap=%d d=%.5f hp=%s gp=%s" % [
						p_idx, id, stop_tick, host.tick, s.tick, int(snap_ticks[p_idx]), d, str(host.positions[id]), str(s.positions.get(id))])
	_check(converged, tag + " positions converge")

	# Shortcut (timer driven) and blackout.
	if sr.door_cell >= 0:
		if await _wait(func(): return host.map_revision >= 1, 12, tag + " shortcut opens"):
			await _wait(func(): return _all(func(s): return s.map_revision == host.map_revision), 4, tag + " revision reaches guests")
			_check(_all(func(s): return s.world.digest() == host.world.digest()), tag + " shortcut digest agrees at revision %d" % host.map_revision)
	else:
		print("NOTE ", tag, " has no eligible shortcut on this seed")

	if force_recovery:
		# This fault invalidates only the client's durable ledger after the door
		# commit. The next real lamp delta exposes the gap.
		recovery_guest.complete_changed.connect(count_checkpoint)
		recovery_guest.complete_ready = false
		recovery_guest.flashlight = true
		var repaired := await _verify_recovery(host, recovery_guest, recovery_count, tag + " ledger")
		recovery_guest.complete_changed.disconnect(count_checkpoint)
		if not repaired:
			return
		recovery_guest.flashlight = false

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

func _verify_recovery(host: Session, guest: Session, observed: Array, label: String) -> bool:
	var begin := Time.get_ticks_msec()
	if not await _wait(func(): return guest.door_recovery_frozen, 5, label + " gap detected"):
		return false
	if not await _wait(func(): return observed[0] > 0 and not guest.door_recovery_frozen, 4, label + " checkpoint applied"):
		return false
	var same_map := guest.map_revision == host.map_revision and guest.world.digest() == host.world.digest()
	_check(host._recovery_requests.has(guest.local_id) and same_map, label + " requested checkpoint restores revision and digest")
	var tick_before := guest.tick
	await _wait(func(): return guest.tick >= tick_before + 6 and guest.roster.size() == 4, 2, label + " snapshots resume")
	print("RECOVERY ", label, " elapsed_ms=", Time.get_ticks_msec() - begin,
		" revision=", guest.map_revision, " tick=", guest.tick)
	return true
