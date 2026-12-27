extends SceneTree

const Main = preload("res://ui/main.tscn")
const ArenaView = preload("res://ui/arena_view.gd")
const Session = preload("res://networking/session.gd")
const Round = preload("res://gameplay/round_state.gd")

var _passed := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL ", message)

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	var ui = main._interface
	var session: Session = main.session
	_check(ui.screen == "menu" and not ui.hud.visible, "menu isolates HUD")
	ui.open_route("host")
	ui._host_port.text = "broken"
	ui._submit(true)
	_check(ui.screen == "host" and "65535" in ui._host_status.text, "host validation stays on form")
	ui._back()
	_check(ui.screen == "menu", "back returns to title")
	ui.open_route("join")
	ui._join_ip.text = "invalid"
	ui._submit(false)
	_check(ui.screen == "join" and "IP address" in ui._join_status.text, "invalid join error is visible")
	ui._open_settings()
	_check(ui.screen == "settings", "settings visible")
	ui._back()
	_check(ui.screen == "join", "settings back preserves selected form")
	_check(ui._lan_ip("127.0.0.1").is_empty() and ui._lan_ip("192.168.0.20") == "192.168.0.20", "never recommend loopback for remote LAN")
	session.hosting = true
	session.admitted = true
	session.local_id = 1
	session.roster = {1: "Host"}
	ui.refresh()
	_check(ui.screen == "lobby" and ui.start_button.disabled and "1 more" in ui._start_hint.text, "production minimum explained")
	session.roster[2] = "Night Shift Operator"
	ui.refresh()
	_check(not ui.start_button.disabled, "host can start with one guest")
	session.development = true
	session.roster.erase(2)
	ui.refresh()
	_check(not ui.start_button.disabled, "development lobby may start solo")
	_check(session.start_game(2026), "authoritative round may start")
	_check(ui.hud.visible and "Starting in" in ui.hud.clock.text, "countdown HUD")
	session.round_state.deadline_ms = Time.get_ticks_msec()
	session._advance_round(Time.get_ticks_msec())
	var sr := session.signal_round
	session.positions[1] = session.world.center(sr.stations[0].pads[0])
	session.hosting = false
	session.hunter = null
	ui.hud.update_readout(Time.get_ticks_msec())
	_check("repair terminal" in ui.hud.prompt.text, "remote terminal prompt uses local LOS")
	var door_start := session.world.center(sr.door_endpoints[0])
	var door_other := session.world.center(sr.door_endpoints[1])
	session.positions = {1: door_start, 2: door_other}
	session.hunter_rows[2] = [Session.Hunter.Status.CAPTURED, -1, Time.get_ticks_msec() + 3000, 0, ""]
	ui.hud.update_readout(Time.get_ticks_msec())
	_check("CAPTURED" in ui.hud.alert.text and not ui.hud._prompt_panel.visible, "team status does not reveal hidden captive location")
	session.positions[2] = door_start + Vector2(5, 0)
	ui.hud.update_readout(Time.get_ticks_msec())
	_check("Hold E to rescue" == ui.hud.prompt.text, "nearby captive can be rescued")
	session.hunter_holds[1] = [2, Time.get_ticks_msec() + 1500]
	ui.hud.update_readout(Time.get_ticks_msec())
	_check(ui.hud.progress.visible and ui.hud.progress.value > 25, "authoritative rescue hold feeds progress")
	session.hunter_holds.clear()
	ui.hud.update_readout(Time.get_ticks_msec())
	_check(not ui.hud.progress.visible, "interrupted hold clears progress")
	session.hunter_rows.erase(2)
	session.round_state.phase = Round.Phase.ROUND_ENDED
	session.playing = false
	sr.locked_names[2] = "Departed Operator"
	for outcome in [Round.Outcome.VICTORY, Round.Outcome.PARTIAL_ESCAPE, Round.Outcome.DEFEAT, Round.Outcome.TIME_EXPIRED]:
		session.round_state.outcome = outcome
		session.complete_summary = {"reason": "Ended", "elapsed_ms": 13000, "fragments": 2, "required": 3, "escaped": 0,
			"total": 2, "rows": {2: [Session.Hunter.Status.UNAVAILABLE, 4]}}
		ui.refresh()
		_check(ui.screen == "results" and not ui.hud.visible and not ui.return_button.visible and ui._result_rows.get_child_count() == 1,
			"outcome shows authoritative roster with client waiting: %s" % outcome)
	_check(ui._result_rows.get_child(0).get_child(0).text == "Departed Operator", "departed locked name retained")
	# Rendering isolation is normally headless. Seed an inert sprite to check
	# the animation cache can recover when a new round reuses a peer ID.
	var actors := main._view._actors as ArenaView.LabActors
	actors._has_art = true
	var sprite := Sprite2D.new()
	actors.add_child(sprite)
	actors._player_sprites[1] = sprite
	actors.reset_all()
	actors.sync_player(1, Vector2.ONE, Vector2.RIGHT, true, false, true, 0.016)
	_check(sprite.visible and actors._player_anim.has(1), "retained sprite is reinitialized for a second round")
	session.round_state = Round.new()
	session.hosting = false
	session.admitted = false
	session.playing = false
	ui.route = "menu"
	ui.modal = ""
	ui.refresh()
	ui._open_how_to_play()
	_check(ui.screen == "howtoplay", "how to play modal opens from menu")
	ui._back()
	_check(ui.screen == "menu", "how to play back returns to menu")
	session.round_state.begin(2, 0, 1000)
	session.round_state.transition(2, Round.Phase.COUNTDOWN, 0, 100, Round.Outcome.NONE)
	session.round_state.transition(2, Round.Phase.ACTIVE, 100, 1000, Round.Outcome.NONE)
	session.playing = true
	ui._toggle_pause()
	_check(ui.screen == "pause", "pause menu opens during active play")
	ui._open_how_to_play()
	_check(ui.screen == "howtoplay", "how to play opens from pause")
	ui._back()
	_check(ui.screen == "pause", "how to play back returns to pause")
	ui._back()
	_check(ui.screen == "hud", "pause back returns to hud")
	_check(ui.is_tailscale_ip("100.101.2.3") and not ui.is_tailscale_ip("192.168.1.24"), "tailscale CGNAT IPv4 classification")
	_check("v5" in session.protocol_label(), "default protocol label reports v5")
	session.compact_snapshots = true
	_check("v7" in session.protocol_label(), "compact protocol label reports v7")
	session.compact_snapshots = false
	session.enet_compression = false
	session.input_suppression = false
	_check("v4" in session.protocol_label(), "reference protocol label reports v4")
	main.free()
	print("INTERFACE UNIT passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
