extends Node

const WoodsSectors = preload("res://ui/woods_sectors.gd")
const Presentation = preload("res://ui/environment_presentation.gd")
const Maze = preload("res://gameplay/maze.gd")
const Hunter = preload("res://gameplay/hunter_round.gd")
const HunterNavigation = preload("res://gameplay/hunter_navigation.gd")
const RoundState = preload("res://gameplay/round_state.gd")
const SignalRound = preload("res://gameplay/signal_round.gd")

const BUS_AMBIENCE := "Ambience"
const BUS_SFX := "SFX"
const BUS_UI := "UI"

const MAX_SPATIAL_VOICES := 10
const MAX_MACHINERY_VOICES := 2
const MAX_SFX_DIST := 420.0
const MAX_MACHINERY_DIST := 360.0
const MAX_HUNTER_AUDIBLE_DIST := 360.0
const MAX_STEP_SPEED_SQ := 16.0
const MUFFLE_DB := -7.0
const MUFFLE_PITCH := 0.88

var _enabled := false
var _streams := {}
var _environment := -1
var _bank: Presentation.Profile
var _woods: WoodsSectors
var _woods_map: Maze
var _rng := RandomNumberGenerator.new()

var _listener: AudioListener2D
var _ambience_hum: AudioStreamPlayer
var _ambience_drone: AudioStreamPlayer
var _spatial_pool: Array[AudioStreamPlayer2D] = []
var _spatial_cursor := 0
var _machinery_pool: Array[AudioStreamPlayer2D] = []
var _ui_player: AudioStreamPlayer
var _personal_player: AudioStreamPlayer

# Audio settings (0.0..1.0 linear)
var master_volume := 0.85
var sfx_volume := 0.85
var ambient_volume := 0.70
var muted := false

# Tracked baseline state for edge detection & deduplication
var _last_phase := -1
var _last_round_id := -1
var _last_exit_unlocked := false
var _last_blackout := false
var _last_map_rev := -1
var _last_completed_mask := 0
var _last_lamp_on := false
var _last_low_battery_warned := false
var _last_countdown_sec := -1
var _last_hunter_mode := -1
var _last_capture_rows := {}
var _last_escape_rows := {}
var _seen_event_keys := {}
var _nav: HunterNavigation
var _nav_map: Maze
var _nav_rev := -1

# Footstep & breath accumulation
var _prev_pos := {}
var _step_accum := {}
var _step_cooldown := {}
var _hunter_prev_pos := Vector2.ZERO
var _hunter_has_prev := false
var _hunter_step_accum := 0.0
var _hunter_breath_cd := 4.5
var _ambience_active := false

# Counters for regression inspection
var triggered_events: Array[String] = []

func _ready() -> void:
	_rng.seed = 0x51a0d10
	if DisplayServer.get_name() == "headless":
		_enabled = false
		return
	_ensure_buses()
	_load_streams()
	_build_players()
	_select_bank(Maze.Environments.DEFAULT)
	apply_settings(master_volume, sfx_volume, ambient_volume, muted)
	_enabled = true

func has_audio() -> bool:
	return _enabled

func _ensure_buses() -> void:
	for bus_name in [BUS_AMBIENCE, BUS_SFX, BUS_UI]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.get_bus_count()
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")

func _load_wav(path: String, looping := false) -> AudioStream:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStream
	if looping and stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var ch := 2 if wav.stereo else 1
		var total_frames := int(wav.data.size() / maxi(1, bytes_per_sample * ch))
		if total_frames > 0:
			wav.loop_end = total_frames
	return stream

func _load_streams() -> void:
	for i in range(2):
		_streams["hunter_step_%d" % i] = _load_wav("res://assets/audio/sfx/hunter_step_%d.wav" % i)
	for name in [
		"hunter_breath", "hunter_pursue", "hunter_capture",
		"fragment_complete", "door_servo", "lamp_click", "battery_low",
		"blackout_drop", "blackout_restore", "exit_unlock", "extracted"
	]:
		_streams[name] = _load_wav("res://assets/audio/sfx/%s.wav" % name)
	for name in ["ui_click", "countdown_tick", "outcome_victory", "outcome_partial", "outcome_defeat"]:
		_streams[name] = _load_wav("res://assets/audio/ui/%s.wav" % name)

