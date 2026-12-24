extends Node2D

const LaboratoryView = preload("res://ui/laboratory_view.gd")
const LabActors = preload("res://ui/lab_actors.gd")
const Arena = preload("res://gameplay/arena.gd")
const Session = preload("res://networking/session.gd")

var session: Session
var interpolate_remote := true
var _camera: Camera2D
var _laboratory: LaboratoryView
var _from := {}
var _to := {}
var _since := 0.0
var _blend_seconds := 0.05
var _last_tick := -1
var _hunter_from := Vector2.ZERO
var _hunter_to := Vector2.ZERO
var _hunter_facing := Vector2.RIGHT
var _has_hunter := false
var _local_facing := Vector2.RIGHT
var _last_map_rev := -1
var _lighting: Node
var _actors: LabActors
var _effects: Node2D

func set_low_lighting(enabled: bool) -> void:
	if _lighting != null:
		_lighting.set_low_quality(enabled)
	if _effects != null:
		_effects.set_low_quality(enabled)

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		_lighting = load("res://ui/lab_lighting.gd").new()
		add_child(_lighting)
	_laboratory = LaboratoryView.new()
	_laboratory.z_index = -5
	add_child(_laboratory)
	if _lighting != null:
		_laboratory.apply_lighting(_lighting.world_material, _lighting.marker_material)
	_actors = LabActors.new()
	_actors.z_index = 1
	add_child(_actors)
	if _lighting != null:
		_effects = load("res://ui/lab_effects.gd").new()
		_effects.z_index = 5
		_effects.material = _lighting.marker_material
		_effects.set_low_quality(OS.get_cmdline_user_args().has("--low-lighting"))
		add_child(_effects)
	_camera = Camera2D.new()
	_camera.enabled = false
	add_child(_camera)
	session.hunter_changed.connect(_accept_hunter_event)
	session.complete_changed.connect(_accept_complete_event)

func accept_snapshot(tick: int) -> void:
	if session.door_recovery_frozen:
		return
	var show_world := session.world != null and (
		session.round_state.phase in [Session.RoundState.Phase.COUNTDOWN, Session.RoundState.Phase.ACTIVE,
			Session.RoundState.Phase.ROUND_ENDED])
	_laboratory.show_map(session.world if show_world else null, session.map_revision, session.signal_round if show_world else null)
	_sync_lighting_grid(session.world if show_world else null)
	_laboratory.visible = show_world
	_camera.enabled = show_world
	visible = show_world or session.playing
	if not visible:
		_to.clear()
		_from.clear()
		_last_tick = -1
		_last_map_rev = -1
		_has_hunter = false
		if _actors != null:
			_actors.reset_all()
		if _effects != null:
			_effects.reset()
		return
	if session.direction.length_squared() > 0.01:
		_local_facing = session.direction.normalized()
	var reset_interp := (session.map_revision != _last_map_rev)
	_last_map_rev = session.map_revision
	var previous := {}
	if not reset_interp:
		for id in session.positions:
			if _to.has(id):
				previous[id] = _position(id)
	if _last_tick >= 0 and tick > _last_tick:
		_blend_seconds = clampf(float(tick - _last_tick) / session.simulation_hz, 0.01, 0.2)
	_last_tick = tick
	if session.hunter_ready:
		var heading := session.hunter_position - _hunter_to
		if _has_hunter and heading.length_squared() > 0.01:
			_hunter_facing = heading.normalized()
		_hunter_from = _hunter_draw_position() if _has_hunter else session.hunter_position
		_hunter_to = session.hunter_position
		_has_hunter = true
	_since = 0.0
	_from = previous
	_to = session.positions.duplicate()
	_follow_player()

func _accept_hunter_event(kind: String, ids: Array) -> void:
	accept_snapshot(session.tick)
	for id in ids:
		_from.erase(id)
		if _actors != null and session.positions.has(id):
			_actors.reset_player(id, session.positions[id])
	if kind == "checkpoint":
		if _effects != null:
			_effects.rebaseline()
		_hunter_from = _hunter_to
		if _actors != null:
			_actors.reset_hunter(_hunter_to)

