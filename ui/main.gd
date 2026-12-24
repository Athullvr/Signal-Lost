extends Node

const Session = preload("res://networking/session.gd")
const ArenaView = preload("res://ui/arena_view.gd")
const Workload = preload("res://tests/arena_workload.gd")

@onready var session: Session = $Session

const Interface = preload("res://ui/screens/session_interface.gd")
const LabAudio = preload("res://ui/lab_audio.gd")

var _view: ArenaView
var _interface: Interface
var _audio: LabAudio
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
	_audio = LabAudio.new()
	add_child(_audio)
	# Release audio before the engine tears down; see LabAudio.shutdown().
	get_tree().auto_accept_quit = false
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)
	_interface = Interface.new()
	_interface.session = session
	_interface.view = _view
	_interface.audio = _audio
	_interface.development = args.has("--development")
	canvas.add_child(_interface)
	session.changed.connect(func():
		_view.accept_snapshot(session.tick)
		if _audio != null:
			_audio.handle_phase_change(session.round_state.phase, session.signal_round,
				session.hunter_rows, session.local_id, session.world, session.map_revision,
				{"outcome": session.round_state.outcome}, Time.get_ticks_msec(), session.round_state.deadline_ms))
	session.snapshot_received.connect(_view.accept_snapshot)
	session.complete_changed.connect(func(kind: String):
		if _audio != null:
			_audio.handle_complete_event(kind, session.signal_round, session.world,
				session.map_revision, session.local_id, session.hunter_rows))
	session.hunter_changed.connect(func(kind: String, ids: Array):
		if _audio != null:
			_audio.handle_hunter_event(kind, ids, session.signal_round, session.hunter_rows,
				session.positions, session.local_id, session.world, session.map_revision))
	session.session_ended.connect(func(_reason: String):
		if _audio != null:
			_audio.reset_state())
	_view.accept_snapshot(session.tick)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _interface != null:
		quit_game()

func quit_game() -> void:
	if _audio != null:
		_audio.shutdown()
	get_tree().quit()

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
	if _audio != null:
		var now_ms := Time.get_ticks_msec()
		if session.round_state.phase == Session.RoundState.Phase.COUNTDOWN:
			_audio.handle_phase_change(session.round_state.phase, session.signal_round,
				session.hunter_rows, session.local_id, session.world, session.map_revision,
				session.complete_summary, now_ms, session.round_state.deadline_ms)
		var local_pos: Vector2 = session.positions.get(session.local_id, Vector2.ZERO)
		var h_mode: int = session.hunter.mode if session.hunter != null else -1
		_audio.update_frame(delta, session.round_state.phase, session.local_id, local_pos,
			session.positions, session.hunter_rows, session.hunter_ready, session.hunter_position,
			h_mode, session.signal_round, session.world, session.map_revision, now_ms)
	_hud_refresh -= delta
	if _interface.hud.visible and _hud_refresh <= 0.0:
		_hud_refresh = 0.075
		_interface.hud.update_readout(Time.get_ticks_msec())