func _build_players() -> void:
	_listener = AudioListener2D.new()
	add_child(_listener)
	_listener.make_current()

	_ambience_hum = AudioStreamPlayer.new()
	_ambience_hum.bus = BUS_AMBIENCE
	_ambience_hum.volume_db = -14.0
	add_child(_ambience_hum)

	_ambience_drone = AudioStreamPlayer.new()
	_ambience_drone.bus = BUS_AMBIENCE
	_ambience_drone.volume_db = -40.0
	add_child(_ambience_drone)

	for i in range(MAX_SPATIAL_VOICES):
		var p := AudioStreamPlayer2D.new()
		p.bus = BUS_SFX
		p.max_distance = MAX_SFX_DIST
		p.attenuation = 1.6
		p.panning_strength = 1.0
		add_child(p)
		_spatial_pool.append(p)

	for i in range(MAX_MACHINERY_VOICES):
		var m := AudioStreamPlayer2D.new()
		m.bus = BUS_SFX
		m.max_distance = MAX_MACHINERY_DIST
		m.attenuation = 1.5
		m.panning_strength = 1.0
		add_child(m)
		_machinery_pool.append(m)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = BUS_UI
	add_child(_ui_player)

	_personal_player = AudioStreamPlayer.new()
	_personal_player.bus = BUS_SFX
	add_child(_personal_player)

func _select_bank(environment: int) -> void:
	if _environment == environment:
		return
	if _bank != null:
		for surface in _bank.steps:
			for i in range(_bank.steps[surface]):
				_streams.erase("step_%s_%d" % [surface, i])
	_environment = environment
	_bank = Presentation.profile(environment)
	_ambience_hum.stop()
	_ambience_drone.stop()
	for voice in _spatial_pool:
		voice.stop()
		voice.stream = null
	for clip: String in [_bank.door_clip, _bank.complete_clip]:
		if not _streams.has(clip):
			_streams[clip] = _load_wav("res://assets/audio/sfx/%s.wav" % clip)
	_ambience_hum.stream = _load_wav(_bank.ambient_loop, true)
	_ambience_drone.stream = _load_wav(_bank.blackout_loop, true)
	var machinery := _load_wav(_bank.interaction_loop, true)
	for voice in _machinery_pool:
		voice.stop()
		voice.stream = machinery
	for surface in _bank.steps:
		for i in range(_bank.steps[surface]):
			var key := "step_%s_%d" % [surface, i]
			_streams[key] = _load_wav("res://assets/audio/sfx/%s.wav" % key)

static func _linear_to_db_clamped(value: float) -> float:
	var v := clampf(value, 0.0, 1.0)
	if v <= 0.001:
		return -80.0
	return linear_to_db(v)

func apply_settings(master: float, sfx: float, ambient: float, mute: bool) -> void:
	master_volume = clampf(master, 0.0, 1.0)
	sfx_volume = clampf(sfx, 0.0, 1.0)
	ambient_volume = clampf(ambient, 0.0, 1.0)
	muted = mute
	if not _enabled and DisplayServer.get_name() == "headless":
		return
	var m_idx := AudioServer.get_bus_index("Master")
	if m_idx >= 0:
		AudioServer.set_bus_mute(m_idx, muted)
		AudioServer.set_bus_volume_db(m_idx, _linear_to_db_clamped(master_volume))
	var s_idx := AudioServer.get_bus_index(BUS_SFX)
	if s_idx >= 0:
		AudioServer.set_bus_volume_db(s_idx, _linear_to_db_clamped(sfx_volume))
	var u_idx := AudioServer.get_bus_index(BUS_UI)
	if u_idx >= 0:
		AudioServer.set_bus_volume_db(u_idx, _linear_to_db_clamped(sfx_volume))
	var a_idx := AudioServer.get_bus_index(BUS_AMBIENCE)
	if a_idx >= 0:
		AudioServer.set_bus_volume_db(a_idx, _linear_to_db_clamped(ambient_volume))

func play_ui(kind: String) -> void:
	_record_trigger("ui:" + kind)
	if not _enabled or _ui_player == null:
		return
	var stream := _streams.get(kind) as AudioStream
	if stream == null:
		return
	_ui_player.stream = stream
	_ui_player.volume_db = -6.0 if kind == "ui_click" else -4.0
	_ui_player.play()

func _play_personal(kind: String, volume_db := -4.0, pitch := 1.0) -> void:
	_record_trigger("personal:" + kind)
	if not _enabled or _personal_player == null:
		return
	var stream := _streams.get(kind) as AudioStream
	if stream == null:
		return
	_personal_player.stream = stream
	_personal_player.volume_db = volume_db
	_personal_player.pitch_scale = pitch
	_personal_player.play()

