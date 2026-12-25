extends SceneTree

# One process, two real ENet peers (separate multiplayer roots) through the
# normal main scene. Plays a round in each environment and captures the lobby.
# Run graphically:  godot --path . --script tools/selection_rounds.gd -- --development

const Main = preload("res://ui/main.tscn")
const RoundState = preload("res://gameplay/round_state.gd")
const OUT := "benchmarks/results/phase05e4-screenshots"

var _peers := {}
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	_failed += int(not ok)
	print("PASS " if ok else "FAIL ", label)

func _wait(condition: Callable, label: String) -> bool:
	var until := Time.get_ticks_msec() + 8000
	while not condition.call():
		if Time.get_ticks_msec() > until:
			_check(false, "timeout " + label)
			return false
		await process_frame
	return true

func _sleep(seconds: float) -> void:
	await create_timer(seconds).timeout

func _show(who: String) -> void:
	for key: String in _peers:
		var main = _peers[key]
		main._view.visible = key == who
		main._interface.get_parent().visible = key == who

func _shot(label: String) -> void:
	await _sleep(0.4)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	print("SHOT ", label, " ", image.get_size(), " err=", image.save_png("%s/%s.png" % [OUT, label]))

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	auto_accept_quit = false
	for key in ["host", "guest"]:
		var holder := Node.new()
		holder.name = key
		root.add_child(holder)
		set_multiplayer(SceneMultiplayer.new(), holder.get_path())
		var main := Main.instantiate()
		main.name = "Main"
		holder.add_child(main)
		_peers[key] = main
	var host = _peers.host.session
	var guest = _peers.guest.session
	host.countdown_ms = 400
	_show("host")
	_check(host.host_game("Host", "127.0.0.1", 31941, true), "host")
	_check(guest.join_game("Crew", "127.0.0.1", 31941), "join")
	if not await _wait(func(): return guest.admitted and host.can_start(), "admission"):
		quit(1)
		return
	await _shot("01-lobby-host-facility")
	var names := ["facility", "bunker", "woods"]
	# Keyboard path: focus a card and accept, without the mouse.
	_peers.host._interface.environment_select.cards[2].grab_focus()
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "ui_accept"
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
	await _sleep(0.2)
	_check(host.environment_id() == 2, "keyboard selects a card")
	var index := 2
	for id: int in [0, 1, 2, 0]:
		_show("host")
		# Choose through the real card, as a player would.
		_peers.host._interface.environment_select.cards[id].pressed.emit()
		await _wait(func(): return guest.environment_id() == id, "lobby agreement")
		_check(host.environment_id() == id and guest.environment_id() == id, "lobby agrees " + names[id])
		if id != 0:
			await _shot("%02d-lobby-host-%s" % [index, names[id]])
			index += 1
			_show("guest")
			await _shot("%02d-lobby-guest-%s" % [index, names[id]])
			index += 1
			_show("host")
		_check(host.start_game(2026), "start " + names[id])
		if not await _wait(func(): return host.playing and guest.playing, "round " + names[id]):
			break
		await _sleep(1.2)
		_check(host.world.digest() == guest.world.digest() and guest.environment_id() == id, "digest agrees " + names[id])
		_check(not host.select_environment((id + 1) % 3), "selection locked in round")
		for key: String in _peers:
			var main = _peers[key]
			var view = main._view._laboratory
			var bank = main._audio
			_check(view._profile.atlas == view.Presentation.profile(id).atlas
				and view._canopy.visible == (id == 2), "%s presents %s" % [key, names[id]])
			_check(bank._environment == id and bank._ambience_hum.playing
				and bank._ambience_hum.stream.resource_path == view.Presentation.profile(id).ambient_loop,
				"%s audio bank %s" % [key, names[id]])
			var foreign := 0
			for sound: String in bank._streams:
				if sound.begins_with("step_"):
					foreign += int(not bank._bank.steps.keys().any(func(s): return sound.begins_with("step_%s_" % s)))
			_check(foreign == 0, "%s has no foreign footsteps" % key)
		await _shot("%02d-round-%s" % [index, names[id]])
		index += 1
		_check(host.finish_round(RoundState.Outcome.TIME_EXPIRED, "Test end."), "finish " + names[id])
		await _wait(func(): return guest.round_state.phase == RoundState.Phase.ROUND_ENDED, "results")
		_check(host.return_to_lobby(), "return")
		await _wait(func(): return guest.round_state.phase == RoundState.Phase.LOBBY, "guest lobby")
		await _sleep(0.3)
		_check(host.environment_id() == id and guest.environment_id() == id, "selection kept " + names[id])
		for key: String in _peers:
			var main = _peers[key]
			_check(not main._audio._ambience_hum.playing and not main._audio._machinery_pool.any(func(v): return v.playing)
				and not main._view._laboratory._canopy.visible, "%s lobby is clean after %s" % [key, names[id]])
	_show("host")
	root.size = Vector2i(720, 900)
	root.content_scale_size = Vector2i(720, 900)
	await _shot("20-lobby-narrow")
	guest.leave()
	host.leave()
	await _sleep(0.3)
	print("SELECTION ROUNDS failed=", _failed)
	for key: String in _peers:
		_peers[key]._audio.shutdown()
	quit(0 if _failed == 0 else 1)