func _accept_complete_event(_kind: String) -> void:
	if session.door_recovery_frozen:
		return
	if _effects != null and _kind == "checkpoint":
		_effects.rebaseline()
	_laboratory.show_map(session.world, session.map_revision, session.signal_round)
	_sync_lighting_grid(session.world)
	_laboratory.refresh_markers()
	if _kind == "checkpoint" or _kind == "delta_6":
		# Publish the committed geometry and current pose in the same frame.
		accept_snapshot(session.tick)
		_from.clear()
		_hunter_from = _hunter_to
		if _actors != null:
			_actors.reset_hunter(_hunter_to)
	queue_redraw()

func _hunter_draw_position() -> Vector2:
	if session.hosting:
		return session.hunter_position
	return _hunter_from.lerp(_hunter_to, clampf(_since / _blend_seconds, 0.0, 1.0))

func _follow_player() -> void:
	if not _camera.enabled or not _to.has(session.local_id):
		return
	var target := _position(session.local_id)
	if session.world != null:
		var vp_size := get_viewport_rect().size
		# Aim for ~17-19 x 9-11 tiles at 16:9 while keeping narrow windows legible.
		var target_zoom := clampf(vp_size.y / (10.5 * 48.0), 1.0, 1.8)
		_camera.zoom = Vector2.ONE * target_zoom
		var half_view := vp_size / (2.0 * target_zoom)
		var map_size := Vector2(session.world.width, session.world.height) * 48.0
		if map_size.x > half_view.x * 2.0:
			target.x = clampf(target.x, half_view.x, map_size.x - half_view.x)
		else:
			target.x = map_size.x * 0.5
		if map_size.y > half_view.y * 2.0:
			target.y = clampf(target.y, half_view.y, map_size.y - half_view.y)
		else:
			target.y = map_size.y * 0.5
	_camera.position = target

func _sync_lighting_grid(map: LaboratoryView.Maze) -> void:
	if _lighting != null:
		var door := session.signal_round.door_cell if session.signal_round != null else -1
		_lighting.set_map(map, session.map_revision, door)

func _process(delta: float) -> void:
	if session.door_recovery_frozen:
		return
	_since += delta
	if visible:
		_follow_player()
		if _lighting != null and session.world != null and _to.has(session.local_id):
			if session.direction.length_squared() > 0.01:
				_local_facing = session.direction.normalized()
			var row: Array = session.hunter_rows.get(session.local_id, [])
			var active: bool = session.playing and (row.is_empty() or row[0] == Session.Hunter.Status.ACTIVE)
			_lighting.update_view(_position(session.local_id), _local_facing, session.signal_round,
				session.local_id, active, Time.get_ticks_msec(), delta, global_position)
		if _actors != null and _actors.has_art():
			var seen := {}
			for id in _to:
				var point := _position(id)
				var row: Array = session.hunter_rows.get(id, [])
				var terminal: bool = not row.is_empty() and row[0] in [Session.Hunter.Status.ELIMINATED, Session.Hunter.Status.UNAVAILABLE, Session.Hunter.Status.ESCAPED]
				var vis: bool = (not terminal) and (id == session.local_id or _actor_visible(point, _to[id]))
				var captive: bool = not row.is_empty() and row[0] == Session.Hunter.Status.CAPTURED
				seen[id] = true
				_actors.sync_player(id, point, _local_facing if id == session.local_id else Vector2.ZERO, vis, captive, id == session.local_id, delta)
			_actors.hide_unused_players(seen)
			var h_point := _hunter_draw_position()
			_actors.sync_hunter(h_point, _hunter_facing, _has_hunter and _actor_visible(h_point, _hunter_to), delta)
		if _effects != null:
			_effects.update_effects(session.world if _laboratory.visible else null, session.signal_round,
				_laboratory.sectors, session.hunter_rows, session.positions, session.local_id, delta)
		queue_redraw()

