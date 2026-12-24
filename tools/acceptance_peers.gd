extends SceneTree

# Two graphical peers through main.tscn. Automated: movement, flashlight and
# interaction go through InputMap actions. Staged: the host is placed on a
# terminal pad and the round outcome is forced. Run host then guest:
#   godot --verbose --path . --script tools/acceptance_peers.gd -- host
#   godot --verbose --path . --script tools/acceptance_peers.gd -- guest

const Main = preload("res://ui/main.tscn")
const Round = preload("res://gameplay/round_state.gd")
const PORT := 31927

var _main
var _session
var _role := "host"
var _failed := 0
var _interact_presses := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, label: String) -> void:
	print(_role, " ", "PASS " if value else "FAIL ", label)
	_failed += int(not value)

func _until(predicate: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if predicate.call():
			return true
		await process_frame
	return predicate.call()

func _wait(seconds: float) -> void:
	await _until(func(): return false, seconds)

# Focus changes release held actions, so re-press and record when that happens.
func _hold_interact() -> void:
	if not Input.is_action_pressed("rescue"):
		if _interact_presses > 0:
			print(_role, " NOTE interact released externally; focused=", root.has_focus())
		_interact_presses += 1
		Input.action_press("rescue")

func _move(action: String) -> bool:
	var before: Vector2 = _session.positions[_session.local_id]
	for direction: String in [action, "move_left", "move_up", "move_right", "move_down"]:
		Input.action_press(direction)
		await _wait(0.5)
		Input.action_release(direction)
		if _session.positions[_session.local_id].distance_to(before) > 12.0:
			return true
	return false

func _cue(name: String) -> bool:
	return _main._audio.triggered_events.has("ui:" + name)

func _run() -> void:
	_role = "guest" if OS.get_cmdline_user_args().has("guest") else "host"
	if OS.get_cmdline_user_args().has("--720"):
		# Equal min and max size makes a tiling compositor float the window.
		root.min_size = Vector2i(1280, 720)
		root.max_size = Vector2i(1280, 720)
		root.size = Vector2i(1280, 720)
	_main = Main.instantiate()
	root.add_child(_main)
	_session = _main.session
	var ui = _main._interface
	ui.open_route("join" if _role == "guest" else "host")
	if _role == "guest":
		ui._join_name.text = "Guest"
		ui._join_ip.text = "127.0.0.1"
		ui._join_port.text = str(PORT)
		ui._submit(false)
	else:
		ui._name_field.text = "Host"
		ui._host_ip.text = "127.0.0.1"
		ui._host_port.text = str(PORT)
		_session.development = true
		ui.development = true
		ui._submit(true)
	_check(await _until(func(): return _session.roster.size() == 2, 20.0), "lobby roster of two")
	print(_role, " DISPLAY window=", DisplayServer.window_get_size(), " viewport=", root.get_visible_rect().size,
		" screen=", DisplayServer.screen_get_size(), " renderer=", RenderingServer.get_current_rendering_method(),
		" gpu=", RenderingServer.get_video_adapter_name(), " max_fps=", Engine.max_fps,
		" low=", _main._view._lighting._low_quality)
	for round_number in [1, 2]:
		if _role == "host":
			await _wait(0.5)
			_check(_session.start_game(2026 + round_number - 1), "round %d start" % round_number)
		_check(await _until(func(): return _session.playing, 20.0), "round %d active" % round_number)
		await _wait(0.4)
		_check(_main._interface.hud.visible, "round %d HUD visible" % round_number)
		_check(_main._audio._ambience_hum.playing, "round %d ambience playing" % round_number)
		_check(await _move("move_right" if _role == "host" else "move_down"), "round %d own movement" % round_number)
		Input.action_press("flashlight")
		await _wait(0.1)
		Input.action_release("flashlight")
		_check(await _until(func(): return _session.signal_round.lamps[_session.local_id].on, 3.0), "round %d flashlight" % round_number)
		print(_role, " ACTORS survivors_drawn=", _main._view._actors._player_sprites.values().filter(func(s): return s.visible).size(),
			" hunter_drawn=", _main._view._actors._hunter_sprite.visible, " effects=", _main._view._effects != null)
		if round_number == 1:
			if _role == "host":
				await _wait(1.0)
				_session.positions[1] = _session.world.center(_session.signal_round.stations[0].pads[0])
				_hold_interact()
				_check(await _until(func(): return _session.signal_round.station_state[0] == 1, 4.0), "terminal working")
				await _wait(0.3)
				_check(_main._audio._machinery_pool[0].playing, "machinery loop audible")
			_check(await _until(func():
				if _role == "host":
					_hold_interact()
				return _session.signal_round.completed_mask != 0, 16.0), "fragment completion replicated")
			print(_role, " STATE work=", _session.signal_round.station_work[0], "/", _session.signal_round.station_target[0],
				" station=", _session.signal_round.station_state[0], " host_row=", _session.hunter_rows.get(1, []).slice(0, 1),
				" fps=", Engine.get_frames_per_second(), " focused=", root.has_focus())
			Input.action_release("rescue")
		if _role == "host":
			await _wait(1.0)
			_check(_session.finish_round(Round.Outcome.TIME_EXPIRED, "Time expired."), "round %d forced outcome" % round_number)
		_check(await _until(func(): return _session.round_state.phase == Round.Phase.ROUND_ENDED, 20.0), "round %d ended" % round_number)
		await _wait(0.2)
		_check(_cue("outcome_defeat") and _main._audio._ui_player.playing, "round %d outcome audio playing" % round_number)
		if round_number == 1:
			if _role == "host":
				await _wait(0.2)
				_check(_session.return_to_lobby(), "return to lobby")
			_check(await _until(func(): return _session.round_state.phase == Round.Phase.LOBBY, 8.0), "lobby restored")
			await _wait(0.1)
			_check(not _main._audio._ui_player.playing and not _main._audio._ambience_hum.playing, "audio stopped in lobby")
	# Guest closes first while the outcome cue is playing, then the host.
	if _role == "host":
		_check(await _until(func(): return _session.roster.size() == 1, 8.0), "guest departure observed")
	print(_role, " DONE failed=", _failed)
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
