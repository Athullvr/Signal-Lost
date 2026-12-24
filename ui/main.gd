extends Node

const Session = preload("res://networking/session.gd")
const ArenaView = preload("res://ui/arena_view.gd")
const Workload = preload("res://tests/arena_workload.gd")

@onready var session: Session = $Session

var _panel: VBoxContainer
var _name_field: LineEdit
var _address_field: LineEdit
var _bind_field: LineEdit
var _port_field: LineEdit
var _host_button: Button
var _join_button: Button
var _start_button: Button
var _disconnect_button: Button
var _return_button: Button
var _clock: Label
var _controls: Label
var _objective_hud: Label
var _rescue: Label
var _status: Label
var _roster: Label
var _summary_label: Label
var _view: ArenaView
var _development := false

func _ready() -> void:
	Engine.max_fps = 60
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] in ["arena-bench", "procedural-bench", "hunter-bench", "complete-bench"]:
		var workload := Workload.new()
		workload.session = session
		workload.arguments = args
		if DisplayServer.get_name() != "headless":
			_view = ArenaView.new()
			_view.position = Vector2(24, 55)
			_view.session = session
			add_child(_view)
			session.changed.connect(func():
				_view.accept_snapshot(session.tick))
			session.snapshot_received.connect(_view.accept_snapshot)
		add_child(workload)
		return
	session.hunter_mode = true
	session.complete_mode = true
	_development = args.has("--development")
	var hud := CanvasLayer.new()
	add_child(hud)
	var margin := MarginContainer.new()
	margin.position = Vector2(20, 16)
	margin.custom_minimum_size.x = 360
	hud.add_child(margin)
	_panel = VBoxContainer.new()
	margin.add_child(_panel)
	_label("SIGNAL LOST")
	if _development:
		_label("Development lobby · 1–10 players")
	_name_field = _field("Display name", "Player")
	_name_field.max_length = 24
	_address_field = _field("Host IP for joining", "127.0.0.1")
	_bind_field = _field("Local bind address for hosting", "0.0.0.0")
	_port_field = _field("UDP port", "31853")
	_host_button = _button("Host game", func():
		session.host_game(_name_field.text, _bind_field.text.strip_edges(), _port(), _development))
	_join_button = _button("Join game", func():
		session.join_game(_name_field.text, _address_field.text.strip_edges(), _port()))
	_start_button = _button("Start round", func(): session.start_game())
	_return_button = _button("Return to lobby", func(): session.return_to_lobby())
	_disconnect_button = _button("Disconnect / Return to menu", func(): session.leave())
	var interpolate := CheckButton.new()
	interpolate.text = "Interpolate remote players"
	interpolate.button_pressed = true
	interpolate.toggled.connect(func(enabled: bool): _view.interpolate_remote = enabled)
	_panel.add_child(interpolate)
	_status = _label("")
	_roster = _label("")
	_clock = _label("")
	_clock.add_theme_font_size_override("font_size", 24)
	_controls = _label("WASD / arrows · Shift sprint · E rescue / task / exit · F flashlight")
	_objective_hud = _label("")
	_rescue = _label("")
	_summary_label = _label("")
	_view = ArenaView.new()
	_view.session = session
	add_child(_view)
	session.changed.connect(_refresh)
	session.snapshot_received.connect(_view.accept_snapshot)
	_refresh()

func _process(_delta: float) -> void:
	if _panel == null:
		return
	if session.round_state.phase in [Session.RoundState.Phase.COUNTDOWN, Session.RoundState.Phase.ACTIVE]:
		var seconds := ceili(session.round_state.remaining_ms(Time.get_ticks_msec()) / 1000.0)
		if session.round_state.phase == Session.RoundState.Phase.COUNTDOWN:
			_clock.text = "Starting in %d" % seconds
		else:
			_clock.text = "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
	if session.playing:
		session.direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		session.sprint = Input.is_action_pressed("sprint")
		session.interact = Input.is_action_pressed("rescue")
		if Input.is_action_just_pressed("flashlight"):
			session.flashlight = not session.flashlight
	_rescue.text = _rescue_prompt() if session.playing else ""
	_objective_hud.text = _objective_text() if session.playing and session.signal_round != null else ""

func _objective_text() -> String:
	var sr := session.signal_round
	var now := Time.get_ticks_msec()
	var parts := PackedStringArray()
	parts.append("Fragments %d/%d · Exit: %s" % [sr.fragments, sr.required_fragments, "UNLOCKED" if sr.exit_unlocked else "LOCKED"])
	var rem_ms := sr.lamp_charge_at(session.local_id, now)
	var lamp_on := bool(sr.lamps.get(session.local_id, {}).get("on", false))
	var bat_text := "Battery empty" if rem_ms <= 0 else ("Battery %d%% (%ds)%s" % [roundi(100.0 * rem_ms / sr.battery_max_ms), ceili(rem_ms / 1000.0), " LOW" if rem_ms <= sr.LOW_BATTERY_MS else ""])
	parts.append("Lamp: %s · %s" % ["ON" if lamp_on else "OFF", bat_text])
	if sr.blackout_active:
		parts.append("BLACKOUT · %ds" % ceili(maxi(0, sr.blackout_end_ms - now) / 1000.0))
	if sr.door_cell >= 0:
		parts.append("Shortcut: %s (rev %d)" % ["OPEN" if sr.door_value == 1 else "CLOSED", sr.map_revision])
	var captured := 0
	var escaped := 0
	for row: Array in session.hunter_rows.values():
		captured += int(row[0] == Session.Hunter.Status.CAPTURED)
		escaped += int(row[0] == Session.Hunter.Status.ESCAPED)
	if captured > 0 or escaped > 0:
		parts.append("Captured: %d · Escaped: %d" % [captured, escaped])
	return "\n".join(parts)

