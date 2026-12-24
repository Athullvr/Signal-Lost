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
var _rescue: Label
var _status: Label
var _roster: Label
var _view: ArenaView
var _development := false

func _ready() -> void:
	Engine.max_fps = 60
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] in ["arena-bench", "procedural-bench", "hunter-bench"]:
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
	_controls = _label("WASD / arrows · Shift to sprint · E to rescue")
	_rescue = _label("")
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
	_rescue.text = _rescue_prompt() if session.playing else ""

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
			return "Your rescue window expired."
	if session.hunter_holds.has(id):
		return "Rescuing · %.1fs" % (maxi(0, session.hunter_holds[id][1] - now) / 1000.0)
	for other in session.hunter_rows:
		if session.hunter_rows[other][0] == Session.Hunter.Status.CAPTURED and session.positions.has(other) 				and session.positions.has(id) and session.positions[id].distance_to(session.positions[other]) <= 40.0:
			return "Hold E to rescue"
	return ""

func _refresh() -> void:
	var in_session := session.peer != null
	var phase := session.round_state.phase
	var in_lobby := phase == Session.RoundState.Phase.LOBBY
	_return_button.visible = session.hosting and phase == Session.RoundState.Phase.ROUND_ENDED
	_clock.visible = phase in [Session.RoundState.Phase.COUNTDOWN, Session.RoundState.Phase.ACTIVE]
	_controls.visible = phase == Session.RoundState.Phase.ACTIVE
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