func _position(id: int) -> Vector2:
	if session.hosting:
		return session.positions.get(id, _to[id])
	var target: Vector2 = _to[id]
	if not interpolate_remote or id == session.local_id:
		return target
	var start: Vector2 = _from.get(id, target)
	return start.lerp(target, clampf(_since / _blend_seconds, 0.0, 1.0))

func _draw() -> void:
	if session == null or not visible:
		return
	if session.world == null:
		_draw_arena()
	_draw_players()
	var point := _hunter_draw_position()
	var use_sprites := _actors != null and _actors.has_art()
	if not use_sprites and _has_hunter and _actor_visible(point, _hunter_to):
		var side := _hunter_facing.orthogonal()
		draw_colored_polygon(PackedVector2Array([point + _hunter_facing * 16, point + side * 10,
			point - _hunter_facing * 10, point - side * 10]), Color("#df5369"))
	_draw_exit_beacon_arrow()

func _actor_visible(display_pose: Vector2, current_pose: Vector2) -> bool:
	return _lighting == null or session.world == null or _lighting.is_actor_visible(display_pose, current_pose)

func _draw_exit_beacon_arrow() -> void:
	if session.signal_round == null or not session.signal_round.exit_unlocked or session.world == null or not _to.has(session.local_id):
		return
	var from := _position(session.local_id)
	var to := session.world.center(session.world.exit_cell)
	if from.distance_to(to) < 60.0:
		return
	var dir := (to - from).normalized()
	var tip := from + dir * 42.0
	var side := dir.orthogonal()
	draw_colored_polygon(PackedVector2Array([tip + dir * 10, tip - dir * 4 + side * 6, tip - dir * 4 - side * 6]), Color("#6fa28c"))

func _draw_arena() -> void:
	draw_rect(Rect2(Vector2.ZERO, Arena.SIZE), Color("#19272d"))
	draw_rect(Rect2(Vector2.ZERO, Arena.SIZE), Color("#789399"), false, 2.0)
	for wall in Arena.WALLS:
		draw_rect(wall, Color("#52636e"))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(0, Arena.SIZE.y + 26), "WASD / arrows · Shift to sprint", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)

func _draw_players() -> void:
	var font := ThemeDB.fallback_font
	var use_sprites := _actors != null and _actors.has_art()
	for id in _to:
		var point := _position(id)
		if id != session.local_id and not _actor_visible(point, _to[id]):
			continue
		var row: Array = session.hunter_rows.get(id, [])
		if not row.is_empty() and row[0] in [Session.Hunter.Status.ELIMINATED, Session.Hunter.Status.UNAVAILABLE, Session.Hunter.Status.ESCAPED]:
			continue
		var color := Color("#f3ce81") if id == session.local_id else Color("#79c9d1")
		if not row.is_empty() and row[0] == Session.Hunter.Status.CAPTURED:
			color = Color("#d3a2ff")
			var seconds := ceili(maxi(0, row[2] - Time.get_ticks_msec()) / 1000.0)
			draw_arc(point, 18, 0, TAU, 24, color, 1.5)
			_draw_actor_label(font, point + Vector2(18, 16), "%ds · Rescue" % seconds, color)
		if not use_sprites:
			draw_circle(point, Arena.RADIUS, color)
		if id != session.local_id or not session.complete_mode:
			var player_name := str(session.roster.get(id, ""))
			if not player_name.is_empty():
				_draw_actor_label(font, point + Vector2(16, -12), player_name, Color("#E6E8E1"))

func _draw_actor_label(font: Font, anchor: Vector2, label: String, color: Color) -> void:
	var transform := get_global_transform_with_canvas()
	var pixels := transform * anchor
	var canvas := get_viewport_rect().size
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * transform.x.length()
	pixels.x = clampf(pixels.x, 8.0, maxf(8.0, canvas.x - width - 8.0))
	pixels.y = clampf(pixels.y, 18.0, maxf(18.0, canvas.y - 8.0))
	draw_string(font, transform.affine_inverse() * pixels, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