func _play_spatial(kind: String, world_pos: Vector2, volume_db := -3.0, pitch := 1.0, max_dist := MAX_SFX_DIST) -> void:
	_record_trigger("spatial:" + kind)
	if not _enabled or _spatial_pool.is_empty():
		return
	var stream := _streams.get(kind) as AudioStream
	if stream == null:
		return
	var listener_pos := _listener.global_position if _listener != null else world_pos
	if listener_pos.distance_to(world_pos) > max_dist:
		return
	var clear_los := _has_clear_los(listener_pos, world_pos)
	var player := _spatial_pool[_spatial_cursor]
	_spatial_cursor = (_spatial_cursor + 1) % _spatial_pool.size()
	player.global_position = world_pos
	player.max_distance = max_dist
	player.stream = stream
	player.volume_db = volume_db + muffle_gain_db(clear_los)
	player.pitch_scale = pitch * (1.0 if clear_los else MUFFLE_PITCH)
	player.play()

func _has_clear_los(from: Vector2, to: Vector2) -> bool:
	if _nav == null or _nav_map == null:
		return true
	return _nav.visible(from, to)

func _record_trigger(tag: String) -> void:
	triggered_events.append(tag)
	if triggered_events.size() > 64:
		triggered_events.pop_front()

# Pure helpers (deterministic & testable headless)
static func muffle_gain_db(clear_los: bool) -> float:
	return 0.0 if clear_los else MUFFLE_DB

static func should_play_step(speed_sq: float, is_terminal: bool) -> bool:
	return (not is_terminal) and speed_sq > MAX_STEP_SPEED_SQ

func dedup_event(round_id: int, key: String) -> bool:
	var full := "%d:%s" % [round_id, key]
	if _seen_event_keys.has(full):
		return false
	_seen_event_keys[full] = true
	return true

func is_metal_tile(map: Maze, pos: Vector2) -> bool:
	if map == null:
		return false
	var cell := Vector2i((pos / Maze.CELL_SIZE).floor())
	# Deterministic visual floor variation: industrial grating stripes near corridors/junctions
	return ((cell.x + cell.y) % 5 == 0)

func _footstep_clip(map: Maze, pos: Vector2) -> String:
	if _bank == null:
		return ""
	var surface := _bank.alternate_surface if is_metal_tile(map, pos) else _bank.primary_surface
	if _bank.effects == &"woods":
		# Same material query that paints the floor.
		if _woods_map != map:
			_woods_map = map
			_woods = WoodsSectors.build_woods(map)
		surface = _woods.surface(map, map.index(Vector2i((pos / Maze.CELL_SIZE).floor())))
	var variants: int = _bank.steps.get(surface, 0)
	return "step_%s_%d" % [surface, _rng.randi_range(0, variants - 1)] if variants > 0 else ""

func reset_state() -> void:
	_last_round_id = -1
	_last_exit_unlocked = false
	_last_blackout = false
	_last_map_rev = -1
	_last_completed_mask = 0
	_last_lamp_on = false
	_last_low_battery_warned = false
	_last_countdown_sec = -1
	_last_hunter_mode = -1
	_last_capture_rows.clear()
	_last_escape_rows.clear()
	_seen_event_keys.clear()
	_prev_pos.clear()
	_step_accum.clear()
	_step_cooldown.clear()
	_hunter_has_prev = false
	_hunter_step_accum = 0.0
	_hunter_breath_cd = 4.5
	_ambience_active = false
	_nav = null
	_nav_map = null
	_nav_rev = -1
	_woods = null
	_woods_map = null
	stop_all()
	_stop_outcome()

# The outcome cue outlives stop_all() while its screen is up, and ends with it.
func _stop_outcome() -> void:
	if _ui_player != null and _ui_player.stream != null and _ui_player.stream in [
			_streams.get("outcome_victory"), _streams.get("outcome_partial"), _streams.get("outcome_defeat")]:
		_ui_player.stop()

# Playbacks still active at engine exit leak. Freeing the players releases them;
# stop() alone does not when the application quits in the same frame.
func shutdown() -> void:
	_enabled = false
	for child in get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer2D:
			child.stop()
			child.free()
	_ambience_hum = null
	_ambience_drone = null
	_ui_player = null
	_personal_player = null
	_spatial_pool.clear()
	_machinery_pool.clear()
	_streams.clear()

