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
var _status: Label
var _roster: Label
var _view: ArenaView
var _development := false

func _ready() -> void:
	Engine.max_fps = 60
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "arena-bench":
		var workload := Workload.new()
		workload.session = session
		workload.arguments = args
		if DisplayServer.get_name() != "headless":
			_view = ArenaView.new()
			_view.position = Vector2(24, 55)
			_view.session = session
			add_child(_view)
			session.changed.connect(func():
				_view.visible = session.playing
				_view.accept_snapshot(session.tick))
			session.snapshot_received.connect(_view.accept_snapshot)
		add_child(workload)
		return
	_development = args.has("--development")
	var margin := MarginContainer.new()
	margin.position = Vector2(20, 16)
	margin.custom_minimum_size.x = 360
	add_child(margin)
	_panel = VBoxContainer.new()
	margin.add_child(_panel)
	_label("SIGNAL LOST  /  LAN arena")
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
	_start_button = _button("Start arena", func(): session.start_game())
	_disconnect_button = _button("Disconnect / Return to menu", func(): session.leave())
	var interpolate := CheckButton.new()
	interpolate.text = "Interpolate remote players"
	interpolate.button_pressed = true
	interpolate.toggled.connect(func(enabled: bool): _view.interpolate_remote = enabled)
	_panel.add_child(interpolate)
	_status = _label("")
	_roster = _label("")
	_view = ArenaView.new()
	_view.position = Vector2(24, 147)
	_view.session = session
	add_child(_view)
	session.changed.connect(_refresh)
	session.snapshot_received.connect(_view.accept_snapshot)
	_refresh()

func _process(_delta: float) -> void:
	if _view == null or _panel == null or not session.playing:
		return
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	session.direction = Vector2(int(right) - int(left), int(down) - int(up)).limit_length()
	session.sprint = Input.is_physical_key_pressed(KEY_SHIFT)

func _refresh() -> void:
	var in_session := session.peer != null
	_host_button.disabled = in_session
	_join_button.disabled = in_session
	_start_button.visible = session.hosting and not session.playing
	_start_button.disabled = not session.can_start()
	_disconnect_button.visible = in_session
	_status.text = session.status
	if session.hosting and not session.playing and not session.development:
		_status.text += " At least 4 players to start."
	_name_field.get_parent().visible = not session.playing
	_address_field.get_parent().visible = not session.playing
	_bind_field.get_parent().visible = not session.playing
	_port_field.get_parent().visible = not session.playing
	_host_button.visible = not session.playing
	_join_button.visible = not session.playing
	_roster.visible = not session.playing and in_session
	var names := PackedStringArray()
	for id in session.roster:
		names.append(str(session.roster[id]) + (" (host)" if id == 1 else ""))
	_roster.text = "%d/10 connected\n%s" % [names.size(), "\n".join(names)]
	_view.visible = session.playing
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
