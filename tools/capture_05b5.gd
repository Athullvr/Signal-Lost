extends SceneTree

const Main = preload("res://ui/main.tscn")
const Session = preload("res://networking/session.gd")
const Round = preload("res://gameplay/round_state.gd")
const PORT := 31925
var _output := "/tmp/signal-05b5"
var _viewport: Viewport
var _main
var _ui
var _session: Session
var _client := -1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var layout := Vector2i.ZERO
	if args.has("--720"):
		layout = Vector2i(1280, 720)
	elif args.has("--1080"):
		layout = Vector2i(1920, 1080)
	_viewport = root
	if layout != Vector2i.ZERO:
		var sub := SubViewport.new()
		sub.name = "CaptureViewport"
		sub.size = layout
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(sub)
		_viewport = sub
		_output += "-%d" % layout.y
	DirAccess.make_dir_recursive_absolute(_output)
	_main = Main.instantiate()
	_viewport.add_child(_main)
	_ui = _main._interface
	_session = _main.session
	if args.has("--guest"):
		_ui.open_route("join")
		_ui._join_name.text = "Night Shift Operator"
		_ui._join_ip.text = "127.0.0.1"
		_ui._join_port.text = str(PORT)
		_ui._submit(false)
		while not _session.admitted and _session.peer != null:
			await process_frame
		print("GUEST admitted=", _session.admitted, " screen=", _ui.screen)
		var previous := _session.round_state.phase
		_session.changed.connect(func():
			if _session.round_state.phase != previous:
				print("GUEST phase=", _session.round_state.phase))
		var deadline := Time.get_ticks_msec() + 30000
		while _session.peer != null and Time.get_ticks_msec() < deadline:
			await process_frame
		_session.leave()
		quit()
		return
	await _shot("01-main-menu")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	_viewport.push_input(tab, true)
	await process_frame
	var focused := _viewport.gui_get_focus_owner() as Button
	if focused == null or focused.text != "Join Session":
		printerr("Keyboard focus did not advance from Host Session to Join Session")
		quit(7)
		return
	print("KEYBOARD Tab focus=Join Session")
	_click(_ui._focus.menu)
	await process_frame
	if _ui.screen != "host":
		printerr("Mouse input did not open Host Session")
		quit(8)
		return
	print("MOUSE Host Session route opened")
	await _shot("02-host-session")
	_ui.open_route("join")
	await _shot("03-join-session")
	_ui._open_settings()
	await _shot("14-settings")
	_ui._back()
	_ui.open_route("host")
	_ui._name_field.text = "Field Technician"
	_ui._host_ip.text = "127.0.0.1"
	_ui._host_port.text = str(PORT)
	await process_frame
	_click(_ui._host_submit)
	await process_frame
	if _session.peer == null:
		printerr("Host failed: ", _session.status)
		quit(2)
		return
	var guest_args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/capture_05b5.gd", "--", "--guest"])
	if layout != Vector2i.ZERO:
		guest_args.append("--%d" % layout.y)
	_client = OS.create_process(OS.get_executable_path(), guest_args)
	for attempt in range(80):
		if _session.roster.size() == 2:
			break
		await create_timer(0.1).timeout
	if _session.roster.size() != 2:
		_finish(3)
		return
	print("PEERS admitted=", _session.roster)
	await _shot("04-localhost-lobby")
	_session.countdown_ms = 950
	if not _session.start_game(2026):
		_finish(4)
		return
	for attempt in range(120):
		if _session.playing:
			break
		await create_timer(0.05).timeout
	if not _session.playing:
		_finish(5)
		return
	await _shot("05-gameplay-hud")
	print("LIVE round active peers=", _session.roster.size())
	var finished := _session.finish_round(Round.Outcome.TIME_EXPIRED, "Time expired.")
	await create_timer(0.12).timeout
	var returned := _session.return_to_lobby()
	await create_timer(0.12).timeout
	print("LIVE forced expiry=", finished, " return=", returned, " roster=", _session.roster.size())
	if not finished or not returned or not _session.start_game(2026):
		_finish(6)
		return
	while not _session.playing:
		await process_frame
	# Following task/outcome frames stage state for visual coverage only.
	_session.set_physics_process(false)
	var sr := _session.signal_round
	var guest := -1
	for id: int in _session.roster:
		if id != 1:
			guest = id
	_session.positions[1] = _session.world.center(sr.stations[0].pads[0])
	sr.station_operators[0][0] = 1
	sr.station_active_mask[0] = 1
	sr.station_rate[0] = 1
	sr.station_work[0] = sr.station_target[0] / 2
	sr.station_state[0] = sr.StationState.WORKING
	_session.complete_changed.emit("delta_1")
	_session.changed.emit()
	await _shot("06-terminal")
	var index := sr.stations.size() - 1
	_session.positions[1] = _session.world.center(sr.stations[index].pads[0])
	_session.positions[guest] = _session.world.center(sr.stations[index].pads[1])
	sr.station_operators[index] = [1, guest]
	sr.station_active_mask[index] = 3
	sr.station_rate[index] = 3
	sr.station_work[index] = sr.station_target[index] / 3
	sr.station_state[index] = sr.StationState.WORKING
	_session.complete_changed.emit("delta_1")
	_session.changed.emit()
	await _shot("07-coop-relay")
	sr.blackout_active = true
	sr.blackout_end_ms = Time.get_ticks_msec() + 9000
	await create_timer(0.3).timeout
	await _shot("08-blackout")
	sr.blackout_active = false
	sr.exit_unlocked = true
	sr.fragments = sr.required_fragments
	sr.completed_mask = (1 << sr.required_fragments) - 1
	_session.complete_changed.emit("delta_2")
	_session.positions[1] = _session.world.center(_session.world.exit_cell)
	_session.changed.emit()
	await _shot("09-exit-unlocked")
	_session.round_state.phase = Round.Phase.ROUND_ENDED
	_session.playing = false
	for index_result in range(4):
		var outcome: int = [Round.Outcome.VICTORY, Round.Outcome.PARTIAL_ESCAPE, Round.Outcome.DEFEAT, Round.Outcome.TIME_EXPIRED][index_result]
		_session.round_state.outcome = outcome
		var escaped := 2 if index_result == 0 else (1 if index_result == 1 else 0)
		var rows := {
			1: [Session.Hunter.Status.ESCAPED, 1] if escaped else [Session.Hunter.Status.ELIMINATED, 2 if index_result == 3 else 3],
			guest: [Session.Hunter.Status.ESCAPED, 1] if escaped == 2 else [Session.Hunter.Status.UNAVAILABLE, 4],
		}
		_session.complete_summary = {"outcome": outcome, "reason": [
			"All crew escaped.", "One crew member reached extraction.", "No survivors.", "The extraction window closed."
		][index_result], "elapsed_ms": 480000 if index_result == 3 else 273000, "fragments": 3 if escaped else 2,
			"required": 3, "escaped": escaped, "total": 2, "rows": rows}
		_session.changed.emit()
		await _shot(["10-victory", "11-partial-escape", "12-defeat", "13-time-expired"][index_result])
	# The scripted visual cases did not transmit their fake outcomes to the guest.
	_session.leave()
	_session.hosting = true
	_session.admitted = true
	_session.development = true
	_session.roster.clear()
	for i in range(1, 11):
		_session.roster[i] = "WideNameWWWWWWWWWWWWW_%02d" % i
	_session.changed.emit()
	await _shot("15-ten-name-lobby")
	_ui._roster_scroll.scroll_vertical = 1000
	await _shot("16-roster-scrolled")
	_finish(0)

func _click(button: Button) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = button.get_global_rect().get_center()
	click.global_position = click.position
	click.pressed = true
	_viewport.push_input(click, true)
	click.pressed = false
	_viewport.push_input(click, true)

func _shot(label: String) -> void:
	_ui.refresh()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	print("SHOT ", label, " ", image.get_size(), " save=", image.save_png(_output.path_join(label + ".png")))

func _finish(code: int) -> void:
	_session.leave()
	if _client > 0:
		OS.kill(_client)
	quit(code)