func _exit_tree() -> void:
	shutdown()

func stop_all() -> void:
	if not _enabled:
		return
	if _ambience_hum != null and _ambience_hum.playing:
		_ambience_hum.stop()
	if _ambience_drone != null and _ambience_drone.playing:
		_ambience_drone.stop()
	for p in _spatial_pool:
		if p.playing:
			p.stop()
	for m in _machinery_pool:
		if m.playing:
			m.stop()
	if _personal_player != null and _personal_player.playing:
		_personal_player.stop()

func _sync_nav(map: Maze, map_revision: int) -> void:
	if map == null:
		_nav = null
		_nav_map = null
		_nav_rev = -1
		return
	if _nav_map != map or _nav_rev != map_revision:
		if _enabled:
			_select_bank(map.config.theme)
		_nav_map = map
		_nav_rev = map_revision
		_nav = HunterNavigation.new(map)

func _anchor_baseline(sr: SignalRound, rows: Dictionary, local_id: int, map_revision: int) -> void:
	if sr != null:
		_last_round_id = sr.round_id
		_last_exit_unlocked = sr.exit_unlocked
		_last_blackout = sr.blackout_active
		_last_completed_mask = sr.completed_mask
		var lamp: Dictionary = sr.lamps.get(local_id, {})
		_last_lamp_on = bool(lamp.get("on", false))
	_last_map_rev = map_revision
	_last_capture_rows.clear()
	_last_escape_rows.clear()
	for id in rows:
		var r: Array = rows[id]
		if r.size() > 0:
			if r[0] == Hunter.Status.CAPTURED:
				_last_capture_rows[id] = true
			elif r[0] == Hunter.Status.ESCAPED:
				_last_escape_rows[id] = true

func handle_phase_change(phase: int, sr: SignalRound, rows: Dictionary, local_id: int,
		map: Maze, map_revision: int, summary: Dictionary, now_ms: int, end_ms: int) -> void:
	_sync_nav(map, map_revision)
	if phase == RoundState.Phase.COUNTDOWN:
		if _last_phase != RoundState.Phase.COUNTDOWN:
			reset_state()
			_anchor_baseline(sr, rows, local_id, map_revision)
		var sec := ceili(maxf(0.0, float(end_ms - now_ms)) / 1000.0)
		if sec > 0 and sec <= 3 and sec != _last_countdown_sec:
			_last_countdown_sec = sec
			play_ui("countdown_tick")
	elif phase == RoundState.Phase.ACTIVE:
		if _last_phase != RoundState.Phase.ACTIVE:
			if _last_phase != RoundState.Phase.COUNTDOWN:
				reset_state()
			_anchor_baseline(sr, rows, local_id, map_revision)
		_start_ambience()
	elif phase == RoundState.Phase.ROUND_ENDED:
		if _last_phase != RoundState.Phase.ROUND_ENDED:
			stop_all()
			var outcome := int(summary.get("outcome", RoundState.Outcome.NONE))
			if outcome == RoundState.Outcome.VICTORY:
				play_ui("outcome_victory")
			elif outcome == RoundState.Outcome.PARTIAL_ESCAPE:
				play_ui("outcome_partial")
			else:
				play_ui("outcome_defeat")
	elif phase == RoundState.Phase.LOBBY:
		if _last_phase != RoundState.Phase.LOBBY:
			reset_state()
	_last_phase = phase

func _start_ambience() -> void:
	_ambience_active = true
	if not _enabled:
		return
	if _ambience_hum != null and not _ambience_hum.playing and _ambience_hum.stream != null:
		_ambience_hum.play()
	if _ambience_drone != null and not _ambience_drone.playing and _ambience_drone.stream != null:
		_ambience_drone.play()

