extends SceneTree

const Main = preload("res://ui/main.tscn")
const Session = preload("res://networking/session.gd")
const Round = preload("res://gameplay/round_state.gd")
const PlayerInput = preload("res://ui/player_input.gd")
const TouchControls = preload("res://ui/screens/touch_controls.gd")
const Interface = preload("res://ui/screens/session_interface.gd")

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

func _touch(index: int, pos: Vector2, pressed: bool, canceled := false) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	if "canceled" in ev:
		ev.set("canceled", canceled)
	return ev

func _drag(index: int, pos: Vector2) -> InputEventScreenDrag:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	return ev

func _run() -> void:
	# 1. Shared input normalization & diagonal parity
	_check(PlayerInput.quantize_stick(Vector2(5.0, 0.0), 58.0) == Vector2.ZERO, "stick deadzone ignores tiny noise")
	var diag := PlayerInput.quantize_stick(Vector2(45.0, 45.0), 58.0)
	_check(diag.length_squared() <= 1.00001 and absf(diag.length() - 1.0) < 0.01, "diagonal stick stays normalized at unit speed")
	var diag_jitter := PlayerInput.quantize_stick(Vector2(45.8, 44.2), 58.0)
	_check(diag == diag_jitter, "small thumb jitter stays invariant for unchanged-input suppression")
	_check(PlayerInput.combine_direction(Vector2(1, 1), Vector2.ZERO).length_squared() <= 1.00001, "keyboard diagonal stays normalized")
	_check(PlayerInput.combine_direction(Vector2(NAN, 0), Vector2.ZERO) == Vector2.ZERO, "non-finite direction rejected")

	# 2. Safe area / cutout / virtual keyboard scaling
	var insets: Dictionary = Interface.compute_safe_insets(
		Vector2(1460.0, 675.0),
		Rect2i(80, 0, 2240, 1020),
		Vector2i(2400, 1080),
		[Rect2i(0, 480, 80, 120)],
		420
	)
	_check(insets.left > 45.0 and insets.right > 45.0 and insets.bottom > 35.0 and insets.keyboard > 250.0,
		"safe insets scale cutouts and virtual keyboard to canvas coordinates")

	# 3. Multitouch ownership, simultaneous actions, drag-out, cancel & reset
	var ctrl := TouchControls.new()
	var pi := PlayerInput.new()
	ctrl.input_controller = pi
	ctrl.size = Vector2(1200.0, 675.0)
	ctrl._update_geometry()
	ctrl.set_active_context(true, "Hold ACT to repair terminal", false, false)

	_check(ctrl.interact_label == "REPAIR", "repair prompt updates action pad label")
	_check(ctrl.process_touch_event(_touch(0, ctrl._stick_home, true)), "finger 0 claims stick")
	_check(ctrl.process_touch_event(_drag(0, ctrl._stick_home + Vector2(52.0, 0.0))), "finger 0 drags stick right")
	_check(ctrl.process_touch_event(_touch(1, ctrl._sprint_center, true)), "finger 1 claims sprint simultaneously")
	_check(ctrl.process_touch_event(_touch(2, ctrl._interact_center, true)), "finger 2 claims interact simultaneously")
	_check(ctrl.process_touch_event(_touch(3, ctrl._lamp_center, true)), "finger 3 taps flashlight simultaneously")
	_check(ctrl.active_touch_count() == 4, "all four touch controls tracked independently")
	_check(pi.touch_direction.x > 0.95 and pi.touch_sprint and pi.touch_interact, "simultaneous movement + sprint + interact active")

	var test_session := Session.new()
	test_session.playing = true
	pi.apply_to_session(test_session, true, false)
	_check(test_session.flashlight and test_session.sprint and test_session.interact and test_session.direction.x > 0.95,
		"shared input applies simultaneous touch actions + lamp toggle to session")

	# Dragging sprint finger outside control bounds releases sprint without dropping stick or interact
	ctrl.process_touch_event(_drag(1, ctrl._sprint_center + Vector2(0.0, -200.0)))
	_check(not pi.touch_sprint and pi.touch_interact and pi.touch_direction.x > 0.95,
		"dragging outside sprint clears sprint cleanly without disturbing other fingers")

	# OS touch cancellation releases interact cleanly
	ctrl.process_touch_event(_touch(2, ctrl._interact_center, true, true))
	_check(not pi.touch_interact and pi.touch_direction.x > 0.95,
		"canceled touch clears interact cleanly")

	# Reset on round end / modal / focus out / capture clears everything
	ctrl.process_touch_event(_touch(4, ctrl._sprint_center, true))
	pi.apply_to_session(test_session, false, false)
	_check(not test_session.sprint and not test_session.interact and test_session.direction == Vector2.ZERO,
		"disabling input zeroes session intent cleanly")
	ctrl.set_active_context(false, "", false, false)
	_check(ctrl.active_touch_count() == 0 and pi.touch_direction == Vector2.ZERO,
		"hiding overlay resets all active touch fingers")
	ctrl.free()
	test_session.free()

	# 4. Desktop vs Mobile UI integration checks on live Main scene
	var main := Main.instantiate()
	root.add_child(main)
	var ui = main._interface
	var session: Session = main.session

	# Desktop baseline preserved
	_check(not ui.is_mobile_ui(), "desktop defaults to desktop UI")
	_check("WASD / Arrows" in ui._controls_manual.text, "desktop keeps keyboard How to Play text")
	_check(ui._window_mode_option.visible and ui._background_toggle.visible, "desktop keeps window mode & VSync controls")
	_check(not ui._wire_dev_row.visible, "experimental compact v7 toggle hidden in normal mode")
	_check("v5" in session.protocol_label(), "normal protocol default remains v5")

	# Switch to mobile UI mode and start Solo Practice active round
	ui.set_mobile_mode(true)
	_check("thumbstick" in ui._controls_manual.text, "mobile updates How to Play instructions cleanly")
	_check(not ui._window_mode_option.visible and not ui._background_toggle.visible, "mobile hides desktop-only window & VSync settings")
	session.hosting = true
	session.admitted = true
	session.development = true
	session.local_id = 1
	session.roster = {1: "Mobile Guest"}
	ui.refresh()
	_check(ui._wire_dev_row.visible == false, "dev toggle hidden until refresh with development")
	ui.development = true
	ui._apply_responsive_layout(true)
	_check(ui._wire_dev_row.visible, "dev protocol toggle visible only when development=true")

	_check(session.start_game(2026), "round starts in mobile check")
	session.round_state.deadline_ms = Time.get_ticks_msec()
	session._advance_round(Time.get_ticks_msec())
	main._process(0.016)
	_check(ui.touch_controls.visible and ui.hud.mobile_mode and ui.hud.resume_menu.text == "Menu",
		"mobile HUD and touch overlay active during live gameplay")
	_check("LAMP" in ui.hud.battery.text, "mobile HUD renders compact LAMP label away from stick")

	# Opening Pause modal resets touch controls
	ui.touch_controls.process_touch_event(_touch(0, ui.touch_controls._stick_home + Vector2(30, 0), true))
	ui.touch_controls.process_touch_event(_drag(0, ui.touch_controls._stick_home + Vector2(50, 0)))
	_check(main._player_input.touch_direction != Vector2.ZERO, "active stick drives input controller")
	ui._toggle_pause()
	main._process(0.016)
	_check(not ui.touch_controls.visible and main._player_input.touch_direction == Vector2.ZERO and session.direction == Vector2.ZERO,
		"pause modal hides touch overlay and clears held movement")
	ui._back()

	# Capture resets touch controls
	session.hunter_rows[1] = [Session.Hunter.Status.CAPTURED, -1, Time.get_ticks_msec() + 45000, 0, ""]
	ui.touch_controls.process_touch_event(_touch(0, ui.touch_controls._interact_center, true))
	main._process(0.016)
	_check(not ui.touch_controls.visible and not session.interact,
		"captured player cannot continue holding touch controls")

	# Focus loss clears interrupted input
	session.hunter_rows[1] = [Session.Hunter.Status.ACTIVE, -1, 0, 0, ""]
	main._process(0.016)
	ui.touch_controls.process_touch_event(_touch(1, ui.touch_controls._sprint_center, true))
	main._notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	_check(not main._player_input.touch_sprint and not session.sprint and ui.touch_controls.active_touch_count() == 0,
		"OS application pause clears interrupted touch input immediately")

	main.free()
	print("ANDROID MOBILE UNIT passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
