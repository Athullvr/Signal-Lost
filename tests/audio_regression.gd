extends SceneTree

const LabAudio = preload("res://ui/lab_audio.gd")
const Maze = preload("res://gameplay/maze.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const RoundState = preload("res://gameplay/round_state.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")

var _checks := 0
var _failures := 0

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: %s" % label)

func _initialize() -> void:
	var audio := LabAudio.new()
	root.add_child(audio)

	# 1. Headless isolation
	_check(DisplayServer.get_name() == "headless", "running headless")
	_check(not audio.has_audio(), "audio disabled in headless mode")

	# 2. All 26 generated WAV assets present
	var expected_wavs := [
		"res://assets/audio/ambience/lab_hum.wav",
		"res://assets/audio/ambience/blackout_drone.wav",
		"res://assets/audio/sfx/step_concrete_0.wav",
		"res://assets/audio/sfx/step_concrete_1.wav",
		"res://assets/audio/sfx/step_concrete_2.wav",
		"res://assets/audio/sfx/step_metal_0.wav",
		"res://assets/audio/sfx/step_metal_1.wav",
		"res://assets/audio/sfx/hunter_step_0.wav",
		"res://assets/audio/sfx/hunter_step_1.wav",
		"res://assets/audio/sfx/hunter_breath.wav",
		"res://assets/audio/sfx/hunter_pursue.wav",
		"res://assets/audio/sfx/hunter_capture.wav",
		"res://assets/audio/sfx/machinery_loop.wav",
		"res://assets/audio/sfx/fragment_complete.wav",
		"res://assets/audio/sfx/door_servo.wav",
		"res://assets/audio/sfx/lamp_click.wav",
		"res://assets/audio/sfx/battery_low.wav",
		"res://assets/audio/sfx/blackout_drop.wav",
		"res://assets/audio/sfx/blackout_restore.wav",
		"res://assets/audio/sfx/exit_unlock.wav",
		"res://assets/audio/sfx/extracted.wav",
		"res://assets/audio/ui/ui_click.wav",
		"res://assets/audio/ui/countdown_tick.wav",
		"res://assets/audio/ui/outcome_victory.wav",
		"res://assets/audio/ui/outcome_partial.wav",
		"res://assets/audio/ui/outcome_defeat.wav",
	]
	for p in expected_wavs:
		_check(FileAccess.file_exists(p), "wav exists: %s" % p)

	# 3. Pure helpers: muffling & step lifecycle
	_check(LabAudio.muffle_gain_db(true) == 0.0, "clear LOS has 0 dB muffle")
	_check(LabAudio.muffle_gain_db(false) < 0.0, "occluded LOS applies attenuation")
	_check(not LabAudio.should_play_step(0.0, false), "idle player does not step")
	_check(not LabAudio.should_play_step(40000.0, true), "terminal player does not step")
	_check(LabAudio.should_play_step(25000.0, false), "moving active player steps")

	# 4. Event dedup & reset
	_check(audio.dedup_event(1, "door_1"), "first event accepted")
	_check(not audio.dedup_event(1, "door_1"), "duplicate event rejected")
	_check(audio.dedup_event(2, "door_1"), "new round accepts same key")
	audio.reset_state()
	_check(audio.dedup_event(1, "door_1"), "reset clears dedup table")

	# 5. State-edge mapping with real SignalRound & Maze
	var map: Maze = Maze.generate(2026, Maze.VERSION, Maze.defaults(4))
	var roster := {1: "A", 2: "B", 3: "C", 4: "D"}
	var before := map.digest()
	var desc := SignalRound.build_descriptor(map)
	var sr := SignalRound.new(map, roster, 60, 1, desc, before, 0)
	var rows := {
		1: [Hunter.Status.ACTIVE, -1, 0, 0, ""],
		2: [Hunter.Status.ACTIVE, -1, 0, 0, ""],
		3: [Hunter.Status.ACTIVE, -1, 0, 0, ""],
		4: [Hunter.Status.ACTIVE, -1, 0, 0, ""],
	}

	# Checkpoint recovery must NOT emit historical one-shots
	audio.triggered_events.clear()
	sr.completed_mask = 1
	sr.exit_unlocked = true
	sr.blackout_active = true
	audio.handle_complete_event("checkpoint", sr, map, 1, 1, rows)
	_check(audio.triggered_events.is_empty(), "checkpoint does not replay complete one-shots")

	# Reset and test real transitions
	audio.reset_state()
	sr.completed_mask = 0
	sr.exit_unlocked = false
	sr.blackout_active = false
	audio.handle_phase_change(RoundState.Phase.ACTIVE, sr, rows, 1, map, 0, {}, 0, 480000)

	audio.triggered_events.clear()
	sr.completed_mask = 1
	sr.exit_unlocked = true
	audio.handle_complete_event("delta_2", sr, map, 0, 1, rows)
	_check(audio.triggered_events.has("personal:fragment_complete"), "delta_2 triggers fragment_complete")
	_check(audio.triggered_events.has("personal:exit_unlock"), "delta_2 triggers exit_unlock")

	# Duplicate delta_2 must not retrigger
	audio.triggered_events.clear()
	audio.handle_complete_event("delta_2", sr, map, 0, 1, rows)
	_check(audio.triggered_events.is_empty(), "duplicate delta_2 suppressed")

	# Blackout drop / restore
	audio.triggered_events.clear()
	sr.blackout_active = true
	audio.handle_complete_event("delta_5", sr, map, 0, 1, rows)
	_check(audio.triggered_events.has("personal:blackout_drop"), "blackout_drop triggered")
	audio.triggered_events.clear()
	sr.blackout_active = false
	audio.handle_complete_event("delta_5", sr, map, 0, 1, rows)
	_check(audio.triggered_events.has("personal:blackout_restore"), "blackout_restore triggered")

	# Door servo
	audio.triggered_events.clear()
	audio.handle_complete_event("delta_6", sr, map, 1, 1, rows)
	_check(audio.triggered_events.has("spatial:door_servo"), "door_servo triggered on revision bump")
	audio.triggered_events.clear()
	audio.handle_complete_event("delta_6", sr, map, 1, 1, rows)
	_check(audio.triggered_events.is_empty(), "duplicate door_servo suppressed")

	# Round outcomes
	audio.triggered_events.clear()
	audio.handle_phase_change(RoundState.Phase.ROUND_ENDED, sr, rows, 1, map, 1, {"outcome": RoundState.Outcome.VICTORY}, 1000, 1000)
	_check(audio.triggered_events.has("ui:outcome_victory"), "victory outcome cue")
	# The authoritative outcome is an enum; every value needs its own cue.
	for pair: Array in [[RoundState.Outcome.PARTIAL_ESCAPE, "ui:outcome_partial"],
			[RoundState.Outcome.DEFEAT, "ui:outcome_defeat"], [RoundState.Outcome.TIME_EXPIRED, "ui:outcome_defeat"]]:
		audio.handle_phase_change(RoundState.Phase.LOBBY, sr, rows, 1, map, 1, {}, 1000, 1000)
		audio.triggered_events.clear()
		audio.handle_phase_change(RoundState.Phase.ROUND_ENDED, sr, rows, 1, map, 1, {"outcome": pair[0]}, 1000, 1000)
		_check(audio.triggered_events == [pair[1]], "enum outcome cue " + pair[1])

	# Disconnected actor removal from step tracking
	audio.reset_state()
	var pos_a := {1: map.center(map.spawns[0]), 2: map.center(map.spawns[1])}
	audio.update_frame(0.05, RoundState.Phase.ACTIVE, 1, pos_a[1], pos_a, rows, false, Vector2.ZERO, -1, sr, map, 0, 1000)
	_check(audio._prev_pos.has(2), "remote actor tracked")
	pos_a.erase(2)
	audio.update_frame(0.05, RoundState.Phase.ACTIVE, 1, pos_a[1], pos_a, rows, false, Vector2.ZERO, -1, sr, map, 0, 1050)
	_check(not audio._prev_pos.has(2), "disconnected actor pruned")

	# 6. Authoritative hunter noise independence from audio settings
	var h_muted := Hunter.new(map, roster, 60)
	var h_loud := Hunter.new(map, roster, 60)
	audio.apply_settings(0.0, 0.0, 0.0, true)
	var sample_point: Vector2 = map.center(map.objectives[0])
	h_muted.machinery_noise(0, sample_point, 100)
	audio.apply_settings(1.0, 1.0, 1.0, false)
	h_loud.machinery_noise(0, sample_point, 100)
	_check(h_muted._noise.size() == h_loud._noise.size(), "hunter noise independent of audio mute/volume")
	_check(h_muted._noise_id == h_loud._noise_id, "hunter noise id identical regardless of audio settings")

	print("AUDIO REGRESSION: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