func handle_complete_event(kind: String, sr: SignalRound, map: Maze,
		map_revision: int, local_id: int, rows: Dictionary) -> void:
	_sync_nav(map, map_revision)
	if sr == null:
		return
	if kind == "checkpoint":
		# Re-anchor baseline silently; never replay historical one-shots on recovery.
		_anchor_baseline(sr, rows, local_id, map_revision)
		return
	var rid := sr.round_id
	if kind == "delta_2":
		if sr.completed_mask != _last_completed_mask:
			var newly_done := sr.completed_mask & (~_last_completed_mask)
			_last_completed_mask = sr.completed_mask
			if newly_done != 0 and dedup_event(rid, "comp_%d" % sr.completed_mask):
				_play_personal(_bank.complete_clip if _bank != null else "fragment_complete", -4.0)
		if sr.exit_unlocked and not _last_exit_unlocked:
			_last_exit_unlocked = true
			if dedup_event(rid, "exit_unlock"):
				_play_personal("exit_unlock", -3.0)
	elif kind == "delta_4":
		var lamp: Dictionary = sr.lamps.get(local_id, {})
		var on := bool(lamp.get("on", false))
		if on != _last_lamp_on:
			_last_lamp_on = on
			_play_personal("lamp_click", -7.0, 1.06 if on else 0.90)
	elif kind == "delta_5":
		if sr.blackout_active != _last_blackout:
			_last_blackout = sr.blackout_active
			if dedup_event(rid, "bo_%d_%s" % [sr.blackout_index, str(sr.blackout_active)]):
				_play_personal("blackout_drop" if sr.blackout_active else "blackout_restore", -3.0)
	elif kind == "delta_6":
		if map_revision != _last_map_rev:
			_last_map_rev = map_revision
			if sr.door_cell >= 0 and map != null and dedup_event(rid, "door_%d" % map_revision):
				_play_spatial(_bank.door_clip if _bank != null else "door_servo", map.center(sr.door_cell), -2.0, 1.0, MAX_SFX_DIST)

func handle_hunter_event(kind: String, ids: Array, sr: SignalRound, rows: Dictionary,
		positions: Dictionary, local_id: int, map: Maze, map_revision: int) -> void:
	_sync_nav(map, map_revision)
	var rid := sr.round_id if sr != null else _last_round_id
	if kind == "checkpoint":
		_anchor_baseline(sr, rows, local_id, map_revision)
		return
	if kind == "capture":
		for id in ids:
			var r: Array = rows.get(id, [])
			if not r.is_empty() and r[0] == Hunter.Status.CAPTURED and not _last_capture_rows.has(id):
				_last_capture_rows[id] = true
				if dedup_event(rid, "cap_%d" % id):
					if id == local_id:
						_play_personal("hunter_capture", -2.0)
					elif positions.has(id):
						_play_spatial("hunter_capture", positions[id], -2.0, 1.0, MAX_SFX_DIST)
	elif kind == "escape":
		for id in ids:
			var r: Array = rows.get(id, [])
			if not r.is_empty() and r[0] == Hunter.Status.ESCAPED and not _last_escape_rows.has(id):
				_last_escape_rows[id] = true
				if id == local_id and dedup_event(rid, "esc_%d" % id):
					_play_personal("extracted", -3.0)
	elif kind == "rescue":
		for id in ids:
			_last_capture_rows.erase(id)

