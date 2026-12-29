extends Node

const Session = preload("res://networking/session.gd")
const ArenaView = preload("res://ui/arena_view.gd")
const BENCHMARK_SCRIPT := "res://tests/arena_workload.gd"

@onready var session: Session = $Session

const Interface = preload("res://ui/screens/session_interface.gd")
const LabAudio = preload("res://ui/lab_audio.gd")
const PlayerInput = preload("res://ui/player_input.gd")

var _view: ArenaView
var _interface: Interface
var _audio: LabAudio
var _player_input: PlayerInput = PlayerInput.new()
var _hud_refresh := 0.0
var _scripted := false
var _quitting := false
var _frames := 0
var _hud_frames := 0
var _voice_frames := 0
var _max_voices := 0
var _peak_db := -200.0
var _default_vsync := DisplayServer.VSYNC_ENABLED
var _lan_telemetry := false
var _lan_telemetry_dir := "user://lan-telemetry"
var _lan_active_round := -1
var _lan_prev_usec := 0

static func apply_cli_flags(target: Session, args: PackedStringArray) -> Dictionary:
	var result := {"development": args.has("--development"), "lan_telemetry": args.has("--lan-telemetry"), "lan_telemetry_dir": "user://lan-telemetry"}
	if args.has("--reference"):
		target.enet_compression = false
		target.input_suppression = false
		target.compact_snapshots = false
	elif args.has("--compact-snapshots"):
		target.compact_snapshots = true
	for idx in range(args.size() - 1):
		if args[idx] == "--lan-telemetry-dir":
			result.lan_telemetry_dir = args[idx + 1]
	return result

func _ready() -> void:
	Engine.max_fps = 60
	if OS.has_feature("mobile"):
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_default_vsync = DisplayServer.window_get_vsync_mode()
	session.changed.connect(_apply_host_pacing)
	get_window().focus_entered.connect(_apply_host_pacing)
	get_window().focus_exited.connect(_apply_host_pacing)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] in ["arena-bench", "procedural-bench", "hunter-bench", "complete-bench"]:
		if not ResourceLoader.exists(BENCHMARK_SCRIPT, "GDScript"):
			printerr("Benchmark workloads require the source project.")
			get_tree().quit(1)
			return
		var script := load(BENCHMARK_SCRIPT) as GDScript
		var workload: Node = script.new()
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
	session.discovery_enabled = true
	var cli := apply_cli_flags(session, args)
	_lan_telemetry = cli.lan_telemetry
	_lan_telemetry_dir = cli.lan_telemetry_dir
	_view = ArenaView.new()
	_view.session = session
	add_child(_view)
	_attach_presentation(cli.development)
	session.changed.connect(func():
		_view.accept_snapshot(session.tick)
		_track_lan_telemetry())
	session.changed.connect(_audio_phase_changed)
	session.snapshot_received.connect(_view.accept_snapshot)
	session.session_ended.connect(func(_reason: String):
		_flush_lan_telemetry("ended"))
	_connect_audio()
	_view.accept_snapshot(session.tick)
	# Development unlocks unreleased environments in the selector, on every peer.
	# Production availability is the registry's release flag alone.
	if cli.development:
		session.allow_environment_previews = true
	var preview := -1
	if args.has("--preview-bunker"):
		preview = Session.Environments.Id.BUNKER
	elif args.has("--preview-woods"):
		preview = Session.Environments.Id.WOODS
	if preview >= 0:
		# CLI flags preselect an environment; the host can still choose another card.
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
	_interface.input_controller = _player_input
	_interface.development = development
	canvas.add_child(_interface)
	_interface.host_pacing_changed.connect(_apply_host_pacing)
	_interface.lan_telemetry_changed.connect(func(enabled: bool): _lan_telemetry = enabled or OS.get_cmdline_user_args().has("--lan-telemetry"))
	if not _lan_telemetry and _interface._prefs != null:
		_lan_telemetry = bool(_interface._prefs.get_value("telemetry", "record", false))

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
	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):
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

func _track_lan_telemetry() -> void:
	if not _lan_telemetry:
		return
	var phase := session.round_state.phase
	if phase == Session.RoundState.Phase.ACTIVE and _lan_active_round != session.round_state.id:
		_lan_active_round = session.round_state.id
		_lan_prev_usec = Time.get_ticks_usec()
		session.telemetry = Session.Telemetry.new()
		session.telemetry.begin(session.peer)
	elif phase == Session.RoundState.Phase.ROUND_ENDED and _lan_active_round > 0:
		_flush_lan_telemetry("round_ended")
	elif phase == Session.RoundState.Phase.LOBBY and _lan_active_round > 0:
		_flush_lan_telemetry("returned_to_lobby")

func _flush_lan_telemetry(trigger: String) -> void:
	if not _lan_telemetry or _lan_active_round <= 0 or not session.telemetry.active:
		_lan_active_round = -1
		return
	var summary := session.telemetry.finish(session.peer)
	var rid := _lan_active_round
	_lan_active_round = -1
	_lan_prev_usec = 0
	var base_dir := ProjectSettings.globalize_path(_lan_telemetry_dir) if _lan_telemetry_dir.begins_with("user://") else _lan_telemetry_dir
	DirAccess.make_dir_recursive_absolute(base_dir)
	var role := "host" if session.hosting else "guest-%d" % session.local_id
	var path := "%s/lan-%s-r%d-w%d-%d.json" % [
		base_dir, role, rid, session._wire_version(), Time.get_unix_time_from_system()]
	var record := {
		"role": role,
		"trigger": trigger,
		"round_id": rid,
		"wire_version": session._wire_version(),
		"enet_compression": session.enet_compression,
		"input_suppression": session.input_suppression,
		"compact_snapshots": session.compact_snapshots,
		"players": session.roster.size(),
		"environment": session.environment_id(),
		"outcome": session.round_state.outcome,
		"map_revision": session.map_revision,
		"map_digest": session.map_digest_current,
		"telemetry": summary,
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(record, "  ") + "\n")
		file.close()
		print("LAN TELEMETRY wrote=", path)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _interface != null:
		quit_game()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_clear_interrupted_input()

func _clear_interrupted_input() -> void:
	_player_input.reset_touch()
	if _interface != null and _interface.touch_controls != null:
		_interface.touch_controls.reset()
	if not _scripted and session != null:
		session.flush_stop_intent()

func quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	if session != null:
		session.discovery.shutdown()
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
	if _lan_telemetry and session.telemetry.active:
		var now_usec := Time.get_ticks_usec()
		if _lan_prev_usec > 0:
			session.telemetry.frame_ms.append((now_usec - _lan_prev_usec) / 1000.0)
		_lan_prev_usec = now_usec
	if session.playing and not _scripted:
		var active_player := _interface.hud.local_player_active() if _interface.hud != null else true
		var enabled := _interface.modal.is_empty() and active_player
		_player_input.apply_to_session(session, enabled, true)
		if _interface.touch_controls != null:
			var show_touch := _interface.hud.visible and enabled and _interface.is_mobile_ui()
			var lamp_state := _interface.hud.current_lamp_state(Time.get_ticks_msec())
			_interface.touch_controls.set_active_context(show_touch, _interface.hud.prompt.text if _interface.hud.visible else "", bool(lamp_state.on), bool(lamp_state.low))
	elif not _scripted:
		_player_input.reset_touch()
		if _interface.touch_controls != null:
			_interface.touch_controls.reset()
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
