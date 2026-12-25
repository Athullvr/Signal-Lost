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
var _scripted := false
var _quitting := false
var _frames := 0
var _hud_frames := 0
var _voice_frames := 0
var _max_voices := 0
var _peak_db := -200.0
var _default_vsync := DisplayServer.VSYNC_ENABLED

func _ready() -> void:
	Engine.max_fps = 60
	_default_vsync = DisplayServer.window_get_vsync_mode()
	session.changed.connect(_apply_host_pacing)
	get_window().focus_entered.connect(_apply_host_pacing)
	get_window().focus_exited.connect(_apply_host_pacing)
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
			if OS.get_environment("SIGNAL_FULL_PRESENTATION") == "1":
				_scripted = true
				_view.position = Vector2.ZERO
				_attach_presentation(false)
				session.changed.connect(_audio_phase_changed)
				_connect_audio()
		add_child(workload)
		return
	session.hunter_mode = true
	session.complete_mode = true
	_view = ArenaView.new()
	_view.session = session
	add_child(_view)
	_attach_presentation(args.has("--development"))
	session.changed.connect(func():
		_view.accept_snapshot(session.tick))
	session.changed.connect(_audio_phase_changed)
	session.snapshot_received.connect(_view.accept_snapshot)
	_connect_audio()
	_view.accept_snapshot(session.tick)
	# Development unlocks unreleased environments in the selector, on every peer.
	# Production availability is the registry's release flag alone.
	if args.has("--development"):
		session.allow_environment_previews = true
	var preview := -1
	if args.has("--preview-bunker"):
		preview = Session.Environments.Id.BUNKER
	elif args.has("--preview-woods"):
		preview = Session.Environments.Id.WOODS
	if preview >= 0 and args.has("--development"):
		# The preview flags only preselect; the host can still choose another card.
		var pending := {"apply": true}
		session.changed.connect(func():
			if not session.hosting:
				pending.apply = true
			elif pending.apply:
				pending.apply = false
				session.select_environment(preview))

# Audio and HUD, shared by normal play and the full-presentation benchmark.
func _attach_presentation(development: bool) -> void:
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
	_interface.development = development
	canvas.add_child(_interface)
	_interface.host_pacing_changed.connect(_apply_host_pacing)

func _connect_audio() -> void:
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

func _audio_phase_changed() -> void:
	if _audio != null:
		_audio.handle_phase_change(session.round_state.phase, session.signal_round,
			session.hunter_rows, session.local_id, session.world, session.map_revision,
			{"outcome": session.round_state.outcome}, Time.get_ticks_msec(), session.round_state.deadline_ms)

# Evidence that the benchmark really exercised audio and HUD.
func _sample_presentation() -> void:
	_frames += 1
	_hud_frames += int(_interface.hud.visible)
	var voices := 0
	for child in _audio.get_children():
		if (child is AudioStreamPlayer or child is AudioStreamPlayer2D) and child.playing:
			voices += 1
	_voice_frames += int(voices > 0)
	_max_voices = maxi(_max_voices, voices)
	_peak_db = maxf(_peak_db, AudioServer.get_bus_peak_volume_left_db(0, 0))

func _exit_tree() -> void:
	if _scripted and _frames > 0:
		print("PRESENTATION driver=%s muted=%s low_quality=%s effects=%s frames=%d hud_frames=%d voice_frames=%d max_voices=%d master_peak_db=%.1f viewport=%s max_fps=%d gpu=%s" % [
			AudioServer.get_driver_name(), _audio.muted, _view._lighting._low_quality, _view._effects != null,
			_frames, _hud_frames, _voice_frames, _max_voices, _peak_db, get_viewport().get_visible_rect().size,
			Engine.max_fps, RenderingServer.get_video_adapter_name()])

# A window that the compositor stops presenting can block in the VSync swap, which
# stalls simulation and network polling. The 60 FPS cap paces the process instead:
# always while hosting, and for a guest only while its window lacks focus.
func _apply_host_pacing() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var smooth := _interface == null or _interface.background_hosting
	# Benchmark control: reproduce the previous VSync-on host.
	if OS.get_environment("SIGNAL_HOST_VSYNC") == "on":
		smooth = false
	var away := session.peer != null and not get_window().has_focus()
	var mode := DisplayServer.VSYNC_DISABLED if smooth and (session.hosting or away) else _default_vsync
	if DisplayServer.window_get_vsync_mode() != mode:
		DisplayServer.window_set_vsync_mode(mode)
		print("PACING vsync_mode=", mode, " hosting=", session.hosting)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _interface != null:
		quit_game()

func quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	if _audio != null:
		_audio.shutdown()
		# The mix thread releases stopped playbacks asynchronously; quitting in
		# the same frame can still leak them.
		await get_tree().create_timer(0.15, true, false, true).timeout
	get_tree().quit()

func _process(delta: float) -> void:
	if _interface == null or _quitting:
		return
	if _scripted:
		_sample_presentation()
	if session.playing and not _scripted:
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