func update_frame(delta: float, phase: int, local_id: int, local_pos: Vector2,
		positions: Dictionary, rows: Dictionary, hunter_ready: bool, hunter_pos: Vector2,
		hunter_mode: int, sr: SignalRound, map: Maze, map_revision: int, now_ms: int) -> void:
	if phase != RoundState.Phase.ACTIVE:
		if _ambience_active:
			stop_all()
			_ambience_active = false
		return
	_sync_nav(map, map_revision)
	if _enabled and _listener != null:
		_listener.global_position = local_pos

	# Crossfade ambience for blackout
	if _enabled and _ambience_hum != null and _ambience_drone != null:
		var blackout := sr != null and sr.blackout_active
		var target_hum := -28.0 if blackout else -14.0
		var target_drone := -11.0 if blackout else -40.0
		_ambience_hum.volume_db = move_toward(_ambience_hum.volume_db, target_hum, delta * 18.0)
		_ambience_drone.volume_db = move_toward(_ambience_drone.volume_db, target_drone, delta * 18.0)

	# Low battery warning once
	if sr != null and sr.lamps.has(local_id):
		var lamp: Dictionary = sr.lamps[local_id]
		var on := bool(lamp.get("on", false))
		var remaining := int(lamp.get("charge_ms", SignalRound.BATTERY_MAX_MS))
		if on:
			remaining = maxi(0, remaining - maxi(0, now_ms - int(lamp.get("anchor_ms", now_ms))))
		if on and remaining <= SignalRound.LOW_BATTERY_MS and remaining > 0 and not _last_low_battery_warned:
			_last_low_battery_warned = true
			_play_personal("battery_low", -6.0)
		elif remaining > SignalRound.LOW_BATTERY_MS + 2000:
			_last_low_battery_warned = false

	# Actor footsteps (remove disconnected ids)
	var alive_ids := {}
	for id in positions:
		alive_ids[id] = true
		var pos: Vector2 = positions[id]
		var r: Array = rows.get(id, [])
		var is_terminal: bool = not r.is_empty() and r[0] != Hunter.Status.ACTIVE
		if _prev_pos.has(id) and delta > 0.0:
			var disp: float = pos.distance_to(_prev_pos[id])
			var speed_sq := (disp / delta) * (disp / delta)
			var cd := maxf(0.0, float(_step_cooldown.get(id, 0.0)) - delta)
			_step_cooldown[id] = cd
			if should_play_step(speed_sq, is_terminal):
				var acc := float(_step_accum.get(id, 0.0)) + disp
				if acc >= 44.0 and cd <= 0.0:
					_step_accum[id] = 0.0
					_step_cooldown[id] = 0.16
					var sprinting := speed_sq > (150.0 * 150.0)
					var clip := _footstep_clip(map, pos)
					var vol := (-7.0 if sprinting else -13.0) if id == local_id else (-9.0 if sprinting else -15.0)
					var pitch := _rng.randf_range(0.92, 1.08) * (1.06 if sprinting else 0.96)
					if id == local_id:
						_play_personal(clip, vol, pitch)
					else:
						_play_spatial(clip, pos, vol, pitch, 340.0)
				else:
					_step_accum[id] = acc
			else:
				_step_accum[id] = 0.0
		_prev_pos[id] = pos
	for old_id in _prev_pos.keys():
		if not alive_ids.has(old_id):
			_prev_pos.erase(old_id)
			_step_accum.erase(old_id)
			_step_cooldown.erase(old_id)

	# Nearby hunter footsteps & restrained breath (never global!)
	if hunter_ready:
		var h_dist := local_pos.distance_to(hunter_pos)
		if hunter_mode != _last_hunter_mode:
			if hunter_mode == Hunter.Mode.PURSUE and h_dist <= MAX_HUNTER_AUDIBLE_DIST:
				_play_spatial("hunter_pursue", hunter_pos, -4.0, 1.0, MAX_HUNTER_AUDIBLE_DIST)
			_last_hunter_mode = hunter_mode
		if _hunter_has_prev and delta > 0.0 and h_dist <= MAX_HUNTER_AUDIBLE_DIST:
			var h_disp := hunter_pos.distance_to(_hunter_prev_pos)
			if h_disp > 0.2:
				_hunter_step_accum += h_disp
				if _hunter_step_accum >= 52.0:
					_hunter_step_accum = 0.0
					var clip := "hunter_step_%d" % _rng.randi_range(0, 1)
					_play_spatial(clip, hunter_pos, -5.0, _rng.randf_range(0.9, 1.06), MAX_HUNTER_AUDIBLE_DIST)
		_hunter_prev_pos = hunter_pos
		_hunter_has_prev = true
		_hunter_breath_cd -= delta
		if _hunter_breath_cd <= 0.0:
			_hunter_breath_cd = _rng.randf_range(4.0, 6.5)
			if h_dist <= 260.0:
				_play_spatial("hunter_breath", hunter_pos, -10.0, _rng.randf_range(0.92, 1.06), 260.0)
	else:
		_hunter_has_prev = false

	# Closest 2 active machinery loops
	if _enabled and sr != null and map != null:
		var active_sites: Array[Dictionary] = []
		for i in range(sr.stations.size()):
			if i < sr.station_state.size() and sr.station_state[i] == SignalRound.StationState.WORKING:
				var pads: PackedInt32Array = sr.stations[i].pads
				if not pads.is_empty():
					var p := map.center(pads[0])
					var d := local_pos.distance_to(p)
					if d <= MAX_MACHINERY_DIST:
						active_sites.append({"pos": p, "dist": d})
		active_sites.sort_custom(func(a: Dictionary, b: Dictionary): return a.dist < b.dist)
		for slot in range(_machinery_pool.size()):
			var player := _machinery_pool[slot]
			if slot < active_sites.size():
				var pos: Vector2 = active_sites[slot].pos
				var clear_los := _has_clear_los(local_pos, pos)
				player.global_position = pos
				player.volume_db = -9.0 + muffle_gain_db(clear_los)
				player.pitch_scale = 1.0 if clear_los else MUFFLE_PITCH
				if not player.playing and player.stream != null:
					player.play()
			elif player.playing:
				player.stop()
	elif _enabled:
		for player in _machinery_pool:
			if player.playing:
				player.stop()