func _rescue_prompt() -> String:
	var id := session.local_id
	var row: Array = session.hunter_rows.get(id, [])
	if row.is_empty():
		return ""
	var now := Time.get_ticks_msec()
	match row[0]:
		Session.Hunter.Status.CAPTURED:
			return "Captured · %ds for a teammate to rescue you" % ceili(maxi(0, row[2] - now) / 1000.0)
		Session.Hunter.Status.ELIMINATED:
			return "Eliminated · spectating"
		Session.Hunter.Status.ESCAPED:
			return "Escaped · spectating"
	if session.hunter_holds.has(id):
		return "Rescuing · %.1fs" % (maxi(0, session.hunter_holds[id][1] - now) / 1000.0)
	for other in session.hunter_rows:
		if session.hunter_rows[other][0] == Session.Hunter.Status.CAPTURED and session.positions.has(other) 				and session.positions.has(id) and session.positions[id].distance_to(session.positions[other]) <= 40.0:
			return "Hold E to rescue"
	if session.signal_round != null:
		var sr := session.signal_round
		if sr.gate_holds.has(id):
			return "Extracting · %.1fs" % (maxi(0, int(sr.gate_holds[id].end_ms) - now) / 1000.0)
		if sr.exit_unlocked and session.hunter != null and sr.exit_in_range(id, session.positions, session.hunter.nav):
			return "Hold E to extract"
		if session.hunter != null:
			var cand := sr.pad_candidate(id, session.positions, session.hunter.nav)
			if not cand.is_empty():
				var st_id: int = cand.station
				var pct := roundi(100.0 * sr.station_work[st_id] / maxi(1, sr.station_target[st_id]))
				var rate: int = sr.station_rate[st_id]
				if rate > 0:
					return "Working %s · %d%% (%s)" % ["relay" if sr.stations[st_id].is_relay else "terminal", pct, "CO-OP 3x" if rate >= 3 else "SOLO 1x"]
				return "Hold E to repair %s (%d%%)" % ["relay" if sr.stations[st_id].is_relay else "terminal", pct]
	return ""

func _refresh() -> void:
	var in_session := session.peer != null
	var phase := session.round_state.phase
	var in_lobby := phase == Session.RoundState.Phase.LOBBY
	_return_button.visible = session.hosting and phase == Session.RoundState.Phase.ROUND_ENDED
	_clock.visible = phase in [Session.RoundState.Phase.COUNTDOWN, Session.RoundState.Phase.ACTIVE]
	_controls.visible = phase == Session.RoundState.Phase.ACTIVE
	_objective_hud.visible = phase == Session.RoundState.Phase.ACTIVE and session.signal_round != null
	_summary_label.visible = phase == Session.RoundState.Phase.ROUND_ENDED and not session.complete_summary.is_empty()
	if _summary_label.visible:
		var sm := session.complete_summary
		var outcome_names := {
			Session.RoundState.Outcome.VICTORY: "VICTORY",
			Session.RoundState.Outcome.PARTIAL_ESCAPE: "PARTIAL ESCAPE",
			Session.RoundState.Outcome.DEFEAT: "DEFEAT",
			Session.RoundState.Outcome.TIME_EXPIRED: "TIME EXPIRED (LOSS)",
		}
		var lines := PackedStringArray()
		lines.append("%s · %s" % [outcome_names.get(int(sm.get("outcome", 0)), "ENDED"), str(sm.get("reason", ""))])
		lines.append("Fragments %d/%d · Escaped %d/%d · %ds" % [
			int(sm.get("fragments", 0)), int(sm.get("required", 0)),
			int(sm.get("escaped", 0)), int(sm.get("total", 0)),
			roundi(float(sm.get("elapsed_ms", 0)) / 1000.0)])
		_summary_label.text = "\n".join(lines)
	_host_button.disabled = in_session
	_join_button.disabled = in_session
	_start_button.visible = session.hosting and in_lobby
	_start_button.disabled = not session.can_start()
	_disconnect_button.visible = in_session
	_status.text = session.status
	if session.hosting and in_lobby and not session.development:
		_status.text += " At least 4 players to start."
	_name_field.get_parent().visible = in_lobby
	_address_field.get_parent().visible = in_lobby
	_bind_field.get_parent().visible = in_lobby
	_port_field.get_parent().visible = in_lobby
	_host_button.visible = in_lobby
	_join_button.visible = in_lobby
	_roster.visible = in_lobby and in_session
	var names := PackedStringArray()
	for id in session.roster:
		names.append(str(session.roster[id]) + (" (host)" if id == 1 else ""))
	_roster.text = "%d/10 connected\n%s" % [names.size(), "\n".join(names)]
	_view.accept_snapshot(session.tick)

func _label(value: String) -> Label:
	var label := Label.new()
	label.text = value
	_panel.add_child(label)
	return label

func _field(caption: String, default: String) -> LineEdit:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = caption
	row.add_child(label)
	var field := LineEdit.new()
	field.text = default
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	_panel.add_child(row)
	return field

func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	_panel.add_child(button)
	return button

func _port() -> int:
	return _port_field.text.to_int() if _port_field.text.is_valid_int() else 0
