extends Node

const Session = preload("res://networking/session.gd")
const ArenaView = preload("res://ui/arena_view.gd")
const Workload = preload("res://tests/arena_workload.gd")

@onready var session: Session = $Session

const Interface = preload("res://ui/screens/session_interface.gd")

var _view: ArenaView
var _interface: Interface
var _hud_refresh := 0.0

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
	_view = ArenaView.new()
	_view.session = session
	add_child(_view)
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)
	_interface = Interface.new()
	_interface.session = session
	_interface.view = _view
	_interface.development = args.has("--development")
	canvas.add_child(_interface)
	session.changed.connect(func(): _view.accept_snapshot(session.tick))
	session.snapshot_received.connect(_view.accept_snapshot)
	_view.accept_snapshot(session.tick)

func _process(delta: float) -> void:
	if _interface == null:
		return
	if session.playing:
		var enabled := _interface.modal.is_empty()
		session.direction = Input.get_vector("move_left", "move_right", "move_up", "move_down") if enabled else Vector2.ZERO
		session.sprint = enabled and Input.is_action_pressed("sprint")
		session.interact = enabled and Input.is_action_pressed("rescue")
		if enabled and Input.is_action_just_pressed("flashlight"):
			session.flashlight = not session.flashlight
	_hud_refresh -= delta
	if _interface.hud.visible and _hud_refresh <= 0.0:
		_hud_refresh = 0.075
		_interface.hud.update_readout(Time.get_ticks_msec())
